import 'dart:convert';

int parseHourValue(dynamic val, int fallback) {
  if (val == null) return fallback;
  String str = val.toString().trim();
  if (str.isEmpty || str == 'null') return fallback;

  if (str.contains('-')) str = str.split('-')[0].trim();
  if (str.contains('—')) str = str.split('—')[0].trim();

  final directInt = int.tryParse(str);
  if (directInt != null && directInt >= 0 && directInt <= 23) {
    return directInt;
  }

  String clean = str.toUpperCase();
  bool isPm = clean.contains('PM');
  bool isAm = clean.contains('AM');
  clean = clean.replaceAll('AM', '').replaceAll('PM', '').trim();

  if (clean.contains(':')) {
    final parts = clean.split(':');
    int h = int.tryParse(parts[0]) ?? fallback;
    if (isPm && h < 12) h += 12;
    if (isAm && h == 12) h = 0;
    return h;
  } else {
    int h = int.tryParse(clean) ?? fallback;
    if (isPm && h < 12) h += 12;
    if (isAm && h == 12) h = 0;
    return h;
  }
}

class ServiceModel {
  final int id;
  final String name;
  final String description;
  final String price;
  final String address;
  final List<String> facilities;
  final String icon;
  final String duration;
  final String category;
  final bool isActive;
  final List<dynamic>? variablePrices;
  final Map<String, dynamic>? ownerPayment;
  final double? latitude;
  final double? longitude;
  final String? basePrice;
  final dynamic hourlyPrices;
  final String? openTime;
  final String? closeTime;
  final String? aboutVenue;
  final String? bookingPolicy;
  final String? faq;
  final String ownerEmail;
  final int? dayStartHour;
  final int? nightStartHour;
  final String? venueName;
  final String? dayPrice;
  final String? nightPrice;
  final bool isVerified;
  final List<String> photos;
  final List<String> images;
  final int maxFreeHours;
  final double freeExcessRate;

  ServiceModel({
    required this.id,
    required this.name,
    required this.description,
    required this.price,
    this.ownerEmail = '',
    this.address = '',
    this.facilities = const [],
    required this.icon,
    required this.duration,
    required this.category,
    required this.isActive,
    this.isVerified = false,
    this.photos = const [],
    this.images = const [],
    this.maxFreeHours = 2,
    this.freeExcessRate = 0.0,
    this.variablePrices,
    this.ownerPayment,
    this.latitude,
    this.longitude,
    this.basePrice,
    this.hourlyPrices,
    this.openTime,
    this.closeTime,
    this.aboutVenue,
    this.bookingPolicy,
    this.faq,
    this.dayStartHour,
    this.nightStartHour,
    this.venueName,
    this.dayPrice,
    this.nightPrice,
  });

  factory ServiceModel.fromJson(Map<String, dynamic> json) {
    List<dynamic>? parsedVariablePrices;
    final rawVar = json['variable_prices'] ?? json['hourly_prices'] ?? json['hourlyPrices'];
    if (rawVar != null) {
      if (rawVar is List) {
        parsedVariablePrices = rawVar;
      } else if (rawVar is String) {
        try {
          final decoded = jsonDecode(rawVar);
          if (decoded is List) {
            parsedVariablePrices = decoded;
          }
        } catch (_) {}
      }
    }

    dynamic rawDayStart = json['day_start_hour'] ?? 
        json['dayStartHour'] ?? 
        json['day_start'] ?? 
        json['day_hour'] ?? 
        json['day_time'] ?? 
        (json['owner_payment'] is Map ? json['owner_payment']['day_start_hour'] ?? json['owner_payment']['day_start'] : null);

    if (rawDayStart == null && parsedVariablePrices != null && parsedVariablePrices.isNotEmpty) {
      final firstVp = parsedVariablePrices.first;
      if (firstVp is Map) {
        rawDayStart = firstVp['day_start_hour'] ?? firstVp['dayStartHour'] ?? firstVp['day_start'];
      }
    }

    final int parsedDayStart = parseHourValue(rawDayStart, 6);

    dynamic rawNightStart = json['night_start_hour'] ?? 
        json['nightStartHour'] ?? 
        json['night_start'] ?? 
        json['night_hour'] ?? 
        json['night_time'] ?? 
        json['peak_start_hour'] ?? 
        (json['owner_payment'] is Map ? json['owner_payment']['night_start_hour'] ?? json['owner_payment']['night_start'] : null);

    if (rawNightStart == null && parsedVariablePrices != null && parsedVariablePrices.isNotEmpty) {
      final firstVp = parsedVariablePrices.first;
      if (firstVp is Map) {
        rawNightStart = firstVp['night_start_hour'] ?? firstVp['nightStartHour'] ?? firstVp['night_start'];
      }
    }

    final int parsedNightStart = parseHourValue(rawNightStart, 18);

    final String parsedOwnerEmail = json['owner_email']?.toString() ?? 
        json['ownerEmail']?.toString() ?? 
        json['owner']?.toString() ?? 
        (json['owner_payment'] != null ? json['owner_payment']['owner_email']?.toString() ?? '' : '');

    List<String> parsedFacilities = [];
    final rawFac = json['facilities'];
    if (rawFac != null) {
      if (rawFac is List) {
        parsedFacilities = rawFac.map((e) => e.toString()).where((e) => e.trim().isNotEmpty).toList();
      } else if (rawFac is String && rawFac.trim().isNotEmpty) {
        try {
          final decoded = jsonDecode(rawFac);
          if (decoded is List) {
            parsedFacilities = decoded.map((e) => e.toString()).where((e) => e.trim().isNotEmpty).toList();
          } else if (rawFac.contains(',')) {
            parsedFacilities = rawFac.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
          } else {
            parsedFacilities = [rawFac.trim()];
          }
        } catch (_) {
          if (rawFac.contains(',')) {
            parsedFacilities = rawFac.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
          } else {
            parsedFacilities = [rawFac.trim()];
          }
        }
      }
    }

    Map<String, dynamic> parsedOwnerPayment = {};
    final rawOwnerPayment = json['owner_payment'] ?? json['ownerPayment'];
    if (rawOwnerPayment != null) {
      if (rawOwnerPayment is Map) {
        parsedOwnerPayment = Map<String, dynamic>.from(rawOwnerPayment);
      } else if (rawOwnerPayment is String && rawOwnerPayment.trim().isNotEmpty) {
        try {
          final decoded = jsonDecode(rawOwnerPayment);
          if (decoded is Map) {
            parsedOwnerPayment = Map<String, dynamic>.from(decoded);
          }
        } catch (_) {}
      }
    }

    if ((parsedOwnerPayment['gcash_number'] == null || parsedOwnerPayment['gcash_number'].toString().trim().isEmpty) && json['gcash_number'] != null) {
      parsedOwnerPayment['gcash_number'] = json['gcash_number'];
    }
    if ((parsedOwnerPayment['paymaya_number'] == null || parsedOwnerPayment['paymaya_number'].toString().trim().isEmpty) && json['paymaya_number'] != null) {
      parsedOwnerPayment['paymaya_number'] = json['paymaya_number'];
    }
    final rootQr = json['qr_code_url'] ?? json['payment_qr_url'] ?? json['qr_code'];
    if ((parsedOwnerPayment['qr_code_url'] == null || parsedOwnerPayment['qr_code_url'].toString().trim().isEmpty) && rootQr != null) {
      parsedOwnerPayment['qr_code_url'] = rootQr;
    }
    if ((parsedOwnerPayment['payment_qr_url'] == null || parsedOwnerPayment['payment_qr_url'].toString().trim().isEmpty) && rootQr != null) {
      parsedOwnerPayment['payment_qr_url'] = rootQr;
    }
    if ((parsedOwnerPayment['bank_account'] == null || parsedOwnerPayment['bank_account'].toString().trim().isEmpty) && json['bank_account'] != null) {
      parsedOwnerPayment['bank_account'] = json['bank_account'];
    }
    if ((parsedOwnerPayment['bank_account_name'] == null || parsedOwnerPayment['bank_account_name'].toString().trim().isEmpty) && json['bank_account_name'] != null) {
      parsedOwnerPayment['bank_account_name'] = json['bank_account_name'];
    }
    if ((parsedOwnerPayment['payment_instructions'] == null || parsedOwnerPayment['payment_instructions'].toString().trim().isEmpty) && json['payment_instructions'] != null) {
      parsedOwnerPayment['payment_instructions'] = json['payment_instructions'];
    }

    String parsedIcon = json['logo_url']?.toString() ?? 
        json['logoUrl']?.toString() ?? 
        json['logo']?.toString() ?? 
        json['court_logo']?.toString() ?? 
        json['icon']?.toString() ?? 
        json['image_url']?.toString() ?? 
        json['imageUrl']?.toString() ?? 
        json['image']?.toString() ?? 
        (json['owner_payment'] != null 
            ? json['owner_payment']['logo_url']?.toString() ?? json['owner_payment']['logo']?.toString() ?? '' 
            : '') ?? '';

    if (parsedIcon.isEmpty && json['images'] != null && json['images'] is List && (json['images'] as List).isNotEmpty) {
      parsedIcon = json['images'][0].toString();
    }
    if (parsedIcon.isEmpty && json['photos'] != null && json['photos'] is List && (json['photos'] as List).isNotEmpty) {
      parsedIcon = json['photos'][0].toString();
    }

    final String? parsedVenueName = json['venue_name']?.toString() ?? 
        json['venueName']?.toString() ?? 
        json['venue']?.toString() ?? 
        json['court_venue']?.toString() ?? 
        json['venue_title']?.toString() ?? 
        json['club_name']?.toString() ?? 
        json['business_name']?.toString();

    bool parsedIsActive = true;
    if (json['is_active'] != null) {
      if (json['is_active'] is bool) {
        parsedIsActive = json['is_active'] as bool;
      } else if (json['is_active'] is num) {
        parsedIsActive = (json['is_active'] as num) != 0;
      } else if (json['is_active'] is String) {
        String str = (json['is_active'] as String).toLowerCase().trim();
        parsedIsActive = str != 'false' && str != '0' && str != 'deactivated' && str != 'inactive';
      }
    } else if (json['isActive'] != null) {
      if (json['isActive'] is bool) {
        parsedIsActive = json['isActive'] as bool;
      } else if (json['isActive'] is num) {
        parsedIsActive = (json['isActive'] as num) != 0;
      }
    } else if (json['status'] != null) {
      String statusStr = json['status'].toString().toLowerCase().trim();
      parsedIsActive = statusStr != 'deactivated' && statusStr != 'inactive' && statusStr != 'disabled';
    }

    bool parsedIsVerified = false;
    if (json['is_verified'] != null) {
      if (json['is_verified'] is bool) {
        parsedIsVerified = json['is_verified'] as bool;
      } else if (json['is_verified'] is num) {
        parsedIsVerified = (json['is_verified'] as num) != 0;
      } else if (json['is_verified'] is String) {
        parsedIsVerified = json['is_verified'].toString().toLowerCase().trim() == 'true' || json['is_verified'].toString().trim() == '1';
      }
    } else if (json['isVerified'] != null) {
      if (json['isVerified'] is bool) {
        parsedIsVerified = json['isVerified'] as bool;
      } else if (json['isVerified'] is num) {
        parsedIsVerified = (json['isVerified'] as num) != 0;
      } else if (json['isVerified'] is String) {
        parsedIsVerified = json['isVerified'].toString().toLowerCase().trim() == 'true' || json['isVerified'].toString().trim() == '1';
      }
    }

    List<String> parsedPhotos = [];
    final rawPhotos = json['photos'] ?? json['images'] ?? json['gallery'];
    if (rawPhotos != null) {
      if (rawPhotos is List) {
        parsedPhotos = rawPhotos.map((e) => e.toString().trim()).where((e) => e.isNotEmpty && e.startsWith('http')).toList();
      } else if (rawPhotos is String && rawPhotos.trim().isNotEmpty) {
        try {
          final decoded = jsonDecode(rawPhotos);
          if (decoded is List) {
            parsedPhotos = decoded.map((e) => e.toString().trim()).where((e) => e.isNotEmpty && e.startsWith('http')).toList();
          } else if (rawPhotos.startsWith('http')) {
            parsedPhotos = [rawPhotos.trim()];
          }
        } catch (_) {
          if (rawPhotos.contains(',')) {
            parsedPhotos = rawPhotos.split(',').map((e) => e.trim()).where((e) => e.startsWith('http')).toList();
          } else if (rawPhotos.startsWith('http')) {
            parsedPhotos = [rawPhotos.trim()];
          }
        }
      }
    }

    return ServiceModel(
      id: json['id'] as int? ?? 0,
      name: json['name'] as String? ?? '',
      description: json['description'] as String? ?? 'Enjoy a fun and active game on our well-maintained pickleball court, perfect for players of all skill levels.',
      price: json['price']?.toString() ?? '',
      ownerEmail: parsedOwnerEmail,
      address: json['address'] as String? ?? '',
      facilities: parsedFacilities,
      icon: parsedIcon,
      duration: json['duration']?.toString() ?? '30M',
      category: json['category'] as String? ?? 'General',
      isActive: parsedIsActive,
      isVerified: parsedIsVerified,
      photos: parsedPhotos,
      images: parsedPhotos,
      variablePrices: parsedVariablePrices,
      ownerPayment: parsedOwnerPayment.isNotEmpty ? parsedOwnerPayment : null,
      latitude: json['latitude'] != null ? double.tryParse(json['latitude'].toString()) : null,
      longitude: json['longitude'] != null ? double.tryParse(json['longitude'].toString()) : null,
      basePrice: json['base_price']?.toString(),
      hourlyPrices: parsedVariablePrices,
      openTime: json['open_time']?.toString() ?? json['openTime']?.toString(),
      closeTime: json['close_time']?.toString() ?? json['closeTime']?.toString(),
      aboutVenue: json['about_venue']?.toString(),
      bookingPolicy: json['booking_policy']?.toString(),
      faq: json['faq']?.toString(),
      dayStartHour: parsedDayStart,
      nightStartHour: parsedNightStart,
      venueName: parsedVenueName,
      dayPrice: json['day_price']?.toString() ?? json['dayPrice']?.toString() ?? json['day_rate']?.toString() ?? json['dayRate']?.toString() ?? json['price']?.toString(),
      nightPrice: json['night_price']?.toString() ?? json['nightPrice']?.toString() ?? json['night_rate']?.toString() ?? json['nightRate']?.toString() ?? json['base_price']?.toString() ?? json['basePrice']?.toString(),
      maxFreeHours: int.tryParse((json['max_free_hours'] ?? json['maxFreeHours'] ?? '2').toString()) ?? 2,
      freeExcessRate: double.tryParse((json['free_excess_rate'] ?? json['freeExcessRate'] ?? '0').toString()) ?? 0.0,
    );
  }
}
