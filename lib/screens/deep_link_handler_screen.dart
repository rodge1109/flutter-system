import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/api_service.dart';
import 'booking_screen.dart';
import 'dashboard_screen.dart';
import 'owner_dashboard_screen.dart';
import 'login_screen.dart';

class DeepLinkHandlerScreen extends StatefulWidget {
  final String slug;
  
  const DeepLinkHandlerScreen({Key? key, required this.slug}) : super(key: key);

  @override
  _DeepLinkHandlerScreenState createState() => _DeepLinkHandlerScreenState();
}

class _DeepLinkHandlerScreenState extends State<DeepLinkHandlerScreen> {
  final ApiService _apiService = ApiService();

  @override
  void initState() {
    super.initState();
    _processDeepLink();
  }

  Widget _getScreenForUser(String? userStr) {
    if (userStr == null) return LoginScreen();
    try {
      final userObj = json.decode(userStr);
      final role = userObj['role'];
      if (role == 'court_owner' || role == 'owner') {
        return OwnerDashboardScreen();
      }
    } catch (e) {
      debugPrint('Error parsing user json in deep link: $e');
    }
    return DashboardScreen();
  }

  Future<void> _processDeepLink() async {
    try {
      final services = await _apiService.fetchRawServices();
      
      if (services.isNotEmpty) {
        final List<String> fallbackImages = [
          'https://res.cloudinary.com/doxih7ab3/image/upload/v1784821555/queuing-system-uploads/1784821552618-505155.jpg',
          'https://res.cloudinary.com/doxih7ab3/image/upload/v1784821986/queuing-system-uploads/1784821985216-132187.jpg',
          'https://res.cloudinary.com/doxih7ab3/image/upload/v1784904651/queuing-system-uploads/1784904649498-925226.jpg',
        ];

        List<Map<String, dynamic>> courts = services.asMap().entries.map((entry) {
            int idx = entry.key;
            var s = entry.value;
            String rawPrice = (s['price'] ?? '300').toString().replaceAll(RegExp(r'[^0-9.]'), '');
            if (rawPrice.isEmpty) {
              rawPrice = '300';
            } else {
              rawPrice = (double.tryParse(rawPrice) ?? 300).toStringAsFixed(0);
            }
            
            String addr = (s['address'] ?? '').toString().isNotEmpty ? s['address'] : ((s['description'] ?? '').toString().isNotEmpty ? s['description'] : 'Cayang, Bogo');

            String imageUrl = fallbackImages[idx % fallbackImages.length];
            String iconStr = (s['icon'] ?? '').toString();
            if (iconStr.startsWith('http') || iconStr.startsWith('/uploads')) {
              imageUrl = iconStr.startsWith('/uploads') ? 'https://pickle-system.onrender.com$iconStr' : iconStr;
            }
            
            return {
              'id': s['id'].toString(),
              'name': s['name'] ?? 'Court',
              'address': addr,
              'price': rawPrice,
              'image': imageUrl,
              'latitude': s['latitude'],
              'longitude': s['longitude'],
              'facilities': s['facilities'] ?? [],
              'ownerEmail': s['owner_email'] ?? s['email'] ?? '',
              'venueName': s['venue_name'] ?? s['venueName'] ?? '',
              'logo': s['logo_url'] ?? s['logo'] ?? '',
              'about_venue': s['about_venue'] ?? s['aboutVenue'] ?? '',
              'booking_policy': s['booking_policy'] ?? s['bookingPolicy'] ?? '',
              'faq': s['faq'] ?? '',
              'variable_prices': s['variable_prices'] ?? s['variablePrices'] ?? s['hourly_prices'] ?? s['hourlyPrices'],
              'hourly_prices': s['hourly_prices'] ?? s['hourlyPrices'] ?? s['variable_prices'] ?? s['variablePrices'],
              'day_start_hour': s['day_start_hour'] ?? s['dayStartHour'],
              'night_start_hour': s['night_start_hour'] ?? s['nightStartHour'],
              'day_price': s['day_price'] ?? s['dayPrice'] ?? s['day_rate'] ?? s['dayRate'],
              'night_price': s['night_price'] ?? s['nightPrice'] ?? s['night_rate'] ?? s['nightRate'],
              'base_price': s['base_price'] ?? s['basePrice'],
              'max_free_hours': s['max_free_hours'] ?? s['maxFreeHours'] ?? 2,
              'maxFreeHours': s['max_free_hours'] ?? s['maxFreeHours'] ?? 2,
              'free_excess_rate': s['free_excess_rate'] ?? s['freeExcessRate'] ?? 0,
              'freeExcessRate': s['free_excess_rate'] ?? s['freeExcessRate'] ?? 0,
              'owner_payment': s['owner_payment'] ?? s['ownerPayment'],
              'gcash_number': s['gcash_number'] ?? s['gcash'],
              'paymaya_number': s['paymaya_number'] ?? s['paymaya'],
              'qr_code_url': s['qr_code_url'] ?? s['payment_qr_url'] ?? s['qr_code'],
              'open_time': s['open_time'] ?? s['openTime'],
              'openTime': s['open_time'] ?? s['openTime'],
              'close_time': s['close_time'] ?? s['closeTime'],
              'closeTime': s['close_time'] ?? s['closeTime'],
              'photos': s['photos'] ?? s['images'] ?? [],
              'images': s['images'] ?? s['photos'] ?? [],
              'is_verified': s['is_verified'] ?? s['isVerified'] ?? false,
              'isVerified': s['is_verified'] ?? s['isVerified'] ?? false,
            };
        }).toList();

        // Group logic: clean names removing colors, court/ct/#, parentheses
        Map<String, List<Map<String, dynamic>>> venueGroups = {};
        for (var court in courts) {
          String? explicitVenue = court['venue_name'] ?? court['venueName'] ?? court['venue'];
          String ownerEmail = court['email'] ?? court['owner_email'] ?? court['ownerEmail'] ?? '';
          
          String cleanVenueName = '';
          if (explicitVenue != null && explicitVenue.toString().trim().isNotEmpty) {
            cleanVenueName = explicitVenue.toString().trim();
          } else {
            String rawName = court['name'] ?? 'Court';
            cleanVenueName = rawName
                .replaceAll(RegExp(r'[\(\s\-\#]+(red|green|blue|court|ct|\d+).*$', caseSensitive: false), '')
                .trim();
            if (cleanVenueName.isEmpty || cleanVenueName.toLowerCase() == 'court') {
              String addr = court['address'] ?? 'Cayang, Bogo';
              cleanVenueName = addr.isNotEmpty ? addr : 'Pickleball & Tennis Venue';
            }
          }

          String venueKey = ownerEmail.isNotEmpty
              ? '${cleanVenueName}_$ownerEmail'.toLowerCase()
              : cleanVenueName.toLowerCase();

          if (!venueGroups.containsKey(venueKey)) {
            venueGroups[venueKey] = [];
          }
          venueGroups[venueKey]!.add(court);
        }

        List<Map<String, dynamic>> venueList = [];
        venueGroups.forEach((key, courtList) {
          final first = courtList.first;
          String vTitle = first['venue_name'] ?? first['venueName'] ?? first['venue'] ?? '';
          if (vTitle.isEmpty) {
            vTitle = first['name'].replaceAll(RegExp(r'[\(\s\-\#]+(red|green|blue|court|ct|\d+).*$', caseSensitive: false), '').trim();
            if (vTitle.isEmpty) vTitle = first['address'] ?? 'Sports Venue';
          }

          Map<String, dynamic> mergedPayment = {};
          for (var c in courtList) {
            if (c['owner_payment'] is Map) {
              mergedPayment.addAll(Map<String, dynamic>.from(c['owner_payment']));
            }
            for (var k in ['gcash_number', 'gcash', 'paymaya_number', 'maya_number', 'paymaya', 'maya', 'bank_account', 'bank_account_name', 'bank_name', 'payment_instructions', 'instructions', 'qr_code_url', 'payment_qr_url', 'qr_code']) {
              if (c[k] != null && c[k].toString().trim().isNotEmpty && c[k].toString().trim() != 'null') {
                mergedPayment[k] = c[k];
              }
            }
          }

          bool isGroupVerified = courtList.any((c) => c['is_verified'] == true || c['isVerified'] == true);

          List<String> venuePhotos = [];
          for (var c in courtList) {
            final pList = c['photos'] ?? c['images'];
            if (pList is List) {
              for (var p in pList) {
                if (p != null && p.toString().trim().startsWith('http') && !venuePhotos.contains(p.toString().trim())) {
                  venuePhotos.add(p.toString().trim());
                }
              }
            }
          }

          venueList.add({
            'venueKey': key,
            'venueName': vTitle.toUpperCase(),
            'address': first['address'] ?? 'Cayang, Bogo',
            'image': first['image'],
            'logo_url': first['logo_url'] ?? first['logo'],
            'rating': first['rating'] ?? '4.8',
            'distance': first['distance'] ?? '2.0 km away',
            'basePrice': first['price'] ?? '300',
            'sports': ['Pickleball'],
            'courts': courtList,
            'latitude': first['latitude'],
            'longitude': first['longitude'],
            'aboutVenue': first['aboutVenue'] ?? first['about_venue'],
            'bookingPolicy': first['bookingPolicy'] ?? first['booking_policy'],
            'faq': first['faq'],
            'day_start_hour': first['day_start_hour'] ?? first['dayStartHour'],
            'night_start_hour': first['night_start_hour'] ?? first['nightStartHour'],
            'owner_payment': mergedPayment,
            'ownerPayment': mergedPayment,
            'owner_email': first['owner_email'] ?? first['ownerEmail'] ?? first['email'],
            'ownerEmail': first['owner_email'] ?? first['ownerEmail'] ?? first['email'],
            'open_time': first['open_time'] ?? first['openTime'],
            'openTime': first['open_time'] ?? first['openTime'],
            'close_time': first['close_time'] ?? first['closeTime'],
            'closeTime': first['close_time'] ?? first['closeTime'],
            'gcash_number': mergedPayment['gcash_number'] ?? first['gcash_number'],
            'paymaya_number': mergedPayment['paymaya_number'] ?? first['paymaya_number'],
            'qr_code_url': mergedPayment['qr_code_url'] ?? first['qr_code_url'],
            'is_verified': isGroupVerified,
            'isVerified': isGroupVerified,
            'photos': venuePhotos,
            'images': venuePhotos,
          });
        });

        // Find match with slug matching
        Map<String, dynamic>? matchedVenue;
        String? matchedCourtName;
        final rawSlug = widget.slug.trim().toLowerCase();
        final searchSlug = rawSlug.replaceAll(RegExp(r'[^a-z0-9]'), '');

        // 1. Search venue list
        for (var venue in venueList) {
          final vName = venue['venueName'].toString().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
          final vKey = venue['venueKey'].toString().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
          
          if (vName.contains(searchSlug) || searchSlug.contains(vName) || vKey.contains(searchSlug) || searchSlug.contains(vKey)) {
            matchedVenue = venue;
            break;
          }

          final List courtsInVenue = venue['courts'] ?? [];
          for (var c in courtsInVenue) {
            final cName = (c['name'] ?? '').toString().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
            if (cName.contains(searchSlug) || searchSlug.contains(cName)) {
              matchedVenue = venue;
              break;
            }
          }
          if (matchedVenue != null) break;
        }

        // 2. Search direct courts if not found
        if (matchedVenue == null) {
          for (var court in courts) {
            final cName = (court['name'] ?? '').toString().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
            if (cName.contains(searchSlug) || searchSlug.contains(cName)) {
              for (var venue in venueList) {
                final List cList = venue['courts'] ?? [];
                if (cList.any((item) => item['id'].toString() == court['id'].toString())) {
                  matchedVenue = venue;
                  break;
                }
              }
            }
            if (matchedVenue != null) break;
          }
        }

        // Select court inside matched venue: prioritize specific requested color or AMINOVA (Red Court)
        if (matchedVenue != null) {
          final List courtsInVenue = matchedVenue['courts'] ?? [];
          if (courtsInVenue.isNotEmpty) {
            Map<String, dynamic>? courtMatch;
            if (searchSlug.contains('green')) {
              for (var c in courtsInVenue) {
                if (c['name'].toString().toLowerCase().contains('green')) {
                  courtMatch = c;
                  break;
                }
              }
            } else if (searchSlug.contains('blue')) {
              for (var c in courtsInVenue) {
                if (c['name'].toString().toLowerCase().contains('blue')) {
                  courtMatch = c;
                  break;
                }
              }
            }
            
            // Default or fallback to Red Court
            if (courtMatch == null) {
              for (var c in courtsInVenue) {
                if (c['name'].toString().toLowerCase().contains('red')) {
                  courtMatch = c;
                  break;
                }
              }
              courtMatch ??= courtsInVenue.isNotEmpty ? courtsInVenue.first : null;
            }
            matchedCourtName = courtMatch?['name'];
          }
        }

        if (!mounted) return;

        if (matchedVenue != null) {
          final prefs = await SharedPreferences.getInstance();
          final userStr = prefs.getString('user');
          
          Widget baseScreen = _getScreenForUser(userStr);
          
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => baseScreen),
            (route) => false,
          );
          
          Navigator.push(context, MaterialPageRoute(
            builder: (_) => BookingScreen(
              venue: matchedVenue,
              initialServiceName: matchedCourtName ?? matchedVenue!['venueName'],
              skipServiceSelection: false,
            )
          ));
          return;
        }
      }
    } catch (e) {
      debugPrint('Error deep linking: $e');
    }

    if (mounted) {
      // If slug wasn't matched, navigate smoothly to Dashboard/Login rather than infinite splash
      final prefs = await SharedPreferences.getInstance();
      final userStr = prefs.getString('user');
      Widget targetScreen = _getScreenForUser(userStr);
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => targetScreen));
    }
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: CircularProgressIndicator(),
      ),
    );
  }
}
