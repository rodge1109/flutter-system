import 'package:flutter_project/theme/app_colors.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import '../services/api_service.dart';
import 'map_picker_screen.dart';

class AddCourtScreen extends StatefulWidget {
  final String userEmail;
  final Map<String, dynamic>? court;

  const AddCourtScreen({Key? key, required this.userEmail, this.court}) : super(key: key);

  @override
  _AddCourtScreenState createState() => _AddCourtScreenState();
}

class _AddCourtScreenState extends State<AddCourtScreen> {
  final _formKey = GlobalKey<FormState>();
  final _venueNameCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _numberCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _latCtrl = TextEditingController();
  final _lngCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _dayRateCtrl = TextEditingController();
  final _afternoonRateCtrl = TextEditingController();
  final _nightRateCtrl = TextEditingController();
  final _dayDiscountCtrl = TextEditingController();
  final _afternoonDiscountCtrl = TextEditingController();
  final _nightDiscountCtrl = TextEditingController();
  final _openTimeCtrl = TextEditingController(text: '00:00');
  final _closeTimeCtrl = TextEditingController(text: '23:59');
  final _logoUrlCtrl = TextEditingController();
  final _customFacilityCtrl = TextEditingController();
  final _bookingPolicyCtrl = TextEditingController();
  final _aboutVenueCtrl = TextEditingController();
  final _faqCtrl = TextEditingController();
  final ApiService _apiService = ApiService();
  
  bool _isVerified = false;
  bool _enableDayDiscount = false;
  bool _enableAfternoonDiscount = false;
  bool _enableNightDiscount = false;
  String _dayDiscountAppliesTo = 'ALL';
  String _afternoonDiscountAppliesTo = 'ALL';
  String _nightDiscountAppliesTo = 'ALL';

  int _dayStartHour = 6;
  int _afternoonStartHour = 12;
  int _nightStartHour = 18;
  int _maxFreeHours = 2;
  final _freeExcessRateCtrl = TextEditingController(text: '0');
  
  final List<String> _presetFacilities = [
    'Covered Court',
    'Outdoor Court',
    'Restrooms',
    'Water Station',
    'Parking',
    'Equipment Rental',
    'Seating',
    'Lighting / Night Play',
    'Air Conditioning',
    'Pro Shop',
    'Showers',
  ];
  List<String> _availableFacilities = [];
  List<String> _selectedFacilities = [];
  List<String> _courtPhotos = [];
  
  bool _isSaving = false;
  bool _isUploadingLogo = false;
  bool _isUploadingPhoto = false;

  String _formatShortHour(int hour) {
    if (hour == 0) return '12 AM';
    if (hour == 12) return '12 PM';
    if (hour < 12) return '$hour AM';
    return '${hour - 12} PM';
  }

  String _getTierForHour(int hour) {
    final int distH = (hour - _dayStartHour + 24) % 24;
    int distAft = (_afternoonStartHour - _dayStartHour + 24) % 24;
    int distEve = (_nightStartHour - _dayStartHour + 24) % 24;
    if (distAft == 0) distAft = 6;
    if (distEve == 0 || distEve <= distAft) {
      distEve = (distAft + 6) < 24 ? (distAft + 6) : 23;
    }
    if (distH < distAft) return 'morning';
    if (distH < distEve) return 'afternoon';
    return 'evening';
  }

  int _parseOperatingHour(String raw, {required bool isClose}) {
    String clean = raw.trim().toUpperCase();
    if (clean.isEmpty) return isClose ? 24 : 0;
    final bool isPm = clean.contains('PM');
    final bool isAm = clean.contains('AM');
    clean = clean.replaceAll('AM', '').replaceAll('PM', '').trim();
    int hour = isClose ? 24 : 0;
    int minute = 0;
    if (clean.contains(':')) {
      final parts = clean.split(':');
      hour = int.tryParse(parts[0].replaceAll(RegExp(r'[^0-9]'), '')) ?? hour;
      if (parts.length > 1) {
        minute = int.tryParse(parts[1].replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
      }
    } else {
      hour = int.tryParse(clean.replaceAll(RegExp(r'[^0-9]'), '')) ?? hour;
    }
    if (isPm && hour < 12) hour += 12;
    if (isAm && hour == 12) hour = 0;
    if (isClose) {
      if (minute > 0 && hour < 24) hour += 1;
      if (hour == 0) hour = 24;
      return hour.clamp(1, 24);
    }
    return hour.clamp(0, 23);
  }

  String _effectiveTierRangeLabel(String tier) {
    final int openH = _parseOperatingHour(_openTimeCtrl.text, isClose: false);
    final int closeH = _parseOperatingHour(_closeTimeCtrl.text, isClose: true);
    final bool is24Hours = openH == 0 && closeH >= 24;

    if (is24Hours) {
      if (tier == 'morning') return '${_formatShortHour(_dayStartHour)} - ${_formatShortHour(_afternoonStartHour)}';
      if (tier == 'afternoon') return '${_formatShortHour(_afternoonStartHour)} - ${_formatShortHour(_nightStartHour)}';
      return '${_formatShortHour(_nightStartHour)} - ${_formatShortHour(_dayStartHour)}';
    }

    // Walk hours in order starting from openH so overnight operating hours stay contiguous
    final int totalOpenHours = closeH > openH ? (closeH - openH) : (24 - openH + closeH);
    final List<int> activeHours = [];
    for (int step = 0; step < totalOpenHours; step++) {
      final int h = (openH + step) % 24;
      if (_getTierForHour(h) == tier) {
        activeHours.add(h);
      }
    }

    if (activeHours.isEmpty) {
      return 'Outside operating hours (closed)';
    }

    // Group contiguous hours into readable ranges
    final List<String> ranges = [];
    int rangeStart = activeHours.first;
    int prev = activeHours.first;
    for (int idx = 1; idx < activeHours.length; idx++) {
      final curr = activeHours[idx];
      if (curr != (prev + 1) % 24) {
        ranges.add('${_formatShortHour(rangeStart)} - ${_formatShortHour((prev + 1) % 24)}');
        rangeStart = curr;
      }
      prev = curr;
    }
    ranges.add('${_formatShortHour(rangeStart)} - ${_formatShortHour((prev + 1) % 24)}');
    return ranges.join(', ');
  }

  void _ensureValidBoundaries(String changed) {
    int distAft = (_afternoonStartHour - _dayStartHour + 24) % 24;
    int distEve = (_nightStartHour - _dayStartHour + 24) % 24;

    if (changed == 'morning') {
      if (distAft == 0) {
        _afternoonStartHour = (_dayStartHour + 6) % 24;
        distAft = 6;
      }
      if (distEve == 0 || distEve <= distAft) {
        _nightStartHour = (_afternoonStartHour + 6) % 24;
      }
    } else if (changed == 'afternoon') {
      if (distAft == 0) {
        _afternoonStartHour = (_dayStartHour + 1) % 24;
        distAft = 1;
      }
      if (distEve == 0 || distEve <= distAft) {
        _nightStartHour = (_afternoonStartHour + 1) % 24;
        if (_nightStartHour == _dayStartHour) {
          _afternoonStartHour = (_dayStartHour + 6) % 24;
          _nightStartHour = (_dayStartHour + 12) % 24;
        }
      }
    } else if (changed == 'evening') {
      if (distEve == 0 || distEve <= distAft) {
        if (distEve <= 1) {
          _nightStartHour = (_afternoonStartHour + 6) % 24;
        } else {
          _afternoonStartHour = (_dayStartHour + (distEve ~/ 2)) % 24;
        }
      }
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.court != null) {
      _isVerified = widget.court!['is_verified'] == true || widget.court!['is_verified'] == 1 || widget.court!['is_verified'] == 'true' ||
                    widget.court!['isVerified'] == true || widget.court!['isVerified'] == 1 || widget.court!['isVerified'] == 'true';
      _venueNameCtrl.text = widget.court!['venue_name'] ?? widget.court!['venueName'] ?? widget.court!['venue'] ?? '';
      _nameCtrl.text = widget.court!['name'] ?? '';

      String courtNum = widget.court!['court_number']?.toString() ?? widget.court!['courtNumber']?.toString() ?? '';
      if (courtNum.isEmpty && _nameCtrl.text.isNotEmpty) {
        final match = RegExp(r'(\d+)\s*$').firstMatch(_nameCtrl.text.trim());
        if (match != null) {
          courtNum = match.group(1)!;
        }
      }
      _numberCtrl.text = courtNum;

      _addressCtrl.text = widget.court!['address'] ?? '';
      _latCtrl.text = widget.court!['latitude']?.toString() ?? '';
      _lngCtrl.text = widget.court!['longitude']?.toString() ?? '';
      _descCtrl.text = widget.court!['description'] ?? 'Enjoy a fun and active game on our well-maintained pickleball court, perfect for players of all skill levels.';

      String rawPrice = '';
      if (widget.court!['base_price'] != null && widget.court!['base_price'].toString().isNotEmpty && widget.court!['base_price'].toString() != '0') {
        rawPrice = widget.court!['base_price'].toString().replaceAll(RegExp(r'[^0-9.]'), '');
      } else if (widget.court!['basePrice'] != null && widget.court!['basePrice'].toString().isNotEmpty && widget.court!['basePrice'].toString() != '0') {
        rawPrice = widget.court!['basePrice'].toString().replaceAll(RegExp(r'[^0-9.]'), '');
      } else if (widget.court!['price'] != null && widget.court!['price'].toString().isNotEmpty) {
        rawPrice = widget.court!['price'].toString().replaceAll(RegExp(r'[^0-9.]'), '');
      }
      if (rawPrice.isEmpty || rawPrice == '0') {
        rawPrice = '300';
      }
      _dayRateCtrl.text = rawPrice;
      _afternoonRateCtrl.text = rawPrice;
      _nightRateCtrl.text = rawPrice;
      _openTimeCtrl.text = widget.court!['open_time'] ?? widget.court!['openTime'] ?? '00:00';
      _closeTimeCtrl.text = widget.court!['close_time'] ?? widget.court!['closeTime'] ?? '23:59';
      _logoUrlCtrl.text = widget.court!['logo_url'] ?? widget.court!['logo'] ?? '';

      final rawPrices = widget.court!['hourly_prices'] ?? widget.court!['hourlyPrices'] ?? widget.court!['variable_prices'] ?? widget.court!['variablePrices'];
      List<dynamic> pricesList = [];
      if (rawPrices is List) {
        pricesList = rawPrices;
      } else if (rawPrices is String) {
        try { pricesList = json.decode(rawPrices); } catch (_) {}
      }

      int? foundDayStart;
      int? foundAfternoonStart;
      int? foundNightStart;

      final dynamic rawDay = widget.court!['day_start_hour'] ??
          widget.court!['dayStartHour'] ??
          widget.court!['day_start'] ??
          widget.court!['dayStart'] ??
          widget.court!['owner_payment']?['day_start_hour'] ??
          widget.court!['owner_payment']?['dayStartHour'];

      if (rawDay != null) foundDayStart = int.tryParse(rawDay.toString());

      final dynamic rawAfternoon = widget.court!['afternoon_start_hour'] ??
          widget.court!['afternoonStartHour'] ??
          widget.court!['afternoon_start'] ??
          widget.court!['afternoonStart'] ??
          widget.court!['owner_payment']?['afternoon_start_hour'] ??
          widget.court!['owner_payment']?['afternoonStartHour'];

      if (rawAfternoon != null) foundAfternoonStart = int.tryParse(rawAfternoon.toString());

      final dynamic rawNight = widget.court!['night_start_hour'] ??
          widget.court!['nightStartHour'] ??
          widget.court!['night_start'] ??
          widget.court!['nightStart'] ??
          widget.court!['owner_payment']?['night_start_hour'] ??
          widget.court!['owner_payment']?['nightStartHour'];

      if (rawNight != null) foundNightStart = int.tryParse(rawNight.toString());

      if (pricesList.isNotEmpty) {
        for (var p in pricesList) {
          if (p is Map) {
            if (foundDayStart == null && (p['day_start_hour'] != null || p['dayStartHour'] != null)) {
              foundDayStart = int.tryParse((p['day_start_hour'] ?? p['dayStartHour']).toString());
            }
            if (foundAfternoonStart == null && (p['afternoon_start_hour'] != null || p['afternoonStartHour'] != null)) {
              foundAfternoonStart = int.tryParse((p['afternoon_start_hour'] ?? p['afternoonStartHour']).toString());
            }
            if (foundNightStart == null && (p['night_start_hour'] != null || p['nightStartHour'] != null)) {
              foundNightStart = int.tryParse((p['night_start_hour'] ?? p['nightStartHour']).toString());
            }
          }
        }
      }

      _dayStartHour = foundDayStart ?? 6;
      _nightStartHour = foundNightStart ?? 18;
      if (foundAfternoonStart != null) {
        _afternoonStartHour = foundAfternoonStart;
      } else {
        final int dist12 = (12 - _dayStartHour + 24) % 24;
        final int distEve = (_nightStartHour - _dayStartHour + 24) % 24;
        if (dist12 > 0 && dist12 < distEve) {
          _afternoonStartHour = 12;
        } else {
          _afternoonStartHour = (_dayStartHour + ((distEve > 1 ? distEve : 12) ~/ 2)) % 24;
        }
      }
      _ensureValidBoundaries('afternoon');

      String dayRateStr = (widget.court!['day_rate'] ?? widget.court!['dayRate'] ?? '').toString();
      String afternoonRateStr = (widget.court!['afternoon_rate'] ?? widget.court!['afternoonRate'] ?? '').toString();
      String nightRateStr = (widget.court!['night_rate'] ?? widget.court!['nightRate'] ?? widget.court!['night_price'] ?? '').toString();

      if (pricesList.isNotEmpty) {
        String dayStartStr = '${_dayStartHour.toString().padLeft(2, '0')}:00';
        String afternoonStartStr = '${_afternoonStartHour.toString().padLeft(2, '0')}:00';
        String nightStartStr = '${_nightStartHour.toString().padLeft(2, '0')}:00';
        for (var p in pricesList) {
          if (p is Map && p['time'] != null) {
            final tStr = p['time'].toString();
            final priceVal = (p['standardPrice'] ?? p['price'] ?? p['standard_price'] ?? '').toString();
            if (tStr == dayStartStr && priceVal.isNotEmpty) {
              dayRateStr = priceVal;
            }
            if (tStr == afternoonStartStr && priceVal.isNotEmpty) {
              afternoonRateStr = priceVal;
            }
            if (tStr == nightStartStr && priceVal.isNotEmpty) {
              nightRateStr = priceVal;
            }
          }
        }
      }

      if (dayRateStr.isEmpty) dayRateStr = widget.court!['base_price']?.toString() ?? '300';
      if (afternoonRateStr.isEmpty) afternoonRateStr = dayRateStr;
      if (nightRateStr.isEmpty) nightRateStr = (widget.court!['base_price']?.toString() ?? '300');

      _dayRateCtrl.text = dayRateStr.replaceAll(RegExp(r'\.0+$'), '').replaceAll(RegExp(r'\.00$'), '');
      _afternoonRateCtrl.text = afternoonRateStr.replaceAll(RegExp(r'\.0+$'), '').replaceAll(RegExp(r'\.00$'), '');
      _nightRateCtrl.text = nightRateStr.replaceAll(RegExp(r'\.0+$'), '').replaceAll(RegExp(r'\.00$'), '');
      final rawMaxFree = widget.court!['max_free_hours'] ?? widget.court!['maxFreeHours'];
      if (rawMaxFree != null) {
        final parsedMaxFree = int.tryParse(rawMaxFree.toString());
        if (parsedMaxFree != null && parsedMaxFree >= 0) {
          _maxFreeHours = parsedMaxFree;
        }
      }
      final rawExcessRate = widget.court!['free_excess_rate'] ?? widget.court!['freeExcessRate'];
      if (rawExcessRate != null) {
        final parsedExcess = double.tryParse(rawExcessRate.toString());
        if (parsedExcess != null && parsedExcess >= 0) {
          _freeExcessRateCtrl.text = parsedExcess == parsedExcess.roundToDouble()
              ? parsedExcess.toInt().toString()
              : parsedExcess.toStringAsFixed(2);
        }
      }
      
      String? foundDayAppliesTo = widget.court!['day_discount_applies_to']?.toString() ?? widget.court!['dayDiscountAppliesTo']?.toString() ?? widget.court!['day_discount_days']?.toString();
      String? foundAfternoonAppliesTo = widget.court!['afternoon_discount_applies_to']?.toString() ?? widget.court!['afternoonDiscountAppliesTo']?.toString() ?? widget.court!['afternoon_discount_days']?.toString();
      String? foundNightAppliesTo = widget.court!['night_discount_applies_to']?.toString() ?? widget.court!['nightDiscountAppliesTo']?.toString() ?? widget.court!['night_discount_days']?.toString();
      String? foundDayDiscount = widget.court!['day_discount_rate']?.toString() ?? widget.court!['dayDiscountRate']?.toString() ?? widget.court!['day_discount']?.toString();
      String? foundAfternoonDiscount = widget.court!['afternoon_discount_rate']?.toString() ?? widget.court!['afternoonDiscountRate']?.toString() ?? widget.court!['afternoon_discount']?.toString();
      String? foundNightDiscount = widget.court!['night_discount_rate']?.toString() ?? widget.court!['nightDiscountRate']?.toString() ?? widget.court!['night_discount']?.toString();

      bool foundEnableDayDisc = widget.court!['is_day_discount_active'] == true || widget.court!['is_day_discount_active'] == 'true' || widget.court!['is_day_discount_active'] == 1 || widget.court!['isDayDiscountActive'] == true || widget.court!['isDayDiscountActive'] == 'true' || widget.court!['isDayDiscountActive'] == 1;
      bool foundEnableAfternoonDisc = widget.court!['is_afternoon_discount_active'] == true || widget.court!['is_afternoon_discount_active'] == 'true' || widget.court!['is_afternoon_discount_active'] == 1 || widget.court!['isAfternoonDiscountActive'] == true || widget.court!['isAfternoonDiscountActive'] == 'true' || widget.court!['isAfternoonDiscountActive'] == 1;
      bool foundEnableNightDisc = widget.court!['is_night_discount_active'] == true || widget.court!['is_night_discount_active'] == 'true' || widget.court!['is_night_discount_active'] == 1 || widget.court!['isNightDiscountActive'] == true || widget.court!['isNightDiscountActive'] == 'true' || widget.court!['isNightDiscountActive'] == 1;

      if (pricesList.isNotEmpty) {
        String dayStartStr = '${_dayStartHour.toString().padLeft(2, '0')}:00';
        String afternoonStartStr = '${_afternoonStartHour.toString().padLeft(2, '0')}:00';
        String nightStartStr = '${_nightStartHour.toString().padLeft(2, '0')}:00';
        for (var p in pricesList) {
          if (p is Map) {
            String tStr = p['time']?.toString() ?? '';
            if (tStr == dayStartStr) {
              foundDayAppliesTo ??= (p['discountAppliesTo'] ?? p['discount_applies_to'] ?? p['discountDays'] ?? p['discount_days'])?.toString();
              foundDayDiscount ??= (p['discountPrice'] ?? p['discount_price'])?.toString();
              if (p['isDiscountActive'] == true || p['is_discount_active'] == true || p['isDiscountActive'] == 'true' || p['is_discount_active'] == 'true' || p['isDiscountActive'] == 1 || p['is_discount_active'] == 1) {
                foundEnableDayDisc = true;
              }
            }
            if (tStr == afternoonStartStr) {
              foundAfternoonAppliesTo ??= (p['discountAppliesTo'] ?? p['discount_applies_to'] ?? p['discountDays'] ?? p['discount_days'])?.toString();
              foundAfternoonDiscount ??= (p['discountPrice'] ?? p['discount_price'])?.toString();
              if (p['isDiscountActive'] == true || p['is_discount_active'] == true || p['isDiscountActive'] == 'true' || p['is_discount_active'] == 'true' || p['isDiscountActive'] == 1 || p['is_discount_active'] == 1) {
                foundEnableAfternoonDisc = true;
              }
            }
            if (tStr == nightStartStr) {
              foundNightAppliesTo ??= (p['discountAppliesTo'] ?? p['discount_applies_to'] ?? p['discountDays'] ?? p['discount_days'])?.toString();
              foundNightDiscount ??= (p['discountPrice'] ?? p['discount_price'])?.toString();
              if (p['isDiscountActive'] == true || p['is_discount_active'] == true || p['isDiscountActive'] == 'true' || p['is_discount_active'] == 'true' || p['isDiscountActive'] == 1 || p['is_discount_active'] == 1) {
                foundEnableNightDisc = true;
              }
            }
          }
        }
      }

      _enableDayDiscount = foundEnableDayDisc;
      _dayDiscountCtrl.text = (foundDayDiscount ?? '').replaceAll(RegExp(r'\.0+$'), '').replaceAll(RegExp(r'\.00$'), '');
      if (_dayDiscountCtrl.text == '0') _dayDiscountCtrl.text = '';
      _dayDiscountAppliesTo = (foundDayAppliesTo ?? 'ALL').toUpperCase();

      _enableAfternoonDiscount = foundEnableAfternoonDisc;
      _afternoonDiscountCtrl.text = (foundAfternoonDiscount ?? '').replaceAll(RegExp(r'\.0+$'), '').replaceAll(RegExp(r'\.00$'), '');
      if (_afternoonDiscountCtrl.text == '0') _afternoonDiscountCtrl.text = '';
      _afternoonDiscountAppliesTo = (foundAfternoonAppliesTo ?? 'ALL').toUpperCase();

      _enableNightDiscount = foundEnableNightDisc;
      _nightDiscountCtrl.text = (foundNightDiscount ?? '').replaceAll(RegExp(r'\.0+$'), '').replaceAll(RegExp(r'\.00$'), '');
      if (_nightDiscountCtrl.text == '0') _nightDiscountCtrl.text = '';
      _nightDiscountAppliesTo = (foundNightAppliesTo ?? 'ALL').toUpperCase();

      final rawImages = widget.court!['images'] ?? widget.court!['photos'] ?? [];
      List<dynamic> parsedImages = [];
      if (rawImages is String) {
        try { parsedImages = json.decode(rawImages); } catch (_) {}
      } else if (rawImages is List) {
        parsedImages = rawImages;
      }
      _courtPhotos = parsedImages.map((e) => e.toString()).where((e) => e.trim().isNotEmpty).toList();

      final rawFac = widget.court!['facilities'] ?? widget.court!['court_facilities'] ?? widget.court!['amenities'] ?? [];
      List<dynamic> parsedFac = [];
      if (rawFac is String) {
        try {
          parsedFac = json.decode(rawFac);
        } catch (_) {
          if (rawFac.contains(',')) {
            parsedFac = rawFac.split(',').map((s) => s.trim()).toList();
          } else if (rawFac.trim().isNotEmpty) {
            parsedFac = [rawFac.trim()];
          }
        }
      } else if (rawFac is List) {
        parsedFac = rawFac;
      }
      _selectedFacilities = parsedFac.map((e) => e.toString()).where((e) => e.trim().isNotEmpty).toList();
      _availableFacilities = List<String>.from(_selectedFacilities);

      const String defaultPolicy = '• Reservation & Payment: All bookings must be completed and confirmed prior to court entry.\n• Cancellation Policy: Free cancellation up to 24 hours before your reserved start time. Cancellations within 24 hours are non-refundable.\n• Arrival & Check-In: Please arrive 10-15 minutes before your scheduled slot. Late arrivals will not extend your reserved time.\n• Court Etiquette: Non-marking athletic shoes are strictly required to maintain court surface quality.';
      const String defaultAbout = 'Welcome to our premier pickleball facility! Designed for players of all skill levels, our venue features professional-grade court surfaces, high-intensity LED lighting for evening games, spacious spectator seating, clean restrooms, and a welcoming community atmosphere.';
      const String defaultFaq = 'Q: Are paddles and balls available for rent or purchase?\nA: Yes! High-quality rental paddles and pickleballs are available at the front desk.\n\nQ: Is on-site parking available for players?\nA: Yes, we provide free dedicated parking directly adjacent to the venue.\n\nQ: What footwear is allowed on the courts?\nA: Only non-marking court or athletic shoes are permitted.\n\nQ: Can I host Open Plays or Pasalo transfers here?\nA: Absolutely! You can post Open Plays or offer Pasalo slots directly through the app.';

      final pol = (widget.court!['booking_policy'] ?? widget.court!['bookingPolicy'] ?? '').toString().trim();
      _bookingPolicyCtrl.text = pol.isNotEmpty ? pol : defaultPolicy;

      final abt = (widget.court!['about_venue'] ?? widget.court!['aboutVenue'] ?? '').toString().trim();
      _aboutVenueCtrl.text = abt.isNotEmpty ? abt : defaultAbout;

      final faqVal = (widget.court!['faq'] ?? widget.court!['faqText'] ?? '').toString().trim();
      _faqCtrl.text = faqVal.isNotEmpty ? faqVal : defaultFaq;
    } else {
      _descCtrl.text = 'Enjoy a fun and active game on our well-maintained pickleball court, perfect for players of all skill levels.';
      _bookingPolicyCtrl.text = '• Reservation & Payment: All bookings must be completed and confirmed prior to court entry.\n• Cancellation Policy: Free cancellation up to 24 hours before your reserved start time. Cancellations within 24 hours are non-refundable.\n• Arrival & Check-In: Please arrive 10-15 minutes before your scheduled slot. Late arrivals will not extend your reserved time.\n• Court Etiquette: Non-marking athletic shoes are strictly required to maintain court surface quality.';
      _aboutVenueCtrl.text = 'Welcome to our premier pickleball facility! Designed for players of all skill levels, our venue features professional-grade court surfaces, high-intensity LED lighting for evening games, spacious spectator seating, clean restrooms, and a welcoming community atmosphere.';
      _faqCtrl.text = 'Q: Are paddles and balls available for rent or purchase?\nA: Yes! High-quality rental paddles and pickleballs are available at the front desk.\n\nQ: Is on-site parking available for players?\nA: Yes, we provide free dedicated parking directly adjacent to the venue.\n\nQ: What footwear is allowed on the courts?\nA: Only non-marking court or athletic shoes are permitted.\n\nQ: Can I host Open Plays or Pasalo transfers here?\nA: Absolutely! You can post Open Plays or offer Pasalo slots directly through the app.';
      _selectedFacilities = ['Covered Court', 'Restrooms', 'Water Station', 'Parking', 'Equipment Rental', 'Seating'];
      _availableFacilities = Set<String>.from(_presetFacilities).toList();
    }
  }

  @override
  void dispose() {
    _venueNameCtrl.dispose();
    _nameCtrl.dispose();
    _numberCtrl.dispose();
    _addressCtrl.dispose();
    _latCtrl.dispose();
    _lngCtrl.dispose();
    _descCtrl.dispose();
    _dayRateCtrl.dispose();
    _afternoonRateCtrl.dispose();
    _nightRateCtrl.dispose();
    _dayDiscountCtrl.dispose();
    _afternoonDiscountCtrl.dispose();
    _nightDiscountCtrl.dispose();
    _openTimeCtrl.dispose();
    _closeTimeCtrl.dispose();
    _logoUrlCtrl.dispose();
    _customFacilityCtrl.dispose();
    _bookingPolicyCtrl.dispose();
    _freeExcessRateCtrl.dispose();
    _aboutVenueCtrl.dispose();
    _faqCtrl.dispose();
    super.dispose();
  }

  void _showImageSourceActionSheet({required bool isLogo}) {
    showModalBottomSheet(
      context: context,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (BuildContext ctx) {
        return Container(
          padding: EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(isLogo ? Icons.business : Icons.photo_camera, color: AppColors.primaryGreen),
                  SizedBox(width: 10),
                  Text(
                    isLogo ? 'Select Logo Source' : 'Select Court Photo Source',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.richBlack),
                  ),
                ],
              ),
              SizedBox(height: 16),
              ListTile(
                leading: Container(
                  padding: EdgeInsets.all(10),
                  decoration: BoxDecoration(color: Color(0xFFE2F999), shape: BoxShape.circle),
                  child: Icon(Icons.camera_alt, color: AppColors.primaryGreen),
                ),
                title: Text('Take Photo with Camera', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('Snap a new photo directly from your phone camera', style: TextStyle(fontSize: 12, color: Colors.grey)),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickAndUploadImage(ImageSource.camera, isLogo: isLogo);
                },
              ),
              Divider(),
              ListTile(
                leading: Container(
                  padding: EdgeInsets.all(10),
                  decoration: BoxDecoration(color: Colors.blue.shade50, shape: BoxShape.circle),
                  child: Icon(Icons.photo_library, color: Colors.blue.shade700),
                ),
                title: Text('Choose from Photo Gallery', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('Select existing photos from your phone album', style: TextStyle(fontSize: 12, color: Colors.grey)),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickAndUploadImage(ImageSource.gallery, isLogo: isLogo);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _pickAndUploadImage(ImageSource source, {required bool isLogo}) async {
    try {
      final picker = ImagePicker();
      final XFile? pickedFile = await picker.pickImage(
        source: source,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 85,
      );

      if (pickedFile != null) {
        if (isLogo) {
          setState(() => _isUploadingLogo = true);
        } else {
          setState(() => _isUploadingPhoto = true);
        }

        final String? uploadedUrl = await _apiService.uploadImageToCloudinary(pickedFile);

        if (isLogo) {
          setState(() => _isUploadingLogo = false);
        } else {
          setState(() => _isUploadingPhoto = false);
        }

        if (uploadedUrl != null && uploadedUrl.isNotEmpty) {
          setState(() {
            if (isLogo) {
              _logoUrlCtrl.text = uploadedUrl;
            } else {
              _courtPhotos.add(uploadedUrl);
            }
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(isLogo ? 'Logo uploaded successfully!' : 'Court photo uploaded successfully!'),
              backgroundColor: AppColors.primaryGreen,
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to upload image to Cloudinary.'), backgroundColor: Colors.red),
          );
        }
      }
    } catch (e) {
      if (isLogo) {
        setState(() => _isUploadingLogo = false);
      } else {
        setState(() => _isUploadingPhoto = false);
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error picking image: $e'), backgroundColor: Colors.red),
      );
    }
  }

  void _addCustomFacility() {
    final text = _customFacilityCtrl.text.trim();
    if (text.isNotEmpty) {
      setState(() {
        if (!_availableFacilities.contains(text)) {
          _availableFacilities.add(text);
        }
        if (!_selectedFacilities.contains(text)) {
          _selectedFacilities.add(text);
        }
        _customFacilityCtrl.clear();
      });
    }
  }

  Future<void> _saveCourt() async {
    final pendingFacility = _customFacilityCtrl.text.trim();
    if (pendingFacility.isNotEmpty) {
      if (!_availableFacilities.contains(pendingFacility)) {
        _availableFacilities.add(pendingFacility);
      }
      if (!_selectedFacilities.contains(pendingFacility)) {
        _selectedFacilities.add(pendingFacility);
      }
      _customFacilityCtrl.clear();
    }

    if (!_formKey.currentState!.validate()) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Please fill in all required court fields correctly.'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    
    setState(() => _isSaving = true);

    List<Map<String, dynamic>> hourlyPrices = [];
    final morningStandard = double.tryParse(_dayRateCtrl.text) ?? 0;
    final morningDiscount = double.tryParse(_dayDiscountCtrl.text) ?? 0;
    final isMorningDiscountActive = _enableDayDiscount && morningDiscount > 0;
    final effectiveMorningRate = isMorningDiscountActive ? morningDiscount : morningStandard;

    final afternoonStandard = double.tryParse(_afternoonRateCtrl.text) ?? morningStandard;
    final afternoonDiscount = double.tryParse(_afternoonDiscountCtrl.text) ?? 0;
    final isAfternoonDiscountActive = _enableAfternoonDiscount && afternoonDiscount > 0;
    final effectiveAfternoonRate = isAfternoonDiscountActive ? afternoonDiscount : afternoonStandard;

    final eveningStandard = double.tryParse(_nightRateCtrl.text) ?? 0;
    final eveningDiscount = double.tryParse(_nightDiscountCtrl.text) ?? 0;
    final isEveningDiscountActive = _enableNightDiscount && eveningDiscount > 0;
    final effectiveEveningRate = isEveningDiscountActive ? eveningDiscount : eveningStandard;

    final List<double> nonZeroRates = [
      effectiveMorningRate,
      effectiveAfternoonRate,
      effectiveEveningRate,
    ].where((r) => r > 0).toList();
    final double baseStartingRate = nonZeroRates.isNotEmpty
        ? nonZeroRates.reduce((a, b) => a < b ? a : b)
        : effectiveMorningRate;

    for (int i = 0; i < 24; i++) {
      final tier = _getTierForHour(i);

      final double standard;
      final double discount;
      final bool isActive;
      final double effectivePrice;
      final String appliesTo;

      if (tier == 'morning') {
        standard = morningStandard;
        discount = morningDiscount;
        isActive = isMorningDiscountActive;
        effectivePrice = effectiveMorningRate;
        appliesTo = _dayDiscountAppliesTo;
      } else if (tier == 'afternoon') {
        standard = afternoonStandard;
        discount = afternoonDiscount;
        isActive = isAfternoonDiscountActive;
        effectivePrice = effectiveAfternoonRate;
        appliesTo = _afternoonDiscountAppliesTo;
      } else {
        standard = eveningStandard;
        discount = eveningDiscount;
        isActive = isEveningDiscountActive;
        effectivePrice = effectiveEveningRate;
        appliesTo = _nightDiscountAppliesTo;
      }

      final timeString = '${i.toString().padLeft(2, '0')}:00';

      hourlyPrices.add({
        'time': timeString,
        'tier': tier,
        'price': effectivePrice,
        'standardPrice': standard,
        'discountPrice': discount,
        'isDiscountActive': isActive,
        'discountAppliesTo': appliesTo,
        'discount_applies_to': appliesTo,
        'discountDays': appliesTo,
        'discount_days': appliesTo,
        'dayStartHour': _dayStartHour,
        'day_start_hour': _dayStartHour,
        'afternoonStartHour': _afternoonStartHour,
        'afternoon_start_hour': _afternoonStartHour,
        'nightStartHour': _nightStartHour,
        'night_start_hour': _nightStartHour,
      });
    }

    final prefs = await SharedPreferences.getInstance();
    final userStr = prefs.getString('user');
    Map<String, dynamic> ownerPaymentMap = {};
    if (userStr != null) {
      try {
        final uObj = json.decode(userStr);
        ownerPaymentMap = {
          'qr_code_url': uObj['qr_code_url'] ?? uObj['payment_qr_url'] ?? '',
          'payment_qr_url': uObj['qr_code_url'] ?? uObj['payment_qr_url'] ?? '',
          'gcash_number': uObj['gcash_number'] ?? '',
          'paymaya_number': uObj['paymaya_number'] ?? uObj['maya_number'] ?? '',
          'bank_account': uObj['bank_account'] ?? '',
          'bank_account_name': uObj['bank_account_name'] ?? uObj['bank_name'] ?? '',
          'payment_instructions': uObj['payment_instructions'] ?? uObj['instructions'] ?? '',
        };
      } catch (_) {}
    }
    ownerPaymentMap['day_start_hour'] = _dayStartHour;
    ownerPaymentMap['dayStartHour'] = _dayStartHour;
    ownerPaymentMap['afternoon_start_hour'] = _afternoonStartHour;
    ownerPaymentMap['afternoonStartHour'] = _afternoonStartHour;
    ownerPaymentMap['night_start_hour'] = _nightStartHour;
    ownerPaymentMap['nightStartHour'] = _nightStartHour;

    String courtNumberVal = _numberCtrl.text.trim();
    if (courtNumberVal.isEmpty && _nameCtrl.text.trim().isNotEmpty) {
      final match = RegExp(r'(\d+)\s*$').firstMatch(_nameCtrl.text.trim());
      if (match != null) {
        courtNumberVal = match.group(1)!;
      }
    }

    final courtData = {
      'ownerEmail': widget.userEmail,
      'venue_name': _venueNameCtrl.text.trim(),
      'venueName': _venueNameCtrl.text.trim(),
      'venue': _venueNameCtrl.text.trim(),
      'name': _nameCtrl.text,
      'is_verified': _isVerified,
      'isVerified': _isVerified,
      'courtNumber': courtNumberVal,
      'court_number': courtNumberVal,
      'address': _addressCtrl.text,
      'latitude': double.tryParse(_latCtrl.text),
      'longitude': double.tryParse(_lngCtrl.text),
      'description': _descCtrl.text,
      'basePrice': baseStartingRate,
      'base_price': baseStartingRate,
      'hourlyPrices': hourlyPrices,
      'hourly_prices': hourlyPrices,
      'facilities': _selectedFacilities,
      'openTime': _openTimeCtrl.text,
      'open_time': _openTimeCtrl.text,
      'closeTime': _closeTimeCtrl.text,
      'close_time': _closeTimeCtrl.text,
      'logoUrl': _logoUrlCtrl.text.trim(),
      'logo_url': _logoUrlCtrl.text.trim(),
      'icon': _logoUrlCtrl.text.trim(),
      'images': _courtPhotos,
      'photos': _courtPhotos,
      'dayRate': morningStandard,
      'day_rate': morningStandard,
      'dayDiscountRate': morningDiscount,
      'day_discount_rate': morningDiscount,
      'isDayDiscountActive': isMorningDiscountActive,
      'is_day_discount_active': isMorningDiscountActive,
      'dayDiscountAppliesTo': _dayDiscountAppliesTo,
      'day_discount_applies_to': _dayDiscountAppliesTo,
      'dayDiscountDays': _dayDiscountAppliesTo,
      'day_discount_days': _dayDiscountAppliesTo,
      'afternoonRate': afternoonStandard,
      'afternoon_rate': afternoonStandard,
      'afternoonDiscountRate': afternoonDiscount,
      'afternoon_discount_rate': afternoonDiscount,
      'isAfternoonDiscountActive': isAfternoonDiscountActive,
      'is_afternoon_discount_active': isAfternoonDiscountActive,
      'afternoonDiscountAppliesTo': _afternoonDiscountAppliesTo,
      'afternoon_discount_applies_to': _afternoonDiscountAppliesTo,
      'nightRate': eveningStandard,
      'night_rate': eveningStandard,
      'night_price': eveningStandard,
      'nightDiscountRate': eveningDiscount,
      'night_discount_rate': eveningDiscount,
      'isNightDiscountActive': isEveningDiscountActive,
      'is_night_discount_active': isEveningDiscountActive,
      'nightDiscountAppliesTo': _nightDiscountAppliesTo,
      'night_discount_applies_to': _nightDiscountAppliesTo,
      'nightDiscountDays': _nightDiscountAppliesTo,
      'night_discount_days': _nightDiscountAppliesTo,
      'dayStartHour': _dayStartHour,
      'day_start_hour': _dayStartHour,
      'day_start': _dayStartHour,
      'dayStart': _dayStartHour,
      'afternoonStartHour': _afternoonStartHour,
      'afternoon_start_hour': _afternoonStartHour,
      'nightStartHour': _nightStartHour,
      'night_start_hour': _nightStartHour,
      'night_start': _nightStartHour,
      'nightStart': _nightStartHour,
      'maxFreeHours': _maxFreeHours,
      'max_free_hours': _maxFreeHours,
      'freeExcessRate': double.tryParse(_freeExcessRateCtrl.text.trim()) ?? 0.0,
      'free_excess_rate': double.tryParse(_freeExcessRateCtrl.text.trim()) ?? 0.0,
      'bookingPolicy': _bookingPolicyCtrl.text.trim(),
      'booking_policy': _bookingPolicyCtrl.text.trim(),
      'aboutVenue': _aboutVenueCtrl.text.trim(),
      'about_venue': _aboutVenueCtrl.text.trim(),
      'faq': _faqCtrl.text.trim(),
      'owner_payment': ownerPaymentMap,
      'ownerPayment': ownerPaymentMap,
    };

    final Map<String, dynamic> res;
    if (widget.court != null) {
      if (widget.court is Map) {
        (widget.court as Map)['facilities'] = List<String>.from(_selectedFacilities);
        (widget.court as Map)['court_facilities'] = List<String>.from(_selectedFacilities);
        (widget.court as Map)['amenities'] = List<String>.from(_selectedFacilities);
      }
      res = await _apiService.updateCourt(widget.court!['id'], courtData);
    } else {
      res = await _apiService.addCourt(courtData);
    }
    
    setState(() => _isSaving = false);

    if (res['success'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.court != null ? 'Court updated successfully!' : 'Court added successfully!'))
      );
      Navigator.pop(context, true); // Return true to indicate success
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res['message'] ?? 'Error saving court')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.court != null;
    return Scaffold(
      backgroundColor: Color(0xFFF7F7F7),
      appBar: AppBar(
        title: Text(isEditing ? 'Edit Court' : 'Add New Court', style: TextStyle(color: AppColors.richBlack, fontWeight: FontWeight.bold)),
        backgroundColor: AppColors.softWhite,
        elevation: 0,
        iconTheme: IconThemeData(color: AppColors.richBlack),
      ),
      body: _isSaving 
          ? Center(child: CircularProgressIndicator()) 
          : SingleChildScrollView(
              padding: EdgeInsets.all(24),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildSectionTitle('Basic Information'),
                    _buildTextField('Venue Name (e.g. AMINOVA COURT)', _venueNameCtrl, required: true),
                    SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: _isVerified ? const Color(0xFFE3F2FD) : Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: _isVerified ? Colors.blue.shade300 : Colors.grey.shade300),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.verified_rounded, color: _isVerified ? Colors.blue.shade700 : Colors.grey.shade400, size: 22),
                              const SizedBox(width: 10),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Verified Venue',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _isVerified ? Colors.blue.shade900 : AppColors.richBlack),
                                  ),
                                  Text(
                                    _isVerified ? 'Displays "Verified Venue" badge in Nearby Venues' : 'Venue will not display the verified badge',
                                    style: TextStyle(fontSize: 11, color: _isVerified ? Colors.blue.shade700 : Colors.grey.shade600),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          Switch(
                            value: _isVerified,
                            activeColor: Colors.blue.shade600,
                            onChanged: (val) => setState(() => _isVerified = val),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(flex: 3, child: _buildTextField('Court Name (e.g. Court 1)', _nameCtrl, required: true)),
                        SizedBox(width: 16),
                        Expanded(flex: 2, child: _buildTextField('Court #', _numberCtrl, required: false, isNumber: true)),
                      ],
                    ),
                    SizedBox(height: 16),
                    _buildTextField('Court Address', _addressCtrl, required: true),
                    SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(child: _buildTextField('Latitude', _latCtrl, isNumber: true, required: false)),
                        SizedBox(width: 16),
                        Expanded(child: _buildTextField('Longitude', _lngCtrl, isNumber: true, required: false)),
                      ],
                    ),
                    SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: () async {
                        final lat = double.tryParse(_latCtrl.text);
                        final lng = double.tryParse(_lngCtrl.text);
                        LatLng? initialLocation;
                        if (lat != null && lng != null) {
                          initialLocation = LatLng(lat, lng);
                        }
                        final LatLng? pickedLocation = await Navigator.push(
                          context,
                          MaterialPageRoute(builder: (context) => MapPickerScreen(initialLocation: initialLocation)),
                        );
                        if (pickedLocation != null) {
                          setState(() {
                            _latCtrl.text = pickedLocation.latitude.toString();
                            _lngCtrl.text = pickedLocation.longitude.toString();
                          });
                        }
                      },
                      icon: Icon(Icons.map, color: AppColors.softWhite),
                      label: Text('Pick Location on Map', style: TextStyle(color: AppColors.softWhite)),
                      style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryGreen),
                    ),
                    SizedBox(height: 16),
                    _buildTextField('Description', _descCtrl, maxLines: 3),
                    SizedBox(height: 24),
                    _buildSectionTitle('Court / Business Logo'),
                    Text('Upload your court or business logo from your phone camera or photo gallery directly to Cloudinary.', style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
                    SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: _isUploadingLogo ? null : () => _showImageSourceActionSheet(isLogo: true),
                      icon: _isUploadingLogo 
                        ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.softWhite))
                        : Icon(Icons.add_a_photo, color: AppColors.softWhite),
                      label: Text(_isUploadingLogo ? 'Uploading to Cloudinary...' : 'Upload Logo from Phone', style: TextStyle(color: AppColors.softWhite, fontWeight: FontWeight.bold)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryGreen,
                        padding: EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    SizedBox(height: 12),
                    _buildTextField('Logo Image URL', _logoUrlCtrl),
                    if (_logoUrlCtrl.text.trim().isNotEmpty) ...[
                      SizedBox(height: 8),
                      Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: AppColors.primaryGreen, width: 2),
                              boxShadow: [
                                BoxShadow(color: Colors.black12, blurRadius: 4),
                              ],
                            ),
                            child: ClipOval(
                              child: Image.network(
                                _logoUrlCtrl.text.trim(),
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Icon(Icons.broken_image, size: 20, color: Colors.grey),
                              ),
                            ),
                          ),
                          SizedBox(width: 10),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Logo Active', style: TextStyle(color: AppColors.primaryGreen, fontSize: 12, fontWeight: FontWeight.bold)),
                              Text('Hosted on Cloudinary', style: TextStyle(color: Colors.grey.shade600, fontSize: 11)),
                            ],
                          ),
                        ],
                      ),
                    ],

                    SizedBox(height: 24),
                    _buildSectionTitle('Court / Venue Photos'),
                    Text('Add photos of your pickleball court surface, lighting, and facilities from your phone camera or gallery.', style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
                    SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: _isUploadingPhoto ? null : () => _showImageSourceActionSheet(isLogo: false),
                      icon: _isUploadingPhoto
                          ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.softWhite))
                          : Icon(Icons.photo_camera_back, color: AppColors.softWhite),
                      label: Text(
                        _isUploadingPhoto ? 'Uploading Court Photo...' : 'Add Court Photo from Phone',
                        style: TextStyle(color: AppColors.softWhite, fontWeight: FontWeight.bold),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryGreen,
                        padding: EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    if (_courtPhotos.isNotEmpty) ...[
                      SizedBox(height: 14),
                      Container(
                        height: 100,
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          itemCount: _courtPhotos.length,
                          itemBuilder: (context, index) {
                            final photoUrl = _courtPhotos[index];
                            return Container(
                              margin: EdgeInsets.only(right: 12),
                              child: Stack(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: Image.network(
                                      photoUrl,
                                      width: 100,
                                      height: 100,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Container(
                                        width: 100,
                                        height: 100,
                                        color: Colors.grey.shade300,
                                        child: Icon(Icons.broken_image, color: Colors.grey),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    top: 4,
                                    right: 4,
                                    child: GestureDetector(
                                      onTap: () {
                                        setState(() {
                                          _courtPhotos.removeAt(index);
                                        });
                                      },
                                      child: Container(
                                        padding: EdgeInsets.all(4),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withOpacity(0.7),
                                          shape: BoxShape.circle,
                                        ),
                                        child: Icon(Icons.close, color: Colors.white, size: 14),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ],

                    SizedBox(height: 24),
                    _buildSectionTitle('Operating Hours'),
                    Text('Set your opening and closing time (24-hour format, e.g. 08:00 and 22:00). Enter 00:00 to 23:59 for 24-hour operation.', style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
                    SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: _buildTextField(
                            'Open Time',
                            _openTimeCtrl,
                            required: true,
                            isNumber: false,
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        SizedBox(width: 16),
                        Expanded(
                          child: _buildTextField(
                            'Close Time',
                            _closeTimeCtrl,
                            required: true,
                            isNumber: false,
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                      ],
                    ),

                    SizedBox(height: 28),
                    _buildSectionTitle('Pricing & Time Schedule Setup'),
                    Text('Set standard rates and customize when Morning, Afternoon, and Prime Evening hours start. Hours outside Operating Hours are automatically hidden.', style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
                    SizedBox(height: 16),

                    // 3-TIER TIME BOUNDARIES CONFIG CARD
                    Container(
                      padding: EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.softWhite,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.schedule, color: AppColors.primaryGreen, size: 20),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Rate Time Boundaries (3 Tiers)',
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.richBlack),
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Set when Morning, Afternoon, and Prime Evening rates begin for your court.',
                            style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                          ),
                          SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Morning', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.amber.shade900)),
                                    SizedBox(height: 4),
                                    DropdownButtonFormField<int>(
                                      value: _dayStartHour,
                                      isExpanded: true,
                                      decoration: InputDecoration(
                                        contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                      ),
                                      items: List.generate(24, (i) => i).map((h) {
                                        return DropdownMenuItem<int>(
                                          value: h,
                                          child: Text(_formatShortHour(h), style: TextStyle(fontSize: 12)),
                                        );
                                      }).toList(),
                                      onChanged: (val) {
                                        if (val != null) {
                                          setState(() {
                                            _dayStartHour = val;
                                            _ensureValidBoundaries('morning');
                                          });
                                        }
                                      },
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Afternoon', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.orange.shade800)),
                                    SizedBox(height: 4),
                                    DropdownButtonFormField<int>(
                                      value: _afternoonStartHour,
                                      isExpanded: true,
                                      decoration: InputDecoration(
                                        contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                      ),
                                      items: List.generate(24, (i) => i).map((h) {
                                        return DropdownMenuItem<int>(
                                          value: h,
                                          child: Text(_formatShortHour(h), style: TextStyle(fontSize: 12)),
                                        );
                                      }).toList(),
                                      onChanged: (val) {
                                        if (val != null) {
                                          setState(() {
                                            _afternoonStartHour = val;
                                            _ensureValidBoundaries('afternoon');
                                          });
                                        }
                                      },
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Prime Eve', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.indigo.shade700)),
                                    SizedBox(height: 4),
                                    DropdownButtonFormField<int>(
                                      value: _nightStartHour,
                                      isExpanded: true,
                                      decoration: InputDecoration(
                                        contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                      ),
                                      items: List.generate(24, (i) => i).map((h) {
                                        return DropdownMenuItem<int>(
                                          value: h,
                                          child: Text(_formatShortHour(h), style: TextStyle(fontSize: 12)),
                                        );
                                      }).toList(),
                                      onChanged: (val) {
                                        if (val != null) {
                                          setState(() {
                                            _nightStartHour = val;
                                            _ensureValidBoundaries('evening');
                                          });
                                        }
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    SizedBox(height: 16),

                    // 1. MORNING RATE CARD
                    _buildRateTierCard(
                      title: 'Morning Rate',
                      timeRange: _effectiveTierRangeLabel('morning'),
                      icon: Icons.wb_twilight,
                      iconColor: Colors.amber.shade800,
                      rateCtrl: _dayRateCtrl,
                      discountCtrl: _dayDiscountCtrl,
                      enableDiscount: _enableDayDiscount,
                      onToggleDiscount: (val) => setState(() => _enableDayDiscount = val),
                      appliesTo: _dayDiscountAppliesTo,
                      onAppliesToChanged: (val) => setState(() => _dayDiscountAppliesTo = val),
                      promoTierLabel: 'morning',
                    ),

                    SizedBox(height: 16),

                    // 2. AFTERNOON RATE CARD
                    _buildRateTierCard(
                      title: 'Afternoon Rate',
                      timeRange: _effectiveTierRangeLabel('afternoon'),
                      icon: Icons.wb_sunny,
                      iconColor: Colors.orange.shade700,
                      rateCtrl: _afternoonRateCtrl,
                      discountCtrl: _afternoonDiscountCtrl,
                      enableDiscount: _enableAfternoonDiscount,
                      onToggleDiscount: (val) => setState(() => _enableAfternoonDiscount = val),
                      appliesTo: _afternoonDiscountAppliesTo,
                      onAppliesToChanged: (val) => setState(() => _afternoonDiscountAppliesTo = val),
                      promoTierLabel: 'afternoon',
                    ),

                    SizedBox(height: 16),

                    // 3. PRIME EVENING RATE CARD
                    _buildRateTierCard(
                      title: 'Prime Evening Rate',
                      timeRange: _effectiveTierRangeLabel('evening'),
                      icon: Icons.nights_stay,
                      iconColor: Colors.indigo.shade700,
                      rateCtrl: _nightRateCtrl,
                      discountCtrl: _nightDiscountCtrl,
                      enableDiscount: _enableNightDiscount,
                      onToggleDiscount: (val) => setState(() => _enableNightDiscount = val),
                      appliesTo: _nightDiscountAppliesTo,
                      onAppliesToChanged: (val) => setState(() => _nightDiscountAppliesTo = val),
                      promoTierLabel: 'prime evening',
                    ),

                    SizedBox(height: 16),

                    // FREE (₱0.00) SLOT MAX HOURS POLICY CARD
                    Container(
                      padding: EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.teal.shade200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.timer_outlined, color: AppColors.primaryGreen, size: 20),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Free (₱0.00) Timeslot Limit',
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.richBlack),
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 4),
                          Text(
                            'If any timeslot is priced at ₱0.00, limit how many free hours each player can book per day.',
                            style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                          ),
                          SizedBox(height: 12),
                          DropdownButtonFormField<int>(
                            value: const [0, 1, 2, 3, 4, 5, 6].contains(_maxFreeHours) ? _maxFreeHours : 2,
                            decoration: InputDecoration(
                              labelText: 'Max Free Hours per Player / Day',
                              filled: true,
                              fillColor: Colors.grey.shade50,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                            ),
                            items: const [
                              DropdownMenuItem(value: 1, child: Text('1 hour max per day')),
                              DropdownMenuItem(value: 2, child: Text('2 hours max per day (Default)')),
                              DropdownMenuItem(value: 3, child: Text('3 hours max per day')),
                              DropdownMenuItem(value: 4, child: Text('4 hours max per day')),
                              DropdownMenuItem(value: 5, child: Text('5 hours max per day')),
                              DropdownMenuItem(value: 6, child: Text('6 hours max per day')),
                              DropdownMenuItem(value: 0, child: Text('Unlimited (No cap)')),
                            ],
                            onChanged: (val) {
                              if (val != null) setState(() => _maxFreeHours = val);
                            },
                          ),
                          if (_maxFreeHours > 0) ...[
                            SizedBox(height: 12),
                            TextFormField(
                              controller: _freeExcessRateCtrl,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              decoration: InputDecoration(
                                prefixText: '₱ ',
                                labelText: 'Rate Beyond Free Limit (₱/hr)',
                                helperText: '0 = block extra hours. Enter e.g. 150 to charge ₱150/hr beyond $_maxFreeHours free hr${_maxFreeHours > 1 ? 's' : ''}.',
                                helperMaxLines: 2,
                                filled: true,
                                fillColor: Colors.grey.shade50,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    SizedBox(height: 32),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _buildSectionTitle('About This Venue'),
                        TextButton.icon(
                          onPressed: () {
                            setState(() {
                              _aboutVenueCtrl.text = 'Welcome to our premier pickleball facility! Designed for players of all skill levels, our venue features professional-grade court surfaces, high-intensity LED lighting for evening games, spacious spectator seating, clean restrooms, and a welcoming community atmosphere.';
                            });
                          },
                          icon: Icon(Icons.refresh, size: 14, color: AppColors.primaryGreen),
                          label: Text('Use Default Template', style: TextStyle(color: AppColors.primaryGreen, fontSize: 11, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                    Text('Provide players with background details, rules, and highlights of your court facility.', style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
                    SizedBox(height: 12),
                    _buildTextField('Venue Overview & Highlights', _aboutVenueCtrl, maxLines: 4),

                    SizedBox(height: 32),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _buildSectionTitle('Booking Policy'),
                        TextButton.icon(
                          onPressed: () {
                            setState(() {
                              _bookingPolicyCtrl.text = '• Reservation & Payment: All bookings must be completed and confirmed prior to court entry.\n• Cancellation Policy: Free cancellation up to 24 hours before your reserved start time. Cancellations within 24 hours are non-refundable.\n• Arrival & Check-In: Please arrive 10-15 minutes before your scheduled slot. Late arrivals will not extend your reserved time.\n• Court Etiquette: Non-marking athletic shoes are strictly required to maintain court surface quality.';
                            });
                          },
                          icon: Icon(Icons.refresh, size: 14, color: AppColors.primaryGreen),
                          label: Text('Use Default Template', style: TextStyle(color: AppColors.primaryGreen, fontSize: 11, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                    Text('Specify rules, cancellation windows, and player guidelines for reservations.', style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
                    SizedBox(height: 12),
                    _buildTextField('Rules & Cancellation Policy', _bookingPolicyCtrl, maxLines: 4),

                    SizedBox(height: 32),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _buildSectionTitle('Frequently Asked Questions (FAQ)'),
                        TextButton.icon(
                          onPressed: () {
                            setState(() {
                              _faqCtrl.text = 'Q: Are paddles and balls available for rent or purchase?\nA: Yes! High-quality rental paddles and pickleballs are available at the front desk.\n\nQ: Is on-site parking available for players?\nA: Yes, we provide free dedicated parking directly adjacent to the venue.\n\nQ: What footwear is allowed on the courts?\nA: Only non-marking court or athletic shoes are permitted.\n\nQ: Can I host Open Plays or Pasalo transfers here?\nA: Absolutely! You can post Open Plays or offer Pasalo slots directly through the app.';
                            });
                          },
                          icon: Icon(Icons.refresh, size: 14, color: AppColors.primaryGreen),
                          label: Text('Use Default Template', style: TextStyle(color: AppColors.primaryGreen, fontSize: 11, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                    Text('Add common questions and answers for players (e.g., parking, equipment, attire).', style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
                    SizedBox(height: 12),
                    _buildTextField('Questions & Answers (e.g. Q: Parking? A: Yes)', _faqCtrl, maxLines: 5),
                    SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _customFacilityCtrl,
                            decoration: InputDecoration(
                              hintText: 'Add custom facility (e.g. Pro Shop, Showers)',
                              hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 13),
                              filled: true,
                              fillColor: AppColors.softWhite,
                              contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
                              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
                              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: AppColors.primaryGreen, width: 1.5)),
                            ),
                            onSubmitted: (_) => _addCustomFacility(),
                          ),
                        ),
                        SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: _addCustomFacility,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryGreen,
                            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          child: Text('+ Add', style: TextStyle(color: AppColors.softWhite, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                    if (_presetFacilities.where((p) => !_availableFacilities.contains(p)).isNotEmpty) ...[
                      SizedBox(height: 10),
                      Text('Quick Add Common Features:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey.shade700)),
                      SizedBox(height: 4),
                      Wrap(
                        spacing: 6.0,
                        runSpacing: 4.0,
                        children: _presetFacilities.where((p) => !_availableFacilities.contains(p)).map((preset) {
                          return ActionChip(
                            avatar: Icon(Icons.add, size: 14, color: AppColors.primaryGreen),
                            label: Text(preset, style: TextStyle(fontSize: 11, color: AppColors.richBlack)),
                            backgroundColor: Colors.grey.shade100,
                            padding: EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                            onPressed: () {
                              setState(() {
                                if (!_availableFacilities.contains(preset)) {
                                  _availableFacilities.add(preset);
                                }
                                if (!_selectedFacilities.contains(preset)) {
                                  _selectedFacilities.add(preset);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ],
                    SizedBox(height: 14),
                    Text('Active Court Facilities & Features', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.richBlack)),
                    Text('Tap a feature chip to toggle selection. Tap the (x) on any feature chip to delete it.', style: TextStyle(color: Colors.grey.shade600, fontSize: 11)),
                    SizedBox(height: 8),
                    Wrap(
                      spacing: 8.0,
                      runSpacing: 6.0,
                      children: _availableFacilities.map((facility) {
                        final isSelected = _selectedFacilities.contains(facility);
                        return InputChip(
                          label: Text(facility),
                          selected: isSelected,
                          onSelected: (selected) {
                            setState(() {
                              if (selected) {
                                if (!_selectedFacilities.contains(facility)) {
                                  _selectedFacilities.add(facility);
                                }
                              } else {
                                _selectedFacilities.remove(facility);
                                _availableFacilities.remove(facility);
                              }
                            });
                          },
                          onDeleted: () {
                            setState(() {
                              _selectedFacilities.remove(facility);
                              _availableFacilities.remove(facility);
                            });
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Deleted facility feature: "$facility"'),
                                duration: Duration(seconds: 2),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          },
                          deleteIcon: Icon(Icons.cancel, size: 16),
                          deleteIconColor: isSelected ? AppColors.primaryGreen : Colors.red.shade400,
                          selectedColor: Color(0xFFE2F999),
                          checkmarkColor: AppColors.primaryGreen,
                          labelStyle: TextStyle(
                            color: isSelected ? AppColors.primaryGreen : AppColors.richBlack,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          ),
                        );
                      }).toList(),
                    ),
                    
                    SizedBox(height: 32),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _saveCourt,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryGreen,
                          padding: EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        child: Text(isEditing ? 'Save Changes' : 'Add Court', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.softWhite)),
                      ),
                    ),
                    SizedBox(height: 32),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildRateTierCard({
    required String title,
    required String timeRange,
    required IconData icon,
    required Color iconColor,
    required TextEditingController rateCtrl,
    required TextEditingController discountCtrl,
    required bool enableDiscount,
    required ValueChanged<bool> onToggleDiscount,
    required String appliesTo,
    required ValueChanged<String> onAppliesToChanged,
    required String promoTierLabel,
  }) {
    final normalizedApplies = ['ALL', 'WEEKDAYS', 'WEEKENDS'].contains(appliesTo.toUpperCase())
        ? appliesTo.toUpperCase()
        : 'ALL';

    return Container(
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.softWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: enableDiscount ? AppColors.primaryGreen : Colors.grey.shade200,
          width: enableDiscount ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: iconColor, size: 20),
              SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.richBlack),
                    ),
                    Text(
                      timeRange,
                      style: TextStyle(fontSize: 11, color: Colors.grey.shade600, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    enableDiscount ? 'Promo ON' : 'Promo OFF',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: enableDiscount ? AppColors.primaryGreen : Colors.grey,
                    ),
                  ),
                  Switch(
                    value: enableDiscount,
                    activeColor: AppColors.primaryGreen,
                    onChanged: onToggleDiscount,
                  ),
                ],
              ),
            ],
          ),
          SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _buildTextField('Standard Rate (₱/hr)', rateCtrl, isNumber: true, required: true)),
              if (enableDiscount) ...[
                SizedBox(width: 12),
                Expanded(child: _buildTextField('Discounted Rate (₱/hr)', discountCtrl, isNumber: true, required: true)),
              ],
            ],
          ),
          if (enableDiscount) ...[
            SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: normalizedApplies,
              decoration: InputDecoration(
                labelText: 'Applies Promo On',
                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
              items: [
                DropdownMenuItem(value: 'ALL', child: Text('All Days (Mon - Sun)', style: TextStyle(fontSize: 13))),
                DropdownMenuItem(value: 'WEEKDAYS', child: Text('Weekdays Only (Mon - Fri)', style: TextStyle(fontSize: 13))),
                DropdownMenuItem(value: 'WEEKENDS', child: Text('Weekends Only (Sat - Sun)', style: TextStyle(fontSize: 13))),
              ],
              onChanged: (val) {
                if (val != null) onAppliesToChanged(val);
              },
            ),
            Padding(
              padding: const EdgeInsets.only(top: 8.0),
              child: Text(
                'PROMO ACTIVE: Players will book at the discounted $promoTierLabel rate on ${normalizedApplies == 'WEEKDAYS' ? 'Weekdays Only' : (normalizedApplies == 'WEEKENDS' ? 'Weekends Only' : 'All Days')}.',
                style: TextStyle(color: AppColors.primaryGreen, fontSize: 11, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0, top: 8.0),
      child: Text(title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.richBlack)),
    );
  }

  Widget _buildTextField(
    String label,
    TextEditingController controller, {
    bool isNumber = false,
    bool required = false,
    int maxLines = 1,
    ValueChanged<String>? onChanged,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: isNumber ? TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
      maxLines: maxLines,
      onChanged: onChanged,
      validator: required ? (value) {
        if (value == null || value.trim().isEmpty) return 'This field is required';
        return null;
      } : null,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: AppColors.richBlack.withOpacity(0.54), fontSize: 14),
        filled: true,
        fillColor: AppColors.softWhite,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade200)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: AppColors.primaryGreen, width: 1.5)),
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      ),
    );
  }
}
