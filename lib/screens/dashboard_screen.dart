import 'package:flutter_project/theme/app_colors.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:ui';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../widgets/custom_paddle_icon.dart';
import 'package:flutter/services.dart';
import '../widgets/pickleball_icon.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/api_service.dart';
import '../models/service_model.dart';
import '../models/coach_model.dart';
import 'booking_screen.dart';
import 'package:flutter/services.dart';
import 'all_open_plays_screen.dart';
import 'profile_screen.dart';
import 'loyalty_rewards_screen.dart';
import 'notifications_screen.dart';
import 'inbox_screen.dart';
import 'chat_screen.dart';
import 'map_route_screen.dart';
import 'manage_open_plays_screen.dart';
import 'open_challenges_screen.dart';
import 'manage_challenges_screen.dart';
import 'live_broadcast_screen.dart';
import 'booking_assistant_screen.dart';
import 'super_dashboard_screen.dart';
import 'owner_dashboard_screen.dart';
import 'registration_screen.dart';
import 'login_screen.dart';
import 'pasalo_courts_screen.dart';
import 'court_pass_screen.dart';
import 'coaches_directory_screen.dart';
import 'coach_booking_screen.dart';
import 'coach_dashboard_screen.dart';
import 'coach_application_screen.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_cancellable_tile_provider/flutter_map_cancellable_tile_provider.dart';

class DashboardScreen extends StatefulWidget {
  final int initialNavIndex;
  const DashboardScreen({Key? key, this.initialNavIndex = 0}) : super(key: key);

  @override
  _DashboardScreenState createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final ApiService _apiService = ApiService();
  final TextEditingController _searchCtrl = TextEditingController();
  
  String _userName = 'Roger';
  String _userEmail = '';
  String _userRole = 'user';
  bool _isCourtOwner = false;
  String _activePortal = 'player';
  List<dynamic> _upcomingBookings = [];
  List<dynamic> _pastBookings = [];
  List<dynamic> _courtsList = [];
  List<CoachModel> _coachesList = [];
  bool _isLoadingCoaches = true;
  List<Map<String, dynamic>> _openPlays = [];
  List<Map<String, dynamic>> _openChallenges = [];
  List<Map<String, dynamic>> _pasaloCourts = [];
  List<Map<String, dynamic>> _outgoingPasaloRequests = [];
  int _unreadCount = 0;
  int _unreadMessageCount = 0;
  int _selectedNavIndex = 0;
  bool _isLoading = true;
  bool _openPlaysFetched = false;
  bool _openChallengesFetched = false;
  bool _pasaloCourtsFetched = false;
  String _selectedSportCategory = 'ALL'; // 'ALL', 'Pickleball', 'Tennis'
  Set<String> _favoriteCourts = {};
  String _searchQuery = '';
  double _filterMaxPrice = 1000;
  double _filterMinRating = 0;
  int get _activeFilterCount => (_filterMaxPrice < 1000 ? 1 : 0) + (_filterMinRating > 0 ? 1 : 0);
  Position? _currentPosition;

  Set<String> _verifiedVenuesCache = {};
  Set<String> _verifiedOwnersCache = {};
  Set<String> _verifiedCourtIdsCache = {};

  String _extractCourtLogo(dynamic c) {
    if (c == null) return '';
    List<dynamic> candidates = [];
    if (c is Map) {
      candidates = [
        c['logo_url'], c['logoUrl'], c['logo'], c['court_logo'], c['icon'], c['image'], c['photo'], c['photo_url'],
        c['owner_payment']?['logo_url'], c['owner_payment']?['logoUrl'], c['owner_payment']?['logo'],
        c['ownerPayment']?['logo_url'], c['ownerPayment']?['logoUrl'], c['ownerPayment']?['logo'],
      ];
      if (c['images'] != null && c['images'] is List && (c['images'] as List).isNotEmpty) {
        candidates.add(c['images'][0]);
      }
      if (c['photos'] != null && c['photos'] is List && (c['photos'] as List).isNotEmpty) {
        candidates.add(c['photos'][0]);
      }
      if (c['serviceObj'] != null && c['serviceObj'] is ServiceModel) {
        final sObj = c['serviceObj'] as ServiceModel;
        candidates.addAll([
          sObj.icon,
          sObj.ownerPayment?['logo_url'], sObj.ownerPayment?['logoUrl'], sObj.ownerPayment?['logo'],
        ]);
      }
    } else if (c is ServiceModel) {
      candidates = [
        c.icon,
        c.ownerPayment?['logo_url'], c.ownerPayment?['logoUrl'], c.ownerPayment?['logo'],
      ];
    }

    for (var cand in candidates) {
      if (cand != null) {
        String str = cand.toString().trim();
        if (str.startsWith('http') || str.startsWith('/uploads')) {
          return str.startsWith('/uploads') ? 'https://pickle-system.onrender.com$str' : str;
        }
      }
    }
    return '';
  }

  List<Map<String, dynamic>> _getGroupedVenues(List<dynamic> rawCourts) {
    Map<String, List<Map<String, dynamic>>> venueGroups = {};

    for (var rawItem in rawCourts) {
      if (rawItem is! Map) continue;
      Map<String, dynamic> court = Map<String, dynamic>.from(rawItem);
      
      String? explicitVenue = court['venue_name'] ?? court['venueName'] ?? court['venue'] ?? court['court_venue'] ?? court['venue_title'] ?? court['club_name'] ?? court['business_name'];
      String ownerEmail = (court['email'] ?? court['owner_email'] ?? court['ownerEmail'] ?? '').toString().trim();
      
      String cleanVenueName = '';
      if (explicitVenue != null && explicitVenue.toString().trim().isNotEmpty) {
        cleanVenueName = explicitVenue.toString().trim();
      } else {
        String rawName = (court['name'] ?? '').toString().trim();
        String stripped = rawName
            .replaceAll(RegExp(r'\s*\([^)]*\)', caseSensitive: false), '')
            .replaceAll(RegExp(r'[-\s]*(Court|CT|#)\s*\d+.*$', caseSensitive: false), '')
            .replaceAll(RegExp(r'[-\s]*(Red|Green|Blue|Indoor|Outdoor|Covered)\s*(Court)?.*$', caseSensitive: false), '')
            .trim();
        if (stripped.isNotEmpty && stripped.toLowerCase() != 'court') {
          cleanVenueName = stripped;
        } else if (rawName.isNotEmpty) {
          cleanVenueName = rawName;
        } else {
          cleanVenueName = (court['address'] ?? 'Pickleball & Tennis Venue').toString();
        }
      }

      String venueKey = '';
      if (ownerEmail.isNotEmpty) {
        venueKey = 'owner_${ownerEmail.toLowerCase()}';
      } else if (explicitVenue != null && explicitVenue.toString().trim().isNotEmpty) {
        venueKey = 'venue_${explicitVenue.toString().trim().toLowerCase()}';
      } else {
        venueKey = 'name_${cleanVenueName.toLowerCase()}';
      }

      if (!venueGroups.containsKey(venueKey)) {
        venueGroups[venueKey] = [];
      }
      venueGroups[venueKey]!.add(court);
    }

    List<Map<String, dynamic>> venueList = [];

    venueGroups.forEach((key, courtList) {
      final first = courtList.first;
      
      Set<String> sportsSet = {};
      for (var c in courtList) {
        String desc = (c['description'] ?? '').toString().toLowerCase();
        String name = (c['name'] ?? '').toString().toLowerCase();
        if (name.contains('tennis') || desc.contains('tennis')) {
          sportsSet.add('Tennis');
        }
        if (name.contains('pickle') || desc.contains('pickle') || !name.contains('tennis')) {
          sportsSet.add('Pickleball');
        }
      }
      if (sportsSet.isEmpty) sportsSet.add('Pickleball');

      double lowestPrice = 9999;
      for (var c in courtList) {
        double p = double.tryParse((c['price'] ?? '300').toString().replaceAll(RegExp(r'[^0-9.]'), '')) ?? 300;
        if (p < lowestPrice) lowestPrice = p;
      }
      if (lowestPrice == 9999) lowestPrice = 300;

      String vTitle = '';
      for (var c in courtList) {
        String cand = (c['venue_name'] ?? c['venueName'] ?? c['venue'] ?? c['court_venue'] ?? c['venue_title'] ?? c['club_name'] ?? c['business_name'] ?? '').toString().trim();
        if (cand.isNotEmpty) {
          vTitle = cand;
          break;
        }
      }
      if (vTitle.isEmpty) {
        String rawFirst = (first['name'] ?? '').toString().trim();
        String stripped = rawFirst
            .replaceAll(RegExp(r'\s*\([^)]*\)', caseSensitive: false), '')
            .replaceAll(RegExp(r'[-\s]*(Court|CT|#)\s*\d+.*$', caseSensitive: false), '')
            .replaceAll(RegExp(r'[-\s]*(Red|Green|Blue|Indoor|Outdoor|Covered)\s*(Court)?.*$', caseSensitive: false), '')
            .trim();
        if (stripped.isNotEmpty && stripped.toLowerCase() != 'court') {
          vTitle = stripped;
        } else if (rawFirst.isNotEmpty) {
          vTitle = rawFirst;
        } else {
          vTitle = (first['address'] ?? 'Sports Venue').toString();
        }
      }

      String venueUploadedLogo = '';
      for (var c in courtList) {
        String found = _extractCourtLogo(c);
        if (found.isNotEmpty) {
          venueUploadedLogo = found;
          break;
        }
      }

      String displayImage = venueUploadedLogo.isNotEmpty 
          ? venueUploadedLogo 
          : ((first['image'] != null && first['image'].toString().isNotEmpty) ? first['image'].toString() : '');

      Map<String, dynamic> mergedPayment = {};
      for (var c in courtList) {
        if (c['owner_payment'] is Map) {
          mergedPayment.addAll(Map<String, dynamic>.from(c['owner_payment']));
        } else if (c['ownerPayment'] is Map) {
          mergedPayment.addAll(Map<String, dynamic>.from(c['ownerPayment']));
        }
        for (var k in ['gcash_number', 'gcash', 'paymaya_number', 'maya_number', 'paymaya', 'maya', 'bank_account', 'bank_account_name', 'bank_name', 'payment_instructions', 'instructions', 'qr_code_url', 'payment_qr_url', 'qr_code']) {
          if (c[k] != null && c[k].toString().trim().isNotEmpty && c[k].toString().trim() != 'null') {
            mergedPayment[k] = c[k];
          }
        }
      }

      bool isVerifiedVenue = false;
      for (var c in courtList) {
        if (c['is_verified'] == true || c['is_verified'] == 1 || c['is_verified'] == 'true' ||
            c['isVerified'] == true || c['isVerified'] == 1 || c['isVerified'] == 'true') {
          isVerifiedVenue = true;
          break;
        }
      }
      if (!isVerifiedVenue && _verifiedVenuesCache.isNotEmpty) {
        String cleanV = vTitle.trim().toLowerCase();
        String oEmail = (first['owner_email'] ?? first['ownerEmail'] ?? first['email'] ?? '').toString().trim().toLowerCase();
        if (_verifiedVenuesCache.contains(cleanV) || (oEmail.isNotEmpty && _verifiedOwnersCache.contains(oEmail))) {
          isVerifiedVenue = true;
        }
      }

      List<String> venuePhotos = [];
      for (var c in courtList) {
        if (c['photos'] is List) {
          for (var p in c['photos']) {
            if (p != null && p.toString().trim().startsWith('http') && !venuePhotos.contains(p.toString().trim())) {
              venuePhotos.add(p.toString().trim());
            }
          }
        }
        if (c['images'] is List) {
          for (var p in c['images']) {
            if (p != null && p.toString().trim().startsWith('http') && !venuePhotos.contains(p.toString().trim())) {
              venuePhotos.add(p.toString().trim());
            }
          }
        }
        if (c['serviceObj'] != null && c['serviceObj'] is ServiceModel) {
          final sObj = c['serviceObj'] as ServiceModel;
          for (var p in sObj.photos) {
            if (p.startsWith('http') && !venuePhotos.contains(p)) {
              venuePhotos.add(p);
            }
          }
        }
      }

      venueList.add({
        'venueKey': key,
        'venueName': vTitle,
        'address': first['address'] ?? 'Cayang, Bogo',
        'image': displayImage,
        'logo_url': venueUploadedLogo.isNotEmpty ? venueUploadedLogo : displayImage,
        'rating': first['rating'] ?? '4.8',
        'distance': first['distance'] ?? '2.0 km away',
        'basePrice': lowestPrice.toInt().toString(),
        'sports': sportsSet.toList(),
        'courts': courtList,
        'is_verified': isVerifiedVenue,
        'isVerified': isVerifiedVenue,
        'latitude': first['latitude'],
        'longitude': first['longitude'],
        'aboutVenue': first['aboutVenue'] ?? first['about_venue'],
        'bookingPolicy': first['bookingPolicy'] ?? first['booking_policy'],
        'faq': first['faq'],
        'owner_payment': mergedPayment,
        'ownerPayment': mergedPayment,
        'owner_email': first['owner_email'] ?? first['ownerEmail'] ?? first['email'],
        'ownerEmail': first['owner_email'] ?? first['ownerEmail'] ?? first['email'],
        'open_time': first['open_time'] ?? first['openTime'],
        'openTime': first['open_time'] ?? first['openTime'],
        'close_time': first['close_time'] ?? first['closeTime'],
        'closeTime': first['close_time'] ?? first['closeTime'],
        'gcash_number': mergedPayment['gcash_number'] ?? mergedPayment['gcash'] ?? first['gcash_number'] ?? first['gcash'],
        'paymaya_number': mergedPayment['paymaya_number'] ?? mergedPayment['paymaya'] ?? first['paymaya_number'] ?? first['paymaya'],
        'bank_account': mergedPayment['bank_account'] ?? first['bank_account'],
        'bank_account_name': mergedPayment['bank_account_name'] ?? first['bank_account_name'],
        'qr_code_url': mergedPayment['qr_code_url'] ?? mergedPayment['payment_qr_url'] ?? mergedPayment['qr_code'] ?? first['qr_code_url'] ?? first['payment_qr_url'] ?? first['qr_code'],
        'payment_qr_url': mergedPayment['payment_qr_url'] ?? mergedPayment['qr_code_url'] ?? mergedPayment['qr_code'] ?? first['payment_qr_url'] ?? first['qr_code_url'] ?? first['qr_code'],
        'photos': venuePhotos,
        'images': venuePhotos,
      });
    });

    return venueList;
  }

  Map<String, dynamic>? _findVenueForCourt(Map<String, dynamic> court) {
    final allCourts = _courtsList.isNotEmpty ? _courtsList : _sampleCourts;
    final groupedVenues = _getGroupedVenues(allCourts);
    
    final courtName = (court['name'] ?? '').toString().toLowerCase().trim();
    final courtOwner = (court['owner_email'] ?? court['ownerEmail'] ?? court['email'] ?? '').toString().toLowerCase().trim();
    final courtVenue = (court['venue_name'] ?? court['venueName'] ?? court['venue'] ?? '').toString().toLowerCase().trim();

    for (var venue in groupedVenues) {
      final vName = (venue['venueName'] ?? '').toString().toLowerCase().trim();
      final vOwner = (venue['owner_email'] ?? venue['ownerEmail'] ?? '').toString().toLowerCase().trim();
      
      if (courtVenue.isNotEmpty && (vName == courtVenue || vName.contains(courtVenue) || courtVenue.contains(vName))) {
        return venue;
      }

      final List<dynamic> venueCourts = venue['courts'] ?? [];
      for (var c in venueCourts) {
        if (c is Map) {
          final cName = (c['name'] ?? '').toString().toLowerCase().trim();
          final cOwner = (c['owner_email'] ?? c['ownerEmail'] ?? c['email'] ?? '').toString().toLowerCase().trim();
          if (cName == courtName || (courtOwner.isNotEmpty && cOwner.isNotEmpty && cOwner == courtOwner)) {
            return venue;
          }
        }
      }

      if (courtOwner.isNotEmpty && vOwner.isNotEmpty && vOwner == courtOwner) {
        return venue;
      }
    }
    return null;
  }

  // Initial fallback nearby courts matching actual database records
  final List<Map<String, dynamic>> _sampleCourts = [
    {
      'id': '17',
      'name': 'Court 1',
      'address': 'Silica Sand Surface',
      'distance': '1.8 km away',
      'rating': '4.8',
      'price': '250',
      'image': 'https://res.cloudinary.com/doxih7ab3/image/upload/v1784821555/queuing-system-uploads/1784821552618-505155.jpg',
      'slots': ['8:00 AM', '10:00 AM', '1:00 PM', '4:00 PM'],
      'selectedSlot': '8:00 AM',
      'open_time': '08:00',
      'openTime': '08:00',
      'close_time': '23:59',
      'closeTime': '23:59',
    },
    {
      'id': '15',
      'name': 'Court 2',
      'address': 'Cayang, Bogo',
      'distance': '2.5 km away',
      'rating': '4.9',
      'price': '300',
      'image': 'https://res.cloudinary.com/doxih7ab3/image/upload/v1784821986/queuing-system-uploads/1784821985216-132187.jpg',
      'slots': ['9:00 AM', '11:00 AM', '2:00 PM', '5:00 PM'],
      'selectedSlot': '9:00 AM',
      'open_time': '08:00',
      'openTime': '08:00',
      'close_time': '23:59',
      'closeTime': '23:59',
    },
    {
      'id': '13',
      'name': 'Court 3 (Bamboo Groove)',
      'address': 'Cayang, Bogo',
      'distance': '3.2 km away',
      'rating': '4.7',
      'price': '300',
      'image': 'https://res.cloudinary.com/doxih7ab3/image/upload/v1784904651/queuing-system-uploads/1784904649498-925226.jpg',
      'slots': ['7:00 AM', '10:00 AM', '1:00 PM', '3:00 PM'],
      'selectedSlot': '7:00 AM',
      'open_time': '08:00',
      'openTime': '08:00',
      'close_time': '23:59',
      'closeTime': '23:59',
    },
  ];

  @override
  void initState() {
    super.initState();
    _selectedNavIndex = widget.initialNavIndex;
    _determinePosition();
    _loadUserData();
    _searchCtrl.addListener(() {
      setState(() => _searchQuery = _searchCtrl.text.toLowerCase().trim());
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _determinePosition() async {
    bool serviceEnabled;
    LocationPermission permission;

    try {
      serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;

      permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) return;
      }
      
      if (permission == LocationPermission.deniedForever) return;

      final position = await Geolocator.getCurrentPosition();
      if (mounted) {
        setState(() {
          _currentPosition = position;
        });
      }
    } catch (e) {
      print('Error getting location: $e');
    }
  }

  Future<void> _navigateToBookingScreen({String? initialServiceName, bool skipServiceSelection = false, String? initialTime, Map<String, dynamic>? venue}) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BookingScreen(
          initialServiceName: initialServiceName,
          skipServiceSelection: skipServiceSelection,
          initialTime: initialTime,
          venue: venue,
        ),
      ),
    );
    // Small delay to allow DB write to propagate before fetching
    await Future.delayed(const Duration(milliseconds: 800));
    if (mounted) {
      _fetchBookings(_userEmail);
      _fetchOpenPlays();
    }
    if (result == 'view_bookings') {
      setState(() {
        _selectedNavIndex = 2;
      });
    }
  }

  Future<void> _loadUserData() async {
    final prefs = await SharedPreferences.getInstance();
    final vVenues = (prefs.getStringList('verified_venues') ?? []).map((e) => e.toLowerCase()).toSet();
    final vOwners = (prefs.getStringList('verified_owners') ?? []).map((e) => e.toLowerCase()).toSet();
    final vIds = (prefs.getStringList('verified_court_ids') ?? []).toSet();
    if (mounted) {
      setState(() {
        _verifiedVenuesCache = vVenues;
        _verifiedOwnersCache = vOwners;
        _verifiedCourtIdsCache = vIds;
      });
    }

    final userStr = prefs.getString('user');
    if (userStr != null) {
      final userObj = json.decode(userStr);
      final email = userObj['email'] ?? '';
      final role = (userObj['role'] ?? 'user').toString();
      final isOwner = role == 'court_owner' || role == 'owner' || role == 'super_admin';
      setState(() {
        _userName = userObj['full_name'] ?? 'Roger';
        _userEmail = email;
        _userRole = role;
        _isCourtOwner = isOwner;
        _isLoading = false; // Add this so the UI renders instantly
      });

      // ── Load cached bookings instantly so UI shows immediately ──
      final cachedBookingsStr = prefs.getString('cached_bookings_$email');
      if (cachedBookingsStr != null) {
        try {
          final cachedList = json.decode(cachedBookingsStr) as List<dynamic>;
          _applyBookings(cachedList);
        } catch (_) {}
      }

      // ── Then fetch fresh data from server in background ──
      _fetchBookings(email);
      _fetchUnreadNotifications(email);
      _fetchUnreadMessages(email);
      _fetchCourts();
      _fetchCoaches();
      _fetchOpenPlays();
      _fetchOpenChallenges();
      _fetchPasaloCourts();
      _fetchOutgoingPasaloRequests();
    } else {
      if (mounted) {
        setState(() {
          _userName = 'Guest';
          _userEmail = '';
          _userRole = 'guest';
          _isCourtOwner = false;
          _isLoading = false;
        });
      }
      _fetchCourts();
      _fetchCoaches();
      _fetchOpenPlays();
      _fetchOpenChallenges();
      _fetchPasaloCourts();
    }
  }

  Future<void> _fetchCoaches() async {
    try {
      final coaches = await _apiService.fetchCoaches();
      if (mounted) {
        setState(() {
          _coachesList = coaches;
          _isLoadingCoaches = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingCoaches = false);
      }
    }
  }

  Future<void> _openCoachPortal() async {
    if (_userEmail.trim().isEmpty) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const CoachesDirectoryScreen()),
      );
      return;
    }
    final existingCoach = await _apiService.fetchCoachByEmail(_userEmail);
    if (!mounted) return;
    if (existingCoach != null) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => CoachDashboardScreen(initialCoach: existingCoach)),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => CoachApplicationScreen(userEmail: _userEmail)),
      );
    }
  }

  Future<void> _handleRoleSwitch(String selectedRole) async {
    if (selectedRole == 'coach') {
      Navigator.pop(context); // Close drawer
      await _openCoachPortal();
      return;
    }
    if (selectedRole == 'admin') {
      Navigator.pop(context); // Close drawer
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => SuperDashboardScreen()),
      );
      await _loadUserData();
      _fetchCourts();
      return;
    }
    if (selectedRole == 'court_owner') {
      Navigator.pop(context); // Close drawer
      
      bool isVerifiedOwner = _isCourtOwner;
      if (!isVerifiedOwner && _userEmail.isNotEmpty) {
        // Double check against courts list
        isVerifiedOwner = _courtsList.any((c) {
          final ownerMail = (c['owner_email'] ?? c['email'] ?? '').toString().trim().toLowerCase();
          return ownerMail.isNotEmpty && ownerMail == _userEmail.trim().toLowerCase();
        });
      }

      if (!isVerifiedOwner && _userEmail.isNotEmpty) {
        try {
          final courts = await _apiService.fetchRawServices();
          isVerifiedOwner = courts.any((c) {
            final ownerMail = (c['owner_email'] ?? c['email'] ?? '').toString().trim().toLowerCase();
            return ownerMail.isNotEmpty && ownerMail == _userEmail.trim().toLowerCase();
          });
        } catch (_) {}
      }

      if (isVerifiedOwner) {
        // Verified owner: Route to Court Owner Portal
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => OwnerDashboardScreen()),
        );
      } else {
        // Not a court owner: Show restriction dialog
        _showNotCourtOwnerDialog();
      }
    }
  }

  Future<void> _handleSignOut() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('user');
    if (mounted) {
      setState(() {
        _userEmail = '';
        _userName = 'Guest';
        _userRole = 'guest';
        _isCourtOwner = false;
        _upcomingBookings.clear();
        _pastBookings.clear();
        _selectedNavIndex = 0;
      });
    }
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => LoginScreen()),
      (Route<dynamic> route) => false,
    );
  }

  void _showNotCourtOwnerDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.amber.shade100,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.shield_outlined, color: Colors.amber.shade900, size: 22),
            ),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Access Restricted',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Account $_userEmail is currently logged in as a Player and does not have Court Owner permissions.',
              style: TextStyle(fontSize: 13, color: Colors.grey.shade800, height: 1.4),
            ),
            SizedBox(height: 12),
            Text(
              'Would you like to register as a Court Owner to manage venue courts?',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.richBlack, height: 1.4),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Cancel', style: TextStyle(color: Colors.grey.shade600, fontWeight: FontWeight.bold)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryGreen,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
            onPressed: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => RegistrationScreen()),
              );
            },
            child: Text('Register as Owner', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<void> _fetchPasaloCourts() async {
    try {
      final pasalo = await _apiService.fetchPasaloCourts();
      if (mounted) {
        setState(() {
          _pasaloCourts = pasalo;
        });
      }
    } catch (e) {
      print('Error fetching pasalo courts: $e');
    }
  }

  Future<void> _fetchOutgoingPasaloRequests() async {
    try {
      final requests = await _apiService.fetchOutgoingPasaloRequests(_userEmail);
      if (mounted) {
        setState(() {
          _outgoingPasaloRequests = requests;
        });
      }
    } catch (e) {
      print('Error fetching outgoing pasalo requests: $e');
    }
  }

  String _normalizeTime(String t) {
    if (t.toUpperCase().contains('AM') || t.toUpperCase().contains('PM')) {
      if (t.startsWith('0')) return t.substring(1);
      return t;
    }
    if (t.contains(':')) {
      final parts = t.split(':');
      if (parts.length >= 2) {
        int h = int.tryParse(parts[0]) ?? 0;
        String min = parts[1];
        String ampm = h < 12 ? 'AM' : 'PM';
        int displayH = h % 12;
        if (displayH == 0) displayH = 12;
        return '$displayH:$min $ampm';
      }
    }
    return t;
  }

  String _getEndTime(String t) {
    if (t.contains(':')) {
      final parts = t.split(':');
      if (parts.length >= 2) {
        int h = int.tryParse(parts[0]) ?? 0;
        final subParts = parts[1].split(' ');
        String min = subParts[0];
        String ampm = subParts.length > 1 ? subParts[1].toUpperCase() : '';
        
        h += 1;
        if (h == 12 && ampm == 'AM') {
          ampm = 'PM';
        } else if (h == 12 && ampm == 'PM') {
          ampm = 'AM';
        } else if (h > 12) {
          h = 1;
        }
        
        return '${h.toString().padLeft(2, '0')}:$min $ampm';
      }
    }
    return t;
  }

  Future<void> _fetchOpenPlays() async {
    try {
      final rawOpenPlays = await _apiService.fetchOpenPlays(_userEmail);
      
      Map<String, Map<String, dynamic>> grouped = {};
      for (var play in rawOpenPlays) {
        String key = '${play['host_name']}_${play['preferred_date']}_${play['service_type']}';
        if (!grouped.containsKey(key)) {
          grouped[key] = Map<String, dynamic>.from(play);
          grouped[key]!['appointment_ids'] = [play['id'].toString()];
          grouped[key]!['times'] = [play['preferred_time']];
        } else {
          grouped[key]!['appointment_ids'].add(play['id'].toString());
          grouped[key]!['times'].add(play['preferred_time']);
          
          int currentSpots = grouped[key]!['spots_left'] ?? 0;
          int playSpots = play['spots_left'] ?? 0;
          if (playSpots < currentSpots) {
             grouped[key]!['spots_left'] = playSpots;
          }
          
          // Do not sum up open_play_price; it should remain the inputted flat rate.
          if (play['has_joined'] == true) {
            grouped[key]!['has_joined'] = true;
          }
        }
      }

      List<Map<String, dynamic>> finalOpenPlays = grouped.values.map((g) {
        List<String> times = List<String>.from(g['times']);
        times.sort();
        if (times.length > 1) {
          g['preferred_time'] = '${_normalizeTime(times.first)} - ${_normalizeTime(_getEndTime(times.last))}';
        } else {
          g['preferred_time'] = '${_normalizeTime(times.first)} - ${_normalizeTime(_getEndTime(times.first))}';
        }
        g['id'] = g['appointment_ids'].join(',');
        return g;
      }).toList();

      if (mounted) {
        setState(() {
          _openPlays = finalOpenPlays;
        });
        
        // Handle pending deep link for open play
        final prefs = await SharedPreferences.getInstance();
        final pendingOpenPlay = prefs.getString('pending_openplay');
        if (pendingOpenPlay != null && pendingOpenPlay.isNotEmpty) {
          final targetPlay = finalOpenPlays.where((p) => p['id'].toString().contains(pendingOpenPlay)).toList();
          if (targetPlay.isNotEmpty) {
            await prefs.remove('pending_openplay');
            Future.delayed(Duration(milliseconds: 300), () {
              if (mounted) _showJoinOpenPlayDialog(targetPlay.first);
            });
          }
        }
      }
    } catch (e) {
      print('Error fetching open plays: $e');
    }
  }

  Future<void> _fetchOpenChallenges() async {
    try {
      final challenges = await _apiService.fetchOpenChallenges(_userEmail);
      if (mounted) {
        setState(() {
          _openChallenges = challenges;
        });
      }
    } catch (e) {
      print('Error fetching open challenges: $e');
    }
  }

  Future<void> _fetchCourts() async {
    try {
      final services = await _apiService.fetchServices();
      if (services.isNotEmpty) {
        final List<String> fallbackImages = [
          'https://res.cloudinary.com/doxih7ab3/image/upload/v1784821555/queuing-system-uploads/1784821552618-505155.jpg',
          'https://res.cloudinary.com/doxih7ab3/image/upload/v1784821986/queuing-system-uploads/1784821985216-132187.jpg',
          'https://res.cloudinary.com/doxih7ab3/image/upload/v1784904651/queuing-system-uploads/1784904649498-925226.jpg',
        ];

        final now = DateTime.now();
        final todayStr = "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";
        
        final slotResults = await Future.wait(
          services.map((s) => _apiService.fetchAvailableSlots(todayStr, s.name))
        );

        setState(() {
          _courtsList = services.asMap().entries.map((entry) {
            int idx = entry.key;
            var s = entry.value;
            var slotsMap = slotResults[idx];
            
            // Clean numerical base price (allow 0 for free slots!)
            String rawPrice = s.price.replaceAll(RegExp(r'[^0-9.]'), '');
            if (rawPrice.isEmpty) {
              rawPrice = '300';
            } else {
              rawPrice = (double.tryParse(rawPrice) ?? 300).toStringAsFixed(0);
            }

            // Use address if provided, otherwise description or default location
            String addr = s.address.isNotEmpty 
                ? s.address 
                : (s.description.isNotEmpty ? s.description : 'Cayang, Bogo');

            // Extract owner uploaded photo/logo URL if present (from Cloudinary icon, logo_url, ownerPayment)
            String ownerLogo = _extractCourtLogo(s);
            String imageUrl = ownerLogo.isNotEmpty ? ownerLogo : fallbackImages[idx % fallbackImages.length];

            // Extract real available slot times
            List<String> backendAvailable = [];
            if (slotsMap['availableSlots'] != null) {
              backendAvailable = List<String>.from(slotsMap['availableSlots']!);
              // Filter out past times for today
              final now = DateTime.now();
              backendAvailable.removeWhere((timeStr) {
                // Parse "8:00 AM" to hour
                int hour = 0;
                if (timeStr.contains(':')) {
                  final parts = timeStr.split(RegExp(r'[:\s]'));
                  if (parts.length >= 3) {
                    hour = int.tryParse(parts[0]) ?? 0;
                    if (parts[2].toUpperCase() == 'PM' && hour < 12) hour += 12;
                    if (parts[2].toUpperCase() == 'AM' && hour == 12) hour = 0;
                  }
                }
                if (hour < now.hour) return true;
                if (hour == now.hour && now.minute > 0) return true;
                return false;
              });
            }

            // Filter backendAvailable by court operating hours
            if (s.openTime != null || s.closeTime != null) {
              int openH = parseHourValue(s.openTime, 0);
              int closeH = parseHourValue(s.closeTime, 24);
              if (s.closeTime != null && s.closeTime.toString().contains(':')) {
                final parts = s.closeTime.toString().split(':');
                if (parts.length >= 2) {
                  int min = int.tryParse(parts[1].replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
                  if (min > 0 && closeH < 24) closeH += 1;
                }
              }
              if (closeH == 0) closeH = 24;

              if (openH > 0 || closeH < 24) {
                backendAvailable.removeWhere((timeStr) {
                  int h = parseHourValue(timeStr, -1);
                  if (h == -1) return false;
                  if (closeH > openH) {
                    return h < openH || h >= closeH;
                  } else if (closeH < openH) {
                    return h < openH && h >= closeH;
                  }
                  return false;
                });
              }
            }

            // Extract defined slot times for the court
            List<String> definedSlots = [];
            if (s.variablePrices != null && s.variablePrices!.isNotEmpty) {
              for (var vp in s.variablePrices!) {
                if (vp is Map && vp['time'] != null && vp['time'].toString().isNotEmpty) {
                  definedSlots.add(_normalizeTime(vp['time'].toString()));
                } else if (vp is Map && vp['hour'] != null && vp['hour'].toString().isNotEmpty) {
                  definedSlots.add(_normalizeTime(vp['hour'].toString()));
                }
              }
            }
            
            // Intersect backend available slots with defined slots
            List<String> actualSlots = [];
            if (definedSlots.isNotEmpty) {
              actualSlots = definedSlots.where((slot) => backendAvailable.contains(slot)).toList();
            } else {
              // If no defined slots, use typical daytime slots that are available
              final typicalSlots = ['8:00 AM', '10:00 AM', '1:00 PM', '4:00 PM'];
              actualSlots = typicalSlots.where((slot) => backendAvailable.contains(slot)).toList();
            }

            final bool isCourtVerified = s.isVerified ||
                _verifiedCourtIdsCache.contains(s.id.toString()) ||
                _verifiedVenuesCache.contains((s.venueName ?? s.name).trim().toLowerCase()) ||
                (s.ownerEmail.isNotEmpty && _verifiedOwnersCache.contains(s.ownerEmail.trim().toLowerCase()));

            return {
              'id': s.id.toString(),
              'name': s.name,
              'address': addr,
              'distance': '${(1.8 + (idx * 0.7)).toStringAsFixed(1)} km away',
              'rating': (4.8 + (idx % 2) * 0.1).toStringAsFixed(1),
              'price': rawPrice,
              'image': imageUrl,
              'is_verified': isCourtVerified,
              'isVerified': isCourtVerified,
              'slots': actualSlots.take(4).toList(),
              'latitude': s.latitude,
              'longitude': s.longitude,
              'selectedSlot': actualSlots.isNotEmpty ? actualSlots.first : '',
              'facilities': s.facilities,
              'base_price': s.basePrice,
              'max_free_hours': s.maxFreeHours,
              'maxFreeHours': s.maxFreeHours,
              'free_excess_rate': s.freeExcessRate,
              'freeExcessRate': s.freeExcessRate,
              'serviceObj': s,
              'hourly_prices': s.hourlyPrices,
              'variable_prices': s.variablePrices,
              'variablePrices': s.variablePrices,
              'day_start_hour': s.dayStartHour,
              'dayStartHour': s.dayStartHour,
              'night_start_hour': s.nightStartHour,
              'nightStartHour': s.nightStartHour,
              'open_time': s.openTime,
              'openTime': s.openTime,
              'close_time': s.closeTime,
              'closeTime': s.closeTime,
              'aboutVenue': s.aboutVenue,
              'bookingPolicy': s.bookingPolicy,
              'faq': s.faq,
              'owner_payment': s.ownerPayment,
              'ownerPayment': s.ownerPayment,
              'owner_email': s.ownerEmail,
              'ownerEmail': s.ownerEmail,
              'email': s.ownerEmail,
              'venue_name': s.venueName,
              'venueName': s.venueName,
              'venue': s.venueName,
              'gcash_number': s.ownerPayment?['gcash_number'] ?? s.ownerPayment?['gcash'],
              'paymaya_number': s.ownerPayment?['paymaya_number'] ?? s.ownerPayment?['paymaya'],
              'bank_account': s.ownerPayment?['bank_account'],
              'bank_account_name': s.ownerPayment?['bank_account_name'],
              'qr_code_url': s.ownerPayment?['qr_code_url'] ?? s.ownerPayment?['payment_qr_url'] ?? s.ownerPayment?['qr_code'],
              'payment_qr_url': s.ownerPayment?['payment_qr_url'] ?? s.ownerPayment?['qr_code_url'] ?? s.ownerPayment?['qr_code'],
              'photos': s.photos,
              'images': s.images,
              'serviceObj': s,
            };
          }).toList();
        });
      }
    } catch (e) {
      print('Error fetching courts: $e');
    }
  }

  Future<void> _fetchUnreadNotifications(String email) async {
    final notifications = await _apiService.fetchNotifications(email);
    int unread = notifications.where((n) => n['is_read'] != true).length;
    setState(() {
      _unreadCount = unread;
    });
  }

  Future<void> _fetchUnreadMessages(String email) async {
    final count = await _apiService.fetchUnreadMessagesCount(email);
    setState(() {
      _unreadMessageCount = count;
    });
  }

  // Applies a raw bookings list to state (used for both cache and live data)
  void _applyBookings(List<dynamic> bookings) {
    final now = DateTime.now();
    final upcoming = [];
    final past = [];

    for (var b in bookings) {
      if (b['status'] == 'cancelled') continue;
      try {
        String dateString = b['appointment_date'].toString().substring(0, 10);
        final timeStr = b['appointment_time'];
        String timeString = timeStr.toString().trim();
        int hour = int.parse(timeString.split(':')[0]);
        int minute = int.parse(timeString.split(':')[1].substring(0, 2));
        bool isPM = timeString.toUpperCase().contains('PM');
        if (isPM && hour < 12) hour += 12;
        if (!isPM && hour == 12) hour = 0;
        final dt = DateTime.parse('${dateString} ${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}:00');
        if (dt.isAfter(now)) {
          upcoming.add(b);
        } else {
          past.add(b);
        }
      } catch (e) {
        upcoming.add(b);
      }
    }

    if (mounted) {
      setState(() {
        _upcomingBookings = upcoming.reversed.toList();
        _pastBookings = past;
        _isLoading = false;
      });
    }
  }

  Future<void> _fetchBookings(String email) async {
    print('Fetching bookings for email: $email');
    final bookings = await _apiService.fetchUserBookings(email);

    // If null, it means a network/server error — keep existing (cached) data
    if (bookings == null) {
      print('fetchUserBookings returned null (server error), keeping existing data');
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    print('Fetched ${bookings.length} raw bookings');

    // ── Save to local cache so next refresh is instant ──
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('cached_bookings_$email', json.encode(bookings));
    } catch (_) {}

    _applyBookings(bookings);
  }

  String _getMonthAbbr(int month) {
    const months = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
    return months[(month - 1) % 12];
  }

  String _getWeekdayAbbr(int weekday) {
    const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    return days[(weekday - 1) % 7];
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFDCE9D5),
            Color(0xFFF7F9F1),
            Color(0xFFECF3E9),
          ],
        ),
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBodyBehindAppBar: true,
        appBar: _buildAppBar(),
      drawer: Drawer(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            UserAccountsDrawerHeader(
              accountName: Row(
                children: [
                  Expanded(
                    child: Text(
                      _userName, 
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.white),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Container(
                    margin: EdgeInsets.only(right: 4),
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 0),
                    decoration: BoxDecoration(
                      color: AppColors.accentLime.withOpacity(0.18),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.accentLime, width: 1),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _activePortal,
                        dropdownColor: AppColors.richBlack,
                        icon: Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.accentLime, size: 18),
                        isDense: true,
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.accentLime, fontFamily: 'Poppins'),
                        onChanged: (val) {
                          if (val == 'signout') {
                            _handleSignOut();
                          } else if (val != null && val != _activePortal) {
                            _handleRoleSwitch(val);
                          }
                        },
                        items: [
                          DropdownMenuItem(
                            value: 'player',
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.person, size: 13, color: AppColors.accentLime),
                                SizedBox(width: 4),
                                Text('Player', style: TextStyle(color: Colors.white, fontSize: 11)),
                              ],
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'coach',
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.school_rounded, size: 13, color: AppColors.accentLime),
                                SizedBox(width: 4),
                                Text('Coach', style: TextStyle(color: Colors.white, fontSize: 11)),
                              ],
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'court_owner',
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.storefront_rounded, size: 13, color: AppColors.accentLime),
                                SizedBox(width: 4),
                                Text('Court Owner', style: TextStyle(color: Colors.white, fontSize: 11)),
                              ],
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'admin',
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.admin_panel_settings_rounded, size: 13, color: AppColors.accentLime),
                                SizedBox(width: 4),
                                Text('Admin', style: TextStyle(color: Colors.white, fontSize: 11)),
                              ],
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'signout',
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.logout_rounded, size: 13, color: Colors.redAccent),
                                SizedBox(width: 4),
                                Text('Sign Out', style: TextStyle(color: Colors.redAccent, fontSize: 11, fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              accountEmail: Text(_userEmail, style: TextStyle(fontSize: 12, color: Colors.grey.shade400)),
              currentAccountPicture: CircleAvatar(
                backgroundColor: AppColors.accentLime,
                child: Text(_userName.isNotEmpty ? _userName[0].toUpperCase() : 'U', style: TextStyle(color: AppColors.softWhite, fontSize: 24, fontWeight: FontWeight.bold)),
              ),
              decoration: BoxDecoration(color: AppColors.richBlack),
            ),
            ListTile(
              leading: Icon(Icons.home),
              title: Text('Home'),
              onTap: () {
                Navigator.pop(context);
                setState(() => _selectedNavIndex = 0);
              },
            ),
            ListTile(
              leading: CustomPaddleIcon(),
              title: Text('Book a Court'),
              onTap: () {
                Navigator.pop(context);
                _navigateToBookingScreen();
              },
            ),
            ListTile(
              leading: Icon(Icons.school_rounded, color: AppColors.primaryGreen),
              title: Text('Find Coaches', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('Book 1-on-1 & group coaching', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context, MaterialPageRoute(builder: (_) => const CoachesDirectoryScreen()));
              },
            ),
            ListTile(
              leading: Icon(Icons.workspace_premium_rounded, color: AppColors.deepTeal),
              title: Text('Coach Portal'),
              subtitle: Text('Apply as coach or manage schedule', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
              onTap: () {
                Navigator.pop(context);
                _openCoachPortal();
              },
            ),
            ListTile(
              leading: Icon(Icons.bolt, color: AppColors.primaryGreen),
              title: Text('Booking Assistant', style: TextStyle(fontWeight: FontWeight.bold)),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context, MaterialPageRoute(builder: (_) => BookingAssistantScreen(userEmail: _userEmail)));
              },
            ),
            ListTile(
              leading: Icon(Icons.stars_rounded, color: Colors.amber),
              title: Text('My Rewards & Loyalty', style: TextStyle(fontWeight: FontWeight.bold)),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context, MaterialPageRoute(builder: (_) => const LoyaltyRewardsScreen())).then((_) => _loadUserData());
              },
            ),

            ListTile(
              leading: Icon(Icons.person),
              title: Text('Profile'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen())).then((_) => _loadUserData());
              },
            ),
            ListTile(
              leading: Icon(Icons.group),
              title: Text('Manage Open Plays'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context, MaterialPageRoute(
                  builder: (_) => ManageOpenPlaysScreen(userEmail: _userEmail),
                ));
              },
            ),
            ListTile(
              leading: Icon(Icons.sports_tennis),
              title: Text('Open Challenges'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context, MaterialPageRoute(
                  builder: (_) => OpenChallengesScreen(),
                )).then((_) => _loadUserData());
              },
            ),
            ListTile(
              leading: Icon(Icons.settings),
              title: Text('Manage Challenges'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context, MaterialPageRoute(
                  builder: (_) => ManageChallengesScreen(),
                )).then((_) => _loadUserData());
              },
            ),
          ],
        ),
      ),
      body: _isLoading 
          ? Center(child: CircularProgressIndicator(color: AppColors.accentLime)) 
          : _buildBodyContent(),
      bottomNavigationBar: _buildBottomNavigationBar(),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    final bool isMain = _selectedNavIndex == 0;
    final Color iconColor = AppColors.richBlack;

    return AppBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      leading: Builder(
        builder: (context) => IconButton(
          icon: Icon(Icons.menu, color: iconColor, size: 26),
          onPressed: () => Scaffold.of(context).openDrawer(),
        ),
      ),
      title: isMain 
          ? Text('PICKLEBOOK', style: TextStyle(fontFamily: 'Poppins', fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.deepTeal, letterSpacing: -0.5)) 
          : (_selectedNavIndex == 2 
              ? Text('My Bookings', style: TextStyle(color: AppColors.richBlack, fontWeight: FontWeight.bold, fontSize: 20))
              : (_selectedNavIndex == 1 
                  ? Text('Courts', style: TextStyle(color: AppColors.richBlack, fontWeight: FontWeight.bold, fontSize: 20)) 
                  : null)),
      actions: [
        Stack(
          alignment: Alignment.center,
          children: [
            IconButton(
              icon: Icon(Icons.chat_bubble_outline, color: iconColor, size: 24),
              onPressed: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => InboxScreen()));
                _fetchUnreadMessages(_userEmail);
              },
            ),
            if (_unreadMessageCount > 0)
              Positioned(
                top: 10,
                right: 10,
                child: Container(
                  padding: EdgeInsets.all(8),
                  decoration: BoxDecoration(color: Colors.redAccent, shape: BoxShape.circle),
                  child: Text('$_unreadMessageCount', style: TextStyle(color: AppColors.softWhite, fontSize: 10, fontWeight: FontWeight.bold)),
                ),
              ),
          ],
        ),
        Stack(
          alignment: Alignment.center,
          children: [
            IconButton(
              icon: Icon(Icons.notifications_outlined, color: iconColor, size: 26),
              onPressed: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => NotificationsScreen()));
                _fetchUnreadNotifications(_userEmail);
              },
            ),
            if (_unreadCount > 0)
              Positioned(
                top: 10,
                right: 10,
                child: Container(
                  padding: EdgeInsets.all(8),
                  decoration: BoxDecoration(color: AppColors.accentLime, shape: BoxShape.circle),
                  child: Text('$_unreadCount', style: TextStyle(color: AppColors.softWhite, fontSize: 10, fontWeight: FontWeight.bold)),
                ),
              ),
          ],
        ),
        SizedBox(width: 8),
      ],
    );
  }

  Widget _buildBodyContent() {
    if (_selectedNavIndex == 1) {
      // Courts tab
      return _buildCourtsTabView();
    } else if (_selectedNavIndex == 2) {
      // Bookings tab
      return _buildBookingsTabView();
    } else if (_selectedNavIndex == 3) {
      // Profile tab
      return ProfileScreen();
    }

    // Home feed tab (Index 0)
    final firstName = _userName.split(' ').first;
    final allCourts = _courtsList.isNotEmpty ? _courtsList : _sampleCourts;
    
    // Group courts by venue
    final groupedVenues = _getGroupedVenues(allCourts);

    // Filter grouped venues
    final filteredVenues = groupedVenues.where((v) {
      final vName = (v['venueName'] ?? '').toString().toLowerCase();
      final address = (v['address'] ?? '').toString().toLowerCase();
      final price = double.tryParse((v['basePrice'] ?? '9999').toString()) ?? 9999;
      final rating = double.tryParse((v['rating'] ?? '0').toString()) ?? 0;
      final sports = (v['sports'] as List<dynamic>?)?.map((s) => s.toString()).toList() ?? [];

      final matchesSearch = _searchQuery.isEmpty || vName.contains(_searchQuery) || address.contains(_searchQuery);
      final matchesPrice = price <= _filterMaxPrice;
      final matchesRating = rating >= _filterMinRating;
      
      bool matchesCategory = true;
      if (_selectedSportCategory == 'Pickleball') {
        matchesCategory = sports.contains('Pickleball') || vName.contains('pickle') || address.contains('pickle');
      } else if (_selectedSportCategory == 'Tennis') {
        matchesCategory = sports.contains('Tennis') || vName.contains('tennis') || address.contains('tennis');
      }

      return matchesSearch && matchesPrice && matchesRating && matchesCategory;
    }).toList();

    return Column(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(height: MediaQuery.of(context).padding.top + kToolbarHeight + 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Hello, ${_userName.split(' ').first}!',
                    style: TextStyle(fontFamily: 'Poppins', fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: -0.5, color: AppColors.deepTeal),
                  ),
                  Text(
                    "Let's book your court.",
                    style: TextStyle(fontFamily: 'Poppins', fontSize: 14, color: AppColors.stoneGray),
                  ),
                  SizedBox(height: 14),

                  // Search Bar
                  Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: AppColors.softWhite,
                      borderRadius: BorderRadius.circular(30),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.richBlack.withOpacity(0.04),
                          blurRadius: 10,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: TextField(
                      controller: _searchCtrl,
                      decoration: InputDecoration(
                        hintText: 'Search venues, courts or locations',
                        hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 14),
                        prefixIcon: Icon(Icons.search, color: Colors.grey.shade500),
                        suffixIcon: Stack(
                          alignment: Alignment.center,
                          children: [
                            IconButton(
                              icon: Icon(Icons.tune, color: _activeFilterCount > 0 ? Color(0xFF8E24AA) : AppColors.richBlack),
                              onPressed: () => _showFilterSheet(),
                            ),
                            if (_activeFilterCount > 0)
                              Positioned(
                                top: 8, right: 8,
                                child: Container(
                                  width: 16, height: 16,
                                  decoration: const BoxDecoration(color: Color(0xFFD81B60), shape: BoxShape.circle),
                                  child: Center(
                                    child: Text('$_activeFilterCount', style: const TextStyle(color: AppColors.softWhite, fontSize: 9, fontWeight: FontWeight.bold)),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(30),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(30),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(30),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Horizontal Circular Quick Action Buttons (My Bookings, Open Plays, Open Challenges, Pasalo Courts)
            _buildHorizontalCircleActions(),

            const SizedBox(height: 20),

            // Cloudinary Photo Carousel Banner
            _buildCloudinaryBannerCarousel(),

            const SizedBox(height: 20),
          ],
        ),
        Expanded(
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.65),
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(32),
                topRight: Radius.circular(32),
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.richBlack.withOpacity(0.05),
                  blurRadius: 10,
                  offset: Offset(0, -4),
                ),
              ],
            ),
            child: SingleChildScrollView(
              padding: EdgeInsets.only(top: 20, bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                SizedBox(height: 2),
                  // Nearby Venues Header
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Nearby Venues',
                        style: TextStyle(fontFamily: 'Poppins', fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: -0.5, color: AppColors.deepTeal),
                      ),
                      InkWell(
                        onTap: () {
                          setState(() {
                            _selectedNavIndex = 1;
                          });
                        },
                        child: Row(
                          children: [
                            Text(
                              'See All ',
                              style: TextStyle(fontFamily: 'Poppins', fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.richBlack),
                            ),
                            Icon(Icons.arrow_forward_ios, size: 12, color: AppColors.richBlack),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                SizedBox(height: 16),

                // Nearby Venues Horizontal List
                SizedBox(
                  height: 250,
                  child: filteredVenues.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.search_off, size: 48, color: Colors.grey.shade400),
                              SizedBox(height: 8),
                              Text('No venues found for "$_searchQuery"',
                                  style: TextStyle(fontFamily: 'Poppins', color: Colors.grey.shade500, fontSize: 14)),
                            ],
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          scrollDirection: Axis.horizontal,
                          itemCount: filteredVenues.length,
                          separatorBuilder: (context, index) => SizedBox(width: 16),
                          itemBuilder: (context, index) {
                            final venue = filteredVenues[index];
                            final String venueId = venue['venueKey'] ?? index.toString();
                            final bool isFav = _favoriteCourts.contains(venueId);
                            return _buildVenueCard(venue, venueId, isFav);
                          },
                        ),
                ),

                const SizedBox(height: 28),
                _buildFeaturedCoachesSection(),
                
          if (_outgoingPasaloRequests.isNotEmpty) ...[
            SizedBox(height: 24),
            _buildMyPasaloRequestsSection(),
          ],
          
          SizedBox(height: 48),
          Center(
            child: Column(
              children: [
                Text('Developed by: Roger A. Tonacao', style: TextStyle(fontFamily: 'Poppins', color: Colors.grey.shade400, fontSize: 12, fontWeight: FontWeight.w500)),
                SizedBox(height: 4),
                GestureDetector(
                  onTap: () async {
                    final uri = Uri.parse('https://www.rogertonacao.com');
                    if (await canLaunchUrl(uri)) {
                      await launchUrl(uri);
                    }
                  },
                  child: Text('www.rogertonacao.com', style: TextStyle(fontFamily: 'Poppins', color: AppColors.primaryGreen, fontSize: 12, fontWeight: FontWeight.w500, decoration: TextDecoration.underline)),
                ),
                SizedBox(height: 4),
                Text('Picklebook © ${DateTime.now().year}', style: TextStyle(fontFamily: 'Poppins', color: Colors.grey.shade400, fontSize: 10)),
              ],
            ),
          ),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}

  Widget _buildOpenPlaysSection() {
    return ExpansionTile(
      shape: const Border(),
      collapsedShape: const Border(),
      initiallyExpanded: false,
      onExpansionChanged: (expanded) {
        if (expanded && !_openPlaysFetched) {
          _fetchOpenPlays();
          setState(() { _openPlaysFetched = true; });
        }
      },
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(Icons.sports_tennis, size: 22, color: AppColors.primaryGreen),
              SizedBox(width: 8),
              Text(
            'Active Open Plays',
            style: TextStyle(fontFamily: 'Poppins', fontSize:  18 , fontWeight: FontWeight.w600, letterSpacing: -0.5, color: AppColors.deepTeal),
          ),
            ],
          ),
          if (_openPlays.isNotEmpty)
            GestureDetector(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => AllOpenPlaysScreen(
                      openPlays: _openPlays,
                      onJoinPlay: _showJoinOpenPlayDialog,
                      onViewJoiners: _showJoinersListBottomSheet,
                    ),
                  ),
                );
              },
              child: Text('See All', style: TextStyle(color: AppColors.primaryGreen, fontWeight: FontWeight.bold, fontSize: 14)),
            ),
        ],
      ),
      children: [
        if (!_openPlaysFetched)
          Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator(color: AppColors.accentLime))
        else
        if (_openPlays.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Container(
            padding: EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Row(
              children: [
                CustomPaddleIcon(color: Colors.grey.shade400),
                SizedBox(width: 16),
                Expanded(
                  child: Text(
                    'No active open plays right now. Host a session and invite others to join!',
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
          )
        else
          SizedBox(
            height: 125,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              scrollDirection: Axis.horizontal,
              itemCount: _openPlays.length,
              separatorBuilder: (context, index) => SizedBox(width: 16),
              itemBuilder: (context, index) {
                final play = _openPlays[index];
                final bool isFull = (play['spots_left'] ?? 0) <= 0;
                final String rawTimeStr = _normalizeTime(play['preferred_time'] ?? '');
                final String timeStr = rawTimeStr.replaceAll(':00', '').replaceAll(' AM', 'AM').replaceAll(' PM', 'PM');
                String month = '';
                String day = '';
                try {
                  final date = DateTime.parse(play['preferred_date']?.split('T')[0] ?? '');
                  const months = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
                  month = months[date.month - 1];
                  day = date.day.toString();
                } catch(e) {
                  month = 'TBA';
                  day = '-';
                }
                
                final content = Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: MediaQuery.of(context).size.width - 48,
                      margin: EdgeInsets.only(top: 6, left: 6, bottom: 6),
                      decoration: BoxDecoration(
                        color: AppColors.softWhite,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(color: AppColors.richBlack.withOpacity(0.08), blurRadius: 10, offset: Offset(0, 4)),
                        ],
                      ),
                      clipBehavior: Clip.hardEdge,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Left side: Date Block
                          Container(
                            width: 72,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: AppColors.brandingGradient,
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(month, style: TextStyle(color: AppColors.softWhite.withOpacity(0.9), fontSize: 13, fontWeight: FontWeight.bold, letterSpacing: 1)),
                                Text(day, style: TextStyle(color: AppColors.softWhite, fontSize: 26, fontWeight: FontWeight.w900, height: 1.1)),
                                SizedBox(height: 8),
                                Container(
                                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: AppColors.richBlack.withOpacity(0.2),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(timeStr, style: TextStyle(color: AppColors.softWhite, fontSize: 9, fontWeight: FontWeight.bold)),
                                ),
                              ],
                            ),
                          ),
                          
                          // Right side: Details
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(play['service_type'] ?? 'Court', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.deepTeal), maxLines: 1, overflow: TextOverflow.ellipsis),
                                            SizedBox(height: 2),
                                            Align(
                                              alignment: Alignment.centerLeft,
                                              child: Container(
                                                padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                                decoration: BoxDecoration(color: AppColors.primaryGreen.withOpacity(0.1), borderRadius: BorderRadius.circular(4)),
                                                child: Text(play['open_play_type']?.toString().toUpperCase() ?? 'DOUBLES', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: AppColors.primaryGreen)),
                                              ),
                                            ),
                                            SizedBox(height: 2),
                                            Text('Host: ${play['host_name'] ?? 'Unknown'}', style: TextStyle(color: AppColors.stoneGray, fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis),
                                            SizedBox(height: 2),
                                            Text(play['address'] ?? 'Cayang', style: TextStyle(color: AppColors.stoneGray, fontSize: 10), maxLines: 1, overflow: TextOverflow.ellipsis),
                                          ],
                                        ),
                                      ),
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        children: [
                                          Column(
                                            crossAxisAlignment: CrossAxisAlignment.end,
                                            children: [
                                              Icon(Icons.person, size: 16, color: Colors.greenAccent.withOpacity(0.5)),
                                              SizedBox(height: 2),
                                              Builder(
                                                builder: (context) {
                                                  int maxP = int.tryParse(play['open_play_max_players']?.toString() ?? '4') ?? 4;
                                                  int spotsL = int.tryParse(play['spots_left']?.toString() ?? '0') ?? 0;
                                                  int joinedP = maxP - spotsL;
                                                  if (joinedP < 0) joinedP = 0;
                                                  return Container(
                                                    padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: isFull ? Colors.red.shade50 : AppColors.primaryGreen.withOpacity(0.1),
                                                      borderRadius: BorderRadius.circular(4),
                                                    ),
                                                    child: Text(
                                                      isFull ? 'FULL' : '$joinedP/$maxP',
                                                      style: TextStyle(color: isFull ? Colors.red.shade700 : AppColors.primaryGreen, fontSize: 9, fontWeight: FontWeight.bold),
                                                    ),
                                                  );
                                                },
                                              ),
                                            ],
                                          ),
                                          SizedBox(height: 4),
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.location_on, size: 10, color: Colors.red),
                                              SizedBox(width: 2),
                                              Text(_getDistanceString(play['latitude'], play['longitude'], play['distance'] ?? '2.4 km away'), style: TextStyle(color: Colors.grey.shade600, fontSize: 9)),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                  Spacer(),
                                  Row(
                                    children: [
                                      Text(
                                        'P${play['open_play_price']}',
                                        style: TextStyle(fontFamily: 'Poppins', color: AppColors.deepTeal, fontSize: 16, fontWeight: FontWeight.w900),
                                      ),
                                      Spacer(),
                                      GestureDetector(
                                        onTap: () {
                                          final String playId = play['id'].toString().split(',').first;
                                          final String url = '${Uri.base.toString().split('?')[0]}?openplay=$playId';
                                          Clipboard.setData(ClipboardData(text: url));
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(content: Text('Share link copied to clipboard!'), backgroundColor: AppColors.primaryGreen, duration: Duration(seconds: 3)),
                                          );
                                        },
                                        child: Container(
                                          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                          decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(4)),
                                          child: Row(
                                            children: [
                                              Icon(Icons.share, color: Colors.grey.shade600, size: 12),
                                              SizedBox(width: 4),
                                              Text('Share', style: TextStyle(color: Colors.grey.shade600, fontSize: 10, fontWeight: FontWeight.bold)),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    
                    // Badge
                    if (!isFull)
                      Positioned(
                        top: 0,
                        left: 0,
                        child: Container(
                          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.accentLime,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [BoxShadow(color: AppColors.richBlack.withOpacity(0.1), blurRadius: 4, offset: Offset(0, 2))],
                          ),
                          child: Text('NEW', style: TextStyle(color: AppColors.richBlack, fontSize: 8, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
                        ),
                      ),
                    if (isFull)
                      Positioned(
                        top: 0,
                        left: 0,
                        child: Container(
                          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.stoneGray,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                              BoxShadow(color: AppColors.richBlack.withOpacity(0.1), blurRadius: 4, offset: Offset(0, 2)),
                            ],
                          ),
                          child: Text('FULL', style: TextStyle(color: AppColors.softWhite, fontSize: 8, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
                        ),
                      ),
                  ],
                );
                
                return GestureDetector(
                  onTap: () {
                    _showJoinersListBottomSheet(play);
                  },
                  child: content,
                );
              },
            ),
          ),
      ],
    );
  }

  void _showJoinOpenPlayDialog(Map<String, dynamic> play) {
    TextEditingController refController = TextEditingController();
    bool isSubmitting = false;
    int guestCount = 0;
    double price = double.tryParse(play['open_play_price']?.toString() ?? '0') ?? 0;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return Dialog.fullscreen(
              child: Scaffold(
                appBar: AppBar(
                  title: Text('Join Open Play', style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 18)),
                  leading: IconButton(
                    icon: Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                  actions: [
                    IconButton(
                      icon: Icon(Icons.share, color: AppColors.richBlack),
                      onPressed: () {
                        final String playId = play['id'].toString().split(',').first;
                        final String url = '${Uri.base.toString().split('?')[0]}?openplay=$playId';
                        Clipboard.setData(ClipboardData(text: url));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Share link copied to clipboard!'),
                            backgroundColor: AppColors.primaryGreen,
                            duration: Duration(seconds: 3),
                          ),
                        );
                      },
                    ),
                  ],
                  backgroundColor: AppColors.softWhite,
                  elevation: 0,
                  foregroundColor: AppColors.richBlack,
                ),
                body: SafeArea(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Host: ${play['host_name']}', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                        SizedBox(height: 8),
                        Row(
                          children: [
                            Text('${play['service_type']}', style: TextStyle(fontSize: 16, color: Colors.grey.shade700)),
                            SizedBox(width: 8),
                            Container(
                              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(color: AppColors.primaryGreen.withOpacity(0.1), borderRadius: BorderRadius.circular(4)),
                              child: Text(play['open_play_type']?.toString().toUpperCase() ?? 'DOUBLES', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.primaryGreen)),
                            ),
                          ],
                        ),
                        SizedBox(height: 16),
                        Text('Price: P${(price * (1 + guestCount)).toStringAsFixed(2)}', style: TextStyle(color: AppColors.primaryGreen, fontWeight: FontWeight.bold, fontSize: 20)),
                        SizedBox(height: 24),
                        Text('Bring Guests (Optional)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                        SizedBox(height: 8),
                        Container(
                          padding: EdgeInsets.symmetric(horizontal: 16),
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.grey.shade300),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<int>(
                              value: guestCount,
                              isExpanded: true,
                              items: [
                                DropdownMenuItem(value: 0, child: Text('Just me (+0)')),
                                DropdownMenuItem(value: 1, child: Text('+1 Guest')),
                                DropdownMenuItem(value: 2, child: Text('+2 Guests')),
                                DropdownMenuItem(value: 3, child: Text('+3 Guests')),
                              ],
                              onChanged: (val) {
                                if (val != null) {
                                  setStateDialog(() { guestCount = val; });
                                }
                              },
                            ),
                          ),
                        ),
                        SizedBox(height: 24),

                        if (play['open_play_instructions'] != null && play['open_play_instructions'].toString().isNotEmpty) ...[
                          Text('Instructions from Host', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                          SizedBox(height: 8),
                          Container(
                            width: double.infinity,
                            padding: EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.blue.shade50,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(play['open_play_instructions'], style: TextStyle(fontSize: 14)),
                          ),
                          SizedBox(height: 24),
                        ],

                        if (play['open_play_payment_details'] != null && play['open_play_payment_details'].toString().isNotEmpty) ...[
                          Text('Payment Details', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                          SizedBox(height: 8),
                          Container(
                            width: double.infinity,
                            padding: EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.green.shade50,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(play['open_play_payment_details'], style: TextStyle(fontSize: 14)),
                          ),
                          SizedBox(height: 24),
                        ],

                        Text('Payment Reference Number:', style: TextStyle(fontSize: 14, color: Colors.grey.shade800, fontWeight: FontWeight.w600)),
                        SizedBox(height: 8),
                        TextField(
                          controller: refController,
                          onChanged: (val) {
                            setStateDialog(() {});
                          },
                          decoration: InputDecoration(
                            hintText: 'Enter reference number',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                bottomNavigationBar: Container(
                  padding: EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: AppColors.softWhite,
                    boxShadow: [
                      BoxShadow(color: AppColors.richBlack.withOpacity(0.05), blurRadius: 10, offset: Offset(0, -5))
                    ]
                  ),
                  child: isSubmitting
                      ? Center(child: CircularProgressIndicator())
                      : ElevatedButton(
                          onPressed: refController.text.trim().isEmpty ? null : () async {
                            setStateDialog(() { isSubmitting = true; });
                            
                            final result = await _apiService.joinOpenPlay(
                              play['id'], 
                              _userEmail, 
                              refController.text.trim(),
                              guestCount
                            );
                            
                            setStateDialog(() { isSubmitting = false; });
                            
                            Navigator.pop(context); // Close dialog

                            if (result['success'] == true) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Successfully joined!'), backgroundColor: Colors.green),
                              );
                              _fetchOpenPlays(); // refresh
                            } else {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(result['message'] ?? 'Failed to join'), backgroundColor: Colors.red),
                              );
                            }
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryGreen,
                            foregroundColor: AppColors.softWhite,
                            padding: EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          child: Text('Confirm Join', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                        ),
                ),
              )
            );
          }
        );
      }
    );
  }

  void _showJoinersListBottomSheet(Map<String, dynamic> play) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Container(
          height: MediaQuery.of(context).size.height * 0.7,
          decoration: BoxDecoration(
            color: AppColors.softWhite,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              Container(
                padding: EdgeInsets.all(16),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.group, color: AppColors.primaryGreen),
                        SizedBox(width: 8),
                        Text('Joiners', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.primaryGreen)),
                      ],
                    ),
                    Row(
                      children: [
                        if (play['email'] != null && play['email'] != _userEmail)
                          TextButton.icon(
                            onPressed: () {
                              Navigator.pop(context);
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ChatScreen(
                                    userEmail: _userEmail,
                                    partnerEmail: play['email'],
                                    partnerName: play['host_name'] ?? 'Host',
                                  ),
                                ),
                              );
                            },
                            icon: Icon(Icons.chat_bubble_outline, size: 16),
                            label: Text('Message Host'),
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.primaryGreen,
                              padding: EdgeInsets.symmetric(horizontal: 12),
                            ),
                          ),
                        IconButton(
                          icon: Icon(Icons.close),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    )
                  ],
                ),
              ),
              Expanded(
                child: FutureBuilder<List<Map<String, dynamic>>>(
                  future: _apiService.fetchOpenPlayParticipants(play['id'].toString()),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.hasError || !snapshot.hasData || snapshot.data!.isEmpty) {
                      return Center(child: Text('No joiners yet.'));
                    }
                    final participants = snapshot.data!;
                    return ListView.builder(
                      itemCount: participants.length + 1,
                      itemBuilder: (context, index) {
                        if (index == participants.length) {
                          if ((play['open_play_instructions'] != null && play['open_play_instructions'].toString().isNotEmpty) || (play['openPlayInstructions'] != null && play['openPlayInstructions'].toString().isNotEmpty)) {
                            return Padding(
                              padding: EdgeInsets.fromLTRB(24, 16, 24, 16),
                              child: Container(
                                width: double.infinity,
                                padding: EdgeInsets.only(left: 16),
                                decoration: BoxDecoration(
                                  border: Border(left: BorderSide(color: Colors.grey.shade300, width: 2)),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Host Notes & Policies', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.primaryGreen)),
                                    SizedBox(height: 4),
                                    Text(
                                      (play['open_play_instructions'] ?? play['openPlayInstructions'] ?? '').toString(),
                                      style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                                    ),
                                    if ((play['open_play_payment_details'] != null && play['open_play_payment_details'].toString().isNotEmpty) || (play['openPlayPaymentDetails'] != null && play['openPlayPaymentDetails'].toString().isNotEmpty))
                                      Padding(
                                        padding: EdgeInsets.only(top: 8),
                                        child: Text(
                                          'Payment: ${(play['open_play_payment_details'] ?? play['openPlayPaymentDetails'] ?? '').toString()}',
                                          style: TextStyle(fontSize: 12, color: Colors.grey.shade700, fontStyle: FontStyle.italic),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            );
                          }
                          return SizedBox.shrink();
                        }

                        final p = participants[index];
                        final String name = p['full_name'] ?? 'Unknown User';
                        final String status = p['status'] ?? 'pending';
                        final int guestCount = int.tryParse(p['guest_count']?.toString() ?? '0') ?? 0;
                        final String guestText = guestCount > 0 ? ' (+$guestCount Guests)' : '';
                        
                        return Column(
                          children: [
                            ListTile(
                              leading: CircleAvatar(
                                backgroundColor: AppColors.primaryGreen.withOpacity(0.1),
                                child: Icon(Icons.person, color: AppColors.primaryGreen),
                              ),
                              title: Text('$name$guestText', style: TextStyle(fontWeight: FontWeight.bold)),
                              subtitle: Text(status.toUpperCase(), style: TextStyle(
                                color: status == 'approved' ? Colors.green : (status == 'rejected' ? Colors.red : Colors.orange),
                                fontWeight: FontWeight.bold,
                                fontSize: 12
                              )),
                            ),
                            if (index < participants.length - 1) Divider(),
                          ],
                        );
                      },
                    );
                  }
                ),
              ),
              if (play['has_joined'] != true)
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.fromLTRB(24, 16, 24, 42),
                  decoration: BoxDecoration(
                    color: AppColors.softWhite,
                    border: Border(top: BorderSide(color: Colors.grey.shade200)),
                  ),
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(context);
                      _showJoinOpenPlayDialog(play);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryGreen,
                      foregroundColor: AppColors.softWhite,
                      padding: EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                    ),
                    child: Text('Request Join', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  ),
                )
            ],
          )
        );
      }
    );
  }

  String _getDistanceString(dynamic lat, dynamic lng, String fallbackDistance) {
    if (_currentPosition == null || lat == null || lng == null) return fallbackDistance;
    final double? cLat = double.tryParse(lat.toString());
    final double? cLng = double.tryParse(lng.toString());
    if (cLat == null || cLng == null) return fallbackDistance;
    
    double distanceInMeters = Geolocator.distanceBetween(
      _currentPosition!.latitude, 
      _currentPosition!.longitude, 
      cLat, 
      cLng
    );
    
    return '${(distanceInMeters / 1000).toStringAsFixed(1)} km away';
  }

  String _getPriceDisplay(Map<String, dynamic> court) {
    String baseFallback = court['price']?.toString().replaceAll(RegExp(r'[^0-9.]'), '') ?? 'N/A';
    String dayRate = baseFallback;
    String nightRate = baseFallback;

    int dayStart = parseHourValue(court['day_start_hour'] ?? court['dayStartHour'] ?? court['day_start'], 6);
    int nightStart = parseHourValue(court['night_start_hour'] ?? court['nightStartHour'] ?? court['night_start'], 18);

    if (court['day_rate'] != null) dayRate = court['day_rate'].toString();
    else if (court['dayRate'] != null) dayRate = court['dayRate'].toString();

    if (court['night_rate'] != null) nightRate = court['night_rate'].toString();
    else if (court['nightRate'] != null) nightRate = court['nightRate'].toString();
    else if (court['night_price'] != null) nightRate = court['night_price'].toString();

    // The backend maps c.hourly_prices to variable_prices
    final rawHourly = court['serviceObj']?.variablePrices ?? court['variable_prices'] ?? court['hourly_prices'] ?? court['hourlyPrices'];
    if (rawHourly != null) {
      List<dynamic> hourlyList = [];
      if (rawHourly is List) {
        hourlyList = rawHourly;
      } else if (rawHourly is String) {
        try {
          hourlyList = json.decode(rawHourly);
        } catch (_) {}
      }
      
      for (var item in hourlyList) {
        if (item is Map && item['time'] != null && (item['price'] != null || item['standardPrice'] != null)) {
          final String timeStr = item['time'].toString();
          final int hour = int.tryParse(timeStr.split(':')[0]) ?? -1;
          final String priceVal = (item['price'] ?? item['standardPrice']).toString();
          if (hour == dayStart) {
            dayRate = priceVal;
          } else if (hour == nightStart) {
            nightRate = priceVal;
          }
        }
      }
    }
    
    // Convert float string like "300.0" to "300" if possible to keep it clean
    dayRate = dayRate.replaceAll(RegExp(r'\.0+$'), '').replaceAll(RegExp(r'\.00$'), '');
    nightRate = nightRate.replaceAll(RegExp(r'\.0+$'), '').replaceAll(RegExp(r'\.00$'), '');
    
    if (dayRate == nightRate) {
      return 'P$dayRate/hr';
    }
    return 'Day: P$dayRate | Night: P$nightRate';
  }

  Widget _buildOpenChallengesSection() {
    return ExpansionTile(
      shape: const Border(),
      collapsedShape: const Border(),
      initiallyExpanded: false,
      onExpansionChanged: (expanded) {
        if (expanded && !_openChallengesFetched) {
          _fetchOpenChallenges();
          setState(() { _openChallengesFetched = true; });
        }
      },
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(Icons.emoji_events, size: 22, color: AppColors.primaryGreen),
              SizedBox(width: 8),
              Text(
            'Active Open Challenges',
            style: TextStyle(fontFamily: 'Poppins', fontSize:  18 , fontWeight: FontWeight.w600, letterSpacing: -0.5, color: AppColors.deepTeal),
          ),
            ],
          ),
          if (_openChallenges.isNotEmpty)
            GestureDetector(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => OpenChallengesScreen(),
                  ),
                ).then((_) => _loadUserData());
              },
              child: Text('See All', style: TextStyle(color: AppColors.primaryGreen, fontWeight: FontWeight.bold, fontSize: 14)),
            ),
        ],
      ),
      children: [
        if (!_openChallengesFetched)
          Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator(color: AppColors.accentLime))
        else
        if (_openChallenges.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Container(
            padding: EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Row(
              children: [
                CustomPaddleIcon(color: Colors.grey.shade400),
                SizedBox(width: 16),
                Expanded(
                  child: Text(
                    'No active open challenges right now. Post a challenge and wait for opponents!',
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
          )
        else
          SizedBox(
            height: 200,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              scrollDirection: Axis.horizontal,
              itemCount: _openChallenges.length,
              separatorBuilder: (context, index) => SizedBox(width: 16),
              itemBuilder: (context, index) {
                final challenge = _openChallenges[index];
                
                final String rawTimeStr = _normalizeTime(challenge['preferred_time'] ?? '');
                final String timeStr = rawTimeStr.replaceAll(':00', '').replaceAll(' AM', 'AM').replaceAll(' PM', 'PM');
                String month = '';
                String day = '';
                try {
                  final date = DateTime.parse(challenge['preferred_date']?.split('T')[0] ?? '');
                  const months = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
                  month = months[date.month - 1];
                  day = date.day.toString();
                } catch(e) {
                  month = 'TBA';
                  day = '-';
                }
                
                final isDoubles = challenge['challenge_type'] == 'doubles';
                final hostDisplay = isDoubles && challenge['host_tandem_name'] != null && challenge['host_tandem_name'].isNotEmpty
                    ? challenge['host_tandem_name']
                    : (challenge['host_name'] ?? 'Unknown');
                
                final courtName = challenge['service_type'] ?? 'Unknown Court';
                final courtData = _courtsList.isNotEmpty 
                    ? _courtsList.cast<Map<String, dynamic>?>().firstWhere((c) => c != null && c['name'] == courtName, orElse: () => null) 
                    : null;
                final address = courtData != null && courtData['address'] != null && courtData['address'].toString().isNotEmpty 
                    ? courtData['address'] 
                    : 'Cayang, Bogo';

                return GestureDetector(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => OpenChallengesScreen(),
                      ),
                    ).then((_) => _loadUserData());
                  },
                  child: Container(
                    width: MediaQuery.of(context).size.width - 48,
                    margin: EdgeInsets.only(top: 6, left: 6, bottom: 6),
                    decoration: BoxDecoration(
                      color: AppColors.softWhite,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(color: AppColors.richBlack.withOpacity(0.08), blurRadius: 10, offset: Offset(0, 4)),
                      ],
                    ),
                    clipBehavior: Clip.hardEdge,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Left side: Date Block
                        Container(
                          width: 72,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [AppColors.deepTeal, AppColors.primaryGreen],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(month, style: TextStyle(color: AppColors.softWhite.withOpacity(0.9), fontSize: 13, fontWeight: FontWeight.bold, letterSpacing: 1)),
                              Text(day, style: TextStyle(color: AppColors.softWhite, fontSize: 26, fontWeight: FontWeight.w900, height: 1.1)),
                              SizedBox(height: 8),
                              Container(
                                padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppColors.richBlack.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(timeStr, style: TextStyle(color: AppColors.softWhite, fontSize: 9, fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ),
                        ),
                        
                        // Right side: Details
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                  children: [
                                    // Host Side
                                    Expanded(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          isDoubles
                                              ? SizedBox(
                                                  height: 32,
                                                  width: 50,
                                                  child: Stack(
                                                    alignment: Alignment.center,
                                                    children: [
                                                      Positioned(
                                                        left: 0,
                                                        child: CircleAvatar(
                                                          radius: 16,
                                                          backgroundColor: Colors.grey.shade300,
                                                          child: Icon(Icons.person, color: Colors.white, size: 18),
                                                        ),
                                                      ),
                                                      Positioned(
                                                        right: 0,
                                                        child: CircleAvatar(
                                                          radius: 16,
                                                          backgroundColor: Colors.grey.shade400,
                                                          child: Icon(Icons.person, color: Colors.white, size: 18),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                )
                                              : CircleAvatar(
                                                  radius: 18,
                                                  backgroundColor: Colors.grey.shade300,
                                                  child: Icon(Icons.person, color: Colors.white, size: 20),
                                                ),
                                          SizedBox(height: 4),
                                          Text(
                                            hostDisplay,
                                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.richBlack),
                                            maxLines: 2,
                                            textAlign: TextAlign.center,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                    // VS
                                    Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 4),
                                      child: Text('VS', style: TextStyle(color: AppColors.accentLime, fontWeight: FontWeight.w900, fontSize: 16, fontStyle: FontStyle.italic)),
                                    ),
                                    // Challenger Side
                                    Expanded(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          isDoubles
                                              ? SizedBox(
                                                  height: 32,
                                                  width: 50,
                                                  child: Stack(
                                                    alignment: Alignment.center,
                                                    children: [
                                                      Positioned(
                                                        left: 0,
                                                        child: CircleAvatar(
                                                          radius: 16,
                                                          backgroundColor: challenge['accepted_challenger_name'] != null ? Colors.grey.shade300 : AppColors.primaryGreen.withOpacity(0.1),
                                                          child: Icon(challenge['accepted_challenger_name'] != null ? Icons.person : Icons.help_outline, color: challenge['accepted_challenger_name'] != null ? Colors.white : AppColors.primaryGreen, size: 18),
                                                        ),
                                                      ),
                                                      Positioned(
                                                        right: 0,
                                                        child: CircleAvatar(
                                                          radius: 16,
                                                          backgroundColor: challenge['accepted_challenger_name'] != null ? Colors.grey.shade400 : AppColors.primaryGreen.withOpacity(0.2),
                                                          child: Icon(challenge['accepted_challenger_name'] != null ? Icons.person : Icons.help_outline, color: challenge['accepted_challenger_name'] != null ? Colors.white : AppColors.primaryGreen, size: 18),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                )
                                              : CircleAvatar(
                                                  radius: 18,
                                                  backgroundColor: challenge['accepted_challenger_name'] != null ? Colors.grey.shade300 : AppColors.primaryGreen.withOpacity(0.1),
                                                  child: Icon(challenge['accepted_challenger_name'] != null ? Icons.person : Icons.help_outline, color: challenge['accepted_challenger_name'] != null ? Colors.white : AppColors.primaryGreen, size: 20),
                                                ),
                                          SizedBox(height: 4),
                                          Text(
                                            challenge['accepted_challenger_name'] != null 
                                                ? challenge['accepted_challenger_name']
                                                : 'Accepting\nChallengers',
                                            style: TextStyle(
                                              fontSize: challenge['accepted_challenger_name'] != null ? 12 : 11, 
                                              fontWeight: challenge['accepted_challenger_name'] != null ? FontWeight.bold : FontWeight.normal,
                                              fontStyle: challenge['accepted_challenger_name'] != null ? FontStyle.normal : FontStyle.italic, 
                                              color: challenge['accepted_challenger_name'] != null ? AppColors.richBlack : Colors.grey.shade600, 
                                              height: 1.1
                                            ),
                                            textAlign: TextAlign.center,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                SizedBox(height: 8),
                                Container(
                                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: Colors.grey.shade50,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: Colors.grey.shade200)
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Icon(Icons.sports_tennis, size: 12, color: AppColors.primaryGreen),
                                          SizedBox(width: 4),
                                          Expanded(child: Text(courtName, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.richBlack), maxLines: 1, overflow: TextOverflow.ellipsis)),
                                        ]
                                      ),
                                      SizedBox(height: 2),
                                      Row(
                                        children: [
                                          Icon(Icons.location_on, size: 12, color: Colors.grey.shade500),
                                          SizedBox(width: 4),
                                          Expanded(child: Text(address, style: TextStyle(fontSize: 10, color: Colors.grey.shade600), maxLines: 1, overflow: TextOverflow.ellipsis)),
                                        ]
                                      )
                                    ]
                                  )
                                ),
                                Padding(
                                    padding: const EdgeInsets.only(top: 8.0),
                                    child: SizedBox(
                                      width: double.infinity,
                                      height: 28,
                                      child: ElevatedButton.icon(
                                        icon: Icon(Icons.videocam, size: 14),
                                        label: Text(_userEmail == challenge['host_email'] ? 'Start Live Stream' : 'Watch Live', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.redAccent,
                                          foregroundColor: Colors.white,
                                          padding: EdgeInsets.zero,
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30))
                                        ),
                                        onPressed: () {
                                          Navigator.push(context, MaterialPageRoute(builder: (_) => LiveBroadcastScreen(
                                            channelName: 'match_${challenge['id']}',
                                            isBroadcaster: _userEmail == challenge['host_email'],
                                            hostName: hostDisplay,
                                            challengerName: challenge['accepted_challenger_name'] ?? 'Challenger',
                                          )));
                                        },
                                      )
                                    )
                                  )
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildCourtCard(Map<String, dynamic> court, String courtId, bool isFav) {
    String logoUrl = (court['logo_url'] ?? court['logoUrl'] ?? court['logo'] ?? court['court_logo'] ?? '').toString().trim();

    return Container(
      width: 170,
      decoration: BoxDecoration(
        color: AppColors.softWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(color: AppColors.richBlack.withOpacity(0.05), blurRadius: 8, offset: Offset(0, 4)),
        ],
      ),
      clipBehavior: Clip.hardEdge,
      child: InkWell(
        onTap: () {
          final matchingVenue = _findVenueForCourt(court);
          _navigateToBookingScreen(
            venue: matchingVenue,
            initialServiceName: court['name'],
            skipServiceSelection: true,
          );
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Image Header with Court Logo Overlay
            SizedBox(
              width: double.infinity,
              height: 105,
              child: Stack(
                children: [
                  Container(
                    width: double.infinity,
                    height: 105,
                    decoration: BoxDecoration(
                      color: AppColors.primaryGreen,
                      image: court['image'] != null && court['image'].toString().isNotEmpty
                          ? DecorationImage(
                              image: NetworkImage(court['image']),
                              fit: BoxFit.cover,
                              colorFilter: ColorFilter.mode(Colors.black.withOpacity(0.4), BlendMode.darken),
                            )
                          : null,
                    ),
                  ),
                  Positioned(
                    top: 8,
                    left: 8,
                    right: 8,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.4),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              CustomPaddleIcon(color: AppColors.softWhite, size: 12),
                              SizedBox(width: 4),
                              Text(court['rating'] ?? '4.8', style: TextStyle(color: AppColors.softWhite, fontSize: 11, fontWeight: FontWeight.bold)),
                              Icon(Icons.star, color: Colors.amber, size: 11),
                            ],
                          ),
                        ),
                        InkWell(
                          onTap: () {
                            setState(() {
                              if (isFav) {
                                _favoriteCourts.remove(courtId);
                              } else {
                                _favoriteCourts.add(courtId);
                              }
                            });
                          },
                          child: Container(
                            padding: EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.4),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              isFav ? Icons.favorite : Icons.favorite_border,
                              color: isFav ? Colors.red : AppColors.softWhite,
                              size: 14,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                   // Court Logo Badge overlay on bottom-left of photo card
                  Positioned(
                    bottom: 6,
                    left: 8,
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                        border: Border.all(color: Colors.white, width: 2),
                        boxShadow: [
                          BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 2)),
                        ],
                      ),
                      child: ClipOval(
                        child: logoUrl.isNotEmpty
                            ? Image.network(
                                logoUrl,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Icon(Icons.sports_tennis, size: 16, color: AppColors.primaryGreen),
                              )
                            : Icon(Icons.sports_tennis, size: 16, color: AppColors.primaryGreen),
                      ),
                    ),
                  ),
                  if (court['is_verified'] == true ||
                      court['isVerified'] == true ||
                      _verifiedCourtIdsCache.contains(courtId) ||
                      _verifiedCourtIdsCache.contains(court['id']?.toString()) ||
                      _verifiedVenuesCache.contains((court['name'] ?? '').toString().trim().toLowerCase()) ||
                      _verifiedVenuesCache.contains((court['venueName'] ?? court['venue_name'] ?? court['venue'] ?? '').toString().trim().toLowerCase()))
                    Positioned(
                      bottom: 6,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFF38BDF8).withOpacity(0.6), width: 0.8),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF0284C7).withOpacity(0.35),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(Icons.verified_rounded, color: Color(0xFF38BDF8), size: 11),
                            SizedBox(width: 3),
                            Text(
                              'VERIFIED',
                              style: TextStyle(
                                fontFamily: 'Poppins',
                                color: Colors.white,
                                fontSize: 8.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            
            // 2. Highlight Strip (Price)
            Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              color: Color(0xFFE8F5E9),
              child: Text(
                _getPriceDisplay(court),
                style: TextStyle(color: AppColors.primaryGreen, fontSize: 12, fontWeight: FontWeight.bold),
                maxLines: 1, overflow: TextOverflow.ellipsis,
              ),
            ),
            
            // 3. White Body
            Expanded(
              child: Container(
                padding: EdgeInsets.all(10),
                color: AppColors.softWhite,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      court['address'] ?? 'Cayang',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.richBlack),
                      maxLines: 2, overflow: TextOverflow.ellipsis,
                    ),

                    Spacer(),
                    Row(
                      children: [
                        Icon(Icons.location_on, size: 12, color: Colors.red),
                        SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            _getDistanceString(court['latitude'], court['longitude'], court['distance'] ?? '2.4 km away'),
                            style: TextStyle(color: Colors.grey.shade700, fontSize: 10),
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (court['latitude'] != null && court['longitude'] != null) ...[
                          SizedBox(width: 4),
                          InkWell(
                            onTap: () {
                              if (_currentPosition != null) {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => MapRouteScreen(
                                      startLocation: LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
                                      endLocation: LatLng(
                                        double.parse(court['latitude'].toString()),
                                        double.parse(court['longitude'].toString())
                                      ),
                                      destinationName: court['name'] ?? 'Court',
                                    ),
                                  ),
                                );
                              } else {
                                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Please enable location services first')));
                                _determinePosition();
                              }
                            },
                            child: Container(
                              height: 24,
                              width: 24,
                              decoration: BoxDecoration(
                                color: Color(0xFFE3F2FD),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Center(
                                child: Icon(Icons.directions, size: 14, color: Color(0xFF1976D2)),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    SizedBox(height: 4),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () {
                          final matchingVenue = _findVenueForCourt(court);
                          _navigateToBookingScreen(
                            venue: matchingVenue,
                            initialServiceName: court['name'],
                            skipServiceSelection: true,
                          );
                        },
                        child: const Text('Book'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showMessageOwnerSheet(BuildContext context, String courtName) {
    final TextEditingController _msgCtrl = TextEditingController();
    bool _isSending = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.softWhite,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: EdgeInsets.fromLTRB(24, 24, 24, 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Handle bar
                Center(
                  child: Container(
                    width: 40, height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                SizedBox(height: 24),

                // Header
                Row(
                  children: [
                    Container(
                      padding: EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.primaryGreen.withOpacity(0.08),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.chat_bubble_outline_rounded, color: AppColors.primaryGreen, size: 22),
                    ),
                    SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Message Court Owner', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                          Text(courtName, style: TextStyle(color: Colors.grey.shade500, fontSize: 13)),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close, color: Colors.grey.shade600),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),

                SizedBox(height: 24),

                // Message Field
                TextField(
                  controller: _msgCtrl,
                  maxLines: 4,
                  minLines: 3,
                  decoration: InputDecoration(
                    hintText: 'Ask about availability, pricing, facilities...',
                    hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 14),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.grey.shade300),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppColors.primaryGreen, width: 2),
                    ),
                    contentPadding: EdgeInsets.all(16),
                  ),
                ),

                SizedBox(height: 16),

                // Send Button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isSending
                        ? null
                        : () async {
                            final msg = _msgCtrl.text.trim();
                            if (msg.isEmpty) return;
                            setSheetState(() => _isSending = true);

                            try {
                              final ownerEmail = await _apiService.getOwnerEmailByCourt(courtName);
                              
                              // Send the message via new message API
                              await _apiService.sendMessage(
                                _userEmail,
                                ownerEmail,
                                courtName,
                                msg,
                              );
                              
                              // Keep the notification as well
                              await _apiService.sendNotification(
                                ownerEmail,
                                _userEmail,
                                'ðŸ’¬ Message from ${_userName.split(" ").first} about $courtName',
                                msg,
                              );
                              
                              Navigator.pop(ctx);
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ChatScreen(
                                    userEmail: _userEmail,
                                    partnerEmail: ownerEmail,
                                    partnerName: 'Court Owner', // Fallback, would ideally be the owner's actual name
                                  ),
                                ),
                              );
                            } catch (e) {
                              setSheetState(() => _isSending = false);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Failed to send message.'),
                                  backgroundColor: Colors.redAccent,
                                ),
                              );
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryGreen,
                      foregroundColor: AppColors.softWhite,
                      elevation: 0,
                      padding: EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: _isSending
                        ? SizedBox(width: 24, height: 20, child: CircularProgressIndicator(color: AppColors.softWhite, strokeWidth: 2))
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.send_rounded, size: 18),
                              SizedBox(width: 8),
                              Text('Send Message', style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 15)),
                            ],
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showFilterSheet() {
    double tempMaxPrice = _filterMaxPrice;
    double tempMinRating = _filterMinRating;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Container(
              decoration: const BoxDecoration(
                color: AppColors.softWhite,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 37),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Handle bar
                  Center(
                    child: Container(
                      width: 40, height: 4,
                      decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                  const SizedBox(height: 20),
                  // Header
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Filter Courts', style: TextStyle(fontFamily: 'Poppins', fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.richBlack)),
                      TextButton(
                        onPressed: () => setSheetState(() { tempMaxPrice = 1000; tempMinRating = 0; }),
                        child: const Text('Reset', style: TextStyle(fontFamily: 'Poppins', color: Color(0xFF8E24AA), fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  // Price range
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Max Price per hour', style: TextStyle(fontFamily: 'Poppins', fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.richBlack)),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(color: const Color(0xFFF3E5F5), borderRadius: BorderRadius.circular(20)),
                        child: Text(
                          tempMaxPrice >= 1000 ? 'Any' : 'P${tempMaxPrice.toInt()}',
                          style: const TextStyle(fontFamily: 'Poppins', fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF8E24AA)),
                        ),
                      ),
                    ],
                  ),
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      activeTrackColor: const Color(0xFF8E24AA),
                      thumbColor: const Color(0xFF8E24AA),
                      overlayColor: const Color(0x298E24AA),
                      inactiveTrackColor: Colors.grey.shade200,
                      trackHeight: 4,
                    ),
                    child: Slider(
                      value: tempMaxPrice,
                      min: 100,
                      max: 1000,
                      divisions: 18,
                      onChanged: (v) => setSheetState(() => tempMaxPrice = v),
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('P100', style: TextStyle(fontFamily: 'Poppins', fontSize: 11, color: Colors.grey.shade500)),
                      Text('P1000+', style: TextStyle(fontFamily: 'Poppins', fontSize: 11, color: Colors.grey.shade500)),
                    ],
                  ),
                  const SizedBox(height: 24),
                  // Minimum rating
                  const Text('Minimum Rating', style: TextStyle(fontFamily: 'Poppins', fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.richBlack)),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: [0.0, 1.0, 2.0, 3.0, 4.0, 4.5].map((rating) {
                      final bool selected = tempMinRating == rating;
                      return GestureDetector(
                        onTap: () => setSheetState(() => tempMinRating = rating),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: selected ? const Color(0xFF8E24AA) : Colors.grey.shade100,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: selected ? const Color(0xFF8E24AA) : Colors.grey.shade300),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.star_rounded, size: 14, color: selected ? AppColors.softWhite : Colors.amber),
                              const SizedBox(width: 3),
                              Text(
                                rating == 0 ? 'Any' : '${rating}+',
                                style: TextStyle(fontFamily: 'Poppins', fontSize: 12, fontWeight: FontWeight.w600, color: selected ? AppColors.softWhite : AppColors.richBlack),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 28),
                  // Apply button
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        setState(() {
                          _filterMaxPrice = tempMaxPrice;
                          _filterMinRating = tempMinRating;
                        });
                        Navigator.pop(context);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF8E24AA),
                        foregroundColor: AppColors.softWhite,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        elevation: 0,
                      ),
                      child: const Text('Apply Filters', style: TextStyle(fontFamily: 'Poppins', fontSize: 15, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildHorizontalCircleActions() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _buildCircleActionButton(
            label: 'Coaches',
            icon: Icons.school_rounded,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const CoachesDirectoryScreen(),
                ),
              );
            },
          ),
          _buildCircleActionButton(
            label: 'My Bookings',
            icon: Icons.confirmation_number_outlined,
            badgeCount: _upcomingBookings.length,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => _StandaloneBookingsScreen(dashboardState: this),
                ),
              );
            },
          ),
          _buildCircleActionButton(
            label: 'Open Plays',
            icon: Icons.sports_tennis,
            badgeCount: _openPlays.length,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => AllOpenPlaysScreen(
                    openPlays: _openPlays,
                    onJoinPlay: _showJoinOpenPlayDialog,
                    onViewJoiners: _showJoinersListBottomSheet,
                  ),
                ),
              );
            },
          ),
          _buildCircleActionButton(
            label: 'Challenges',
            icon: Icons.emoji_events,
            badgeCount: _openChallenges.length,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => OpenChallengesScreen(),
                ),
              );
            },
          ),
          _buildCircleActionButton(
            label: 'Pasalo',
            icon: Icons.swap_horiz,
            badgeCount: _pasaloCourts.length,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => PasaloCourtsScreen(),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCircleActionButton({
    required String label,
    required IconData icon,
    required VoidCallback onTap,
    int badgeCount = 0,
    Color? badgeColor,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.richBlack,
                ),
                child: Center(
                  child: Icon(
                    icon,
                    color: AppColors.accentLime,
                    size: 24,
                  ),
                ),
              ),
              if (badgeCount > 0)
                Positioned(
                  top: -2,
                  right: -2,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      color: badgeColor ?? Colors.redAccent,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                    constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                    child: Center(
                      child: Text(
                        badgeCount > 9 ? '9+' : '$badgeCount',
                        style: const TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: GoogleFonts.outfit(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.richBlack,
            ),
          ),
        ],
      ),
    );
  }

  void _showMyUpcomingBookingsSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(28),
              topRight: Radius.circular(28),
            ),
          ),
          padding: const EdgeInsets.only(top: 16, bottom: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'My Upcoming Bookings',
                      style: GoogleFonts.outfit(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.richBlack,
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.pop(context);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => _StandaloneBookingsScreen(dashboardState: this),
                          ),
                        );
                      },
                      child: Text(
                        'View All',
                        style: TextStyle(
                          color: AppColors.primaryGreen,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (_upcomingBookings.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 36),
                  child: Center(
                    child: Text(
                      'No upcoming bookings found.',
                      style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
                    ),
                  ),
                )
              else
                _NextBookingCarousel(
                  bookings: _upcomingBookings,
                  onView: (b) {
                    Navigator.pop(context);
                    _showBookingDetailDialog(b);
                  },
                  onGetDirection: (b) {
                    Navigator.pop(context);
                    _handleGetDirection(b);
                  },
                  onPasalo: (b) {
                    Navigator.pop(context);
                    _showPostPasaloDialog(b);
                  },
                  getWeekday: _getWeekdayAbbr,
                  getMonth: _getMonthAbbr,
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCloudinaryBannerCarousel() {
    const String promoUrl =
        'https://res.cloudinary.com/doxih7ab3/image/upload/v1793249996/queuing-system-uploads/1793249994771-594446.png';

    return _CloudinaryBannerCarousel(banners: const [
      {
        'image': promoUrl,
        'title': '',
        'subtitle': '',
      },
    ]);
  }

  Widget _buildNextBookingCard() {
    if (_upcomingBookings.isEmpty) {
      return Container(
        height: 185,
        child: Center(
          child: Text('No upcoming bookings', style: TextStyle(color: Colors.grey)),
        )
      );
    }

    return _NextBookingCarousel(
      bookings: _upcomingBookings, 
      onView: _showBookingDetailDialog, 
      onGetDirection: _handleGetDirection, 
      onPasalo: _showPostPasaloDialog,
      getWeekday: _getWeekdayAbbr, 
      getMonth: _getMonthAbbr
    );
  }

  Future<void> _handleGetDirection(dynamic booking) async {
    if (_currentPosition == null) {
      await _determinePosition();
    }
    
    if (_currentPosition != null && booking['court_lat'] != null && booking['court_lng'] != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => MapRouteScreen(
            startLocation: LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
            endLocation: LatLng(
              double.parse(booking['court_lat'].toString()),
              double.parse(booking['court_lng'].toString())
            ),
            destinationName: booking['service_type'] ?? 'Court',
          ),
        ),
      );
    } else if (_currentPosition == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Please enable location services and try again.')));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Court location data unavailable.')));
    }
  }

  void _showBookingDetailDialog(dynamic booking) {
    bool isAssume = booking['is_assume'] == true || booking['is_assume'] == 'true' || booking['is_assume'] == 1 || booking['is_assume'] == '1';
    String bStatus = (booking['status'] ?? '').toString().trim().toLowerCase();
    bool showPasalo = !isAssume && bStatus != 'cancelled' && bStatus != 'completed';

    String formattedDate = booking['appointment_date'] ?? 'N/A';
    try {
      if (formattedDate.isNotEmpty && formattedDate != 'N/A') {
        final parsed = DateTime.parse(formattedDate).toLocal();
        formattedDate = '${_getWeekdayAbbr(parsed.weekday)}, ${_getMonthAbbr(parsed.month)} ${parsed.day}, ${parsed.year}';
      }
    } catch (_) {}

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(booking['service_type'] ?? 'Booking Detail', style: TextStyle(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (booking['id'] != null) ...[
              Text('Booking #${booking['id']}', style: TextStyle(fontWeight: FontWeight.bold)),
              SizedBox(height: 8),
            ],
            Text('Date: $formattedDate'),
            SizedBox(height: 8),
            Text('Time: ${booking['appointment_time'] ?? 'N/A'}'),
            SizedBox(height: 8),
            Text('Location: ${booking['court_address'] ?? 'N/A'}'),
            SizedBox(height: 8),
            Text('Amount: P${booking['total_amount'] ?? booking['amount'] ?? '0'}'),
            SizedBox(height: 8),
            Text('Status: ${(booking['status'] ?? 'Confirmed').toString().replaceAll('confirmed', 'Confirmed').replaceAll('pending', 'Pending')}', style: TextStyle(color: AppColors.accentLime, fontWeight: FontWeight.bold)),
            if (isAssume) ...[
              SizedBox(height: 8),
              Text('Pasalo Price: P${booking['assume_price'] ?? '0'}', style: TextStyle(color: Colors.orange, fontWeight: FontWeight.bold)),
            ],
          ],
        ),
        actions: [
          if (booking['is_open_play']?.toString() == 'true' || booking['is_open_play'] == true || booking['is_open_play'] == 1)
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                _showEditOpenPlayDialog(booking);
              },
              child: Text('Edit Open Play', style: TextStyle(color: AppColors.primaryGreen, fontWeight: FontWeight.bold)),
            ),
          if (showPasalo)
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.deepOrange.shade700,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () {
                Navigator.pop(context);
                _showPostPasaloDialog(booking);
              },
              child: Text('POST FOR PASALO', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          if (isAssume)
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryGreen,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () {
                Navigator.pop(context);
                _showPasaloRequestsDialog(booking);
              },
              child: Text('VIEW PASALO REQUESTS', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          if (booking['id'] != null)
            ElevatedButton.icon(
              icon: const Icon(Icons.confirmation_number_outlined, size: 16),
              label: const Text('COURT PASS', style: TextStyle(fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryGreen,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CourtPassScreen(bookingId: booking['id'].toString()),
                  ),
                );
              },
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Close', style: TextStyle(color: AppColors.richBlack)),
          ),
        ],
      ),
    );
  }

  void _showPasaloRequestsDialog(dynamic booking) async {
    final requests = await _apiService.fetchPasaloRequests(booking['id'].toString());
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) => StatefulBuilder(
        builder: (context, setStateSB) {
          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
            child: Container(
              height: MediaQuery.of(context).size.height * 0.7,
              padding: EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Pasalo Requests', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  SizedBox(height: 8),
                  Text('Players requesting to assume this court booking.'),
                  SizedBox(height: 16),
                  Expanded(
                    child: requests.isEmpty 
                      ? Center(child: Text('No requests yet.', style: TextStyle(color: Colors.grey)))
                      : ListView.builder(
                          itemCount: requests.length,
                          itemBuilder: (context, index) {
                            final req = requests[index];
                            final bool hasAcceptedOrPaid = requests.any((r) => r['status'] == 'accepted' || r['status'] == 'payment_sent');
                            
                            Widget? trailingButton;
                            if (req['status'] == 'pending' && !hasAcceptedOrPaid) {
                              trailingButton = ElevatedButton(
                                onPressed: () async {
                                  final success = await _apiService.acceptPasaloRequest(req['id'].toString());
                                  if (success) {
                                    Navigator.pop(context);
                                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Player accepted! Waiting for them to send payment.'), backgroundColor: AppColors.primaryGreen));
                                    _fetchBookings(_userEmail);
                                                              } else {
                                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to accept request.'), backgroundColor: Colors.red));
                                  }
                                },
                                style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryGreen, foregroundColor: Colors.white),
                                child: Text('Accept'),
                              );
                            } else if (req['status'] == 'accepted') {
                              trailingButton = ElevatedButton(
                                onPressed: () async {
                                  final success = await _apiService.cancelPasaloAcceptance(req['id'].toString());
                                  if (success) {
                                    Navigator.pop(context);
                                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Acceptance cancelled. Court is back on the Pasalo board.'), backgroundColor: Colors.orange));
                                    _fetchBookings(_userEmail);
                                                              } else {
                                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to cancel.'), backgroundColor: Colors.red));
                                  }
                                },
                                style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
                                child: Text('Cancel'),
                              );
                            } else if (req['status'] == 'payment_sent') {
                              trailingButton = ElevatedButton(
                                onPressed: () async {
                                  final success = await _apiService.approvePasaloRequest(req['id'].toString());
                                  if (success) {
                                    Navigator.pop(context);
                                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Payment verified! Court transferred.'), backgroundColor: AppColors.primaryGreen));
                                    _fetchBookings(_userEmail);
                                                              } else {
                                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to verify transfer.'), backgroundColor: Colors.red));
                                  }
                                },
                                style: ElevatedButton.styleFrom(backgroundColor: Colors.blue, foregroundColor: Colors.white),
                                child: Text('Verify & Transfer'),
                              );
                            }

                            return Card(
                              child: ListTile(
                                title: Text(req['requester_name'] ?? 'Unknown'),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Phone: ${req['requester_phone'] ?? 'N/A'}'),
                                    Text('Status: ${req['status']}', style: TextStyle(fontWeight: FontWeight.bold, color: req['status'] == 'pending' ? Colors.orange : (req['status'] == 'accepted' ? Colors.blue : Colors.green))),
                                  ],
                                ),
                                trailing: trailingButton,
                                onTap: () {
                                  if (req['proof_of_payment'] != null) {
                                    showDialog(
                                      context: context,
                                      builder: (_) => AlertDialog(
                                        title: Text('Proof of Payment'),
                                        content: Image.memory(base64Decode(req['proof_of_payment'])),
                                        actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text('Close'))],
                                      )
                                    );
                                  } else if (req['status'] == 'payment_sent') {
                                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No receipt uploaded.')));
                                  }
                                },
                              ),
                            );
                          },
                        ),
                  ),
                  ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text('Close'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showPostPasaloDialog(dynamic booking) {
    final priceCtrl = TextEditingController(text: booking['total_amount']?.toString() ?? booking['amount']?.toString() ?? '0');
    final notesCtrl = TextEditingController();
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) => StatefulBuilder(
        builder: (context, setStateSB) {
          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
            child: SingleChildScrollView(
              padding: EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Post Court for Pasalo', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  SizedBox(height: 8),
                  Text('Allow another player to assume this booking. Enter the price and payment details.'),
                  SizedBox(height: 24),
                  TextField(
                    controller: priceCtrl,
                    decoration: InputDecoration(labelText: 'Pasalo Price (P)', border: OutlineInputBorder()),
                    keyboardType: TextInputType.number,
                  ),
                  SizedBox(height: 16),
                  TextField(
                    controller: notesCtrl,
                    decoration: InputDecoration(labelText: 'Payment Instructions (e.g. GCash number)', border: OutlineInputBorder()),
                    maxLines: 3,
                  ),
                  SizedBox(height: 24),
                  if (isSubmitting)
                    Center(child: CircularProgressIndicator())
                  else
                    ElevatedButton(
                      onPressed: () async {
                        setStateSB(() => isSubmitting = true);
                        final success = await _apiService.postForPasalo(
                          booking['id'].toString(), 
                          priceCtrl.text, 
                          notesCtrl.text
                        );
                        if (mounted) {
                          if (success) {
                            Navigator.pop(context);
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Posted for Pasalo successfully!'), backgroundColor: AppColors.primaryGreen));
                            _fetchBookings(_userEmail);
                                              } else {
                            setStateSB(() => isSubmitting = false);
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to post.'), backgroundColor: Colors.red));
                          }
                        }
                      },
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.orange, foregroundColor: Colors.white, padding: EdgeInsets.symmetric(vertical: 16)),
                      child: Text('Confirm Post', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showEditOpenPlayDialog(dynamic booking) {
    String type = booking['open_play_type']?.toString().toUpperCase() ?? 'DOUBLES';
    final maxPlayersCtrl = TextEditingController(text: booking['open_play_max_players']?.toString() ?? '4');
    final priceCtrl = TextEditingController(text: booking['open_play_price']?.toString() ?? '0');
    final instructionsCtrl = TextEditingController(text: booking['open_play_instructions']?.toString() ?? '');
    final paymentCtrl = TextEditingController(text: booking['open_play_payment_details']?.toString() ?? '');
    bool isSaving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) => StatefulBuilder(
        builder: (context, setStateSB) {
          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
            child: SingleChildScrollView(
              padding: EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Edit Open Play', style: TextStyle(fontFamily: 'Poppins', fontSize: 20, fontWeight: FontWeight.bold)),
                      IconButton(icon: Icon(Icons.close), onPressed: () => Navigator.pop(context)),
                    ],
                  ),
                  SizedBox(height: 16),
                  Text('Format Type', style: TextStyle(fontWeight: FontWeight.bold)),
                  SizedBox(height: 8),
                  Row(
                    children: ['SINGLES', 'DOUBLES', 'SOCIAL'].map((t) {
                      final isSelected = type == t;
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(right: t == 'SOCIAL' ? 0 : 8.0),
                          child: InkWell(
                            onTap: () {
                              setStateSB(() {
                                type = t;
                                if (t == 'SINGLES') maxPlayersCtrl.text = '2';
                                else if (t == 'DOUBLES') maxPlayersCtrl.text = '4';
                              });
                            },
                            child: Container(
                              padding: EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                color: isSelected ? AppColors.primaryGreen : Colors.white,
                                border: Border.all(color: isSelected ? AppColors.primaryGreen : Colors.grey.shade300),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              alignment: Alignment.center,
                              child: Text(t, style: TextStyle(color: isSelected ? Colors.white : Colors.black, fontWeight: FontWeight.bold, fontSize: 12)),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: maxPlayersCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(labelText: 'Max Players', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8))),
                        ),
                      ),
                      SizedBox(width: 16),
                      Expanded(
                        child: TextFormField(
                          controller: priceCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(labelText: 'Price (P)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8))),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 16),
                  TextFormField(
                    controller: instructionsCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(labelText: 'Instructions (Optional)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8))),
                  ),
                  SizedBox(height: 16),
                  TextFormField(
                    controller: paymentCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(labelText: 'Payment Details (Optional)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8))),
                  ),
                  SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryGreen, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                      onPressed: isSaving ? null : () async {
                        setStateSB(() => isSaving = true);
                        final success = await _apiService.updateOpenPlay(booking['id'], {
                          'openPlayType': type,
                          'openPlayMaxPlayers': int.tryParse(maxPlayersCtrl.text) ?? 4,
                          'openPlayPrice': double.tryParse(priceCtrl.text) ?? 0.0,
                          'openPlayInstructions': instructionsCtrl.text,
                          'openPlayPaymentDetails': paymentCtrl.text,
                        });
                        
                        if (mounted) {
                          setStateSB(() => isSaving = false);
                          if (success) {
                            Navigator.pop(context);
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Updated successfully!'), backgroundColor: AppColors.primaryGreen));
                            _fetchBookings(_userEmail); // Refresh bookings
                            _fetchOpenPlays(); // Refresh open plays
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to update.'), backgroundColor: Colors.red));
                          }
                        }
                      },
                      child: isSaving ? CircularProgressIndicator(color: Colors.white) : Text('Save Changes', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildCourtsTabView() {
    final allCourts = _courtsList.isNotEmpty ? _courtsList : _sampleCourts;
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.only(top: 64, bottom: 100),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'All Courts',
                      style: TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                        color: AppColors.deepTeal,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      '${allCourts.length} Courts Available',
                      style: TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 13,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final int crossAxisCount = constraints.maxWidth > 600 ? 3 : 2;
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: allCourts.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxisCount,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                    childAspectRatio: 0.70,
                  ),
                  itemBuilder: (context, index) {
                    final court = allCourts[index];
                    return _buildCourtGridCard(court);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCourtGridCard(Map<String, dynamic> court) {
    String logoUrl = _extractCourtLogo(court);
    if (logoUrl.isEmpty && court['venueKey'] != null) {
      final matchingVenue = _findVenueForCourt(court);
      if (matchingVenue != null) {
        logoUrl = _extractCourtLogo(matchingVenue);
      }
    }

    String displayPhoto = logoUrl.isNotEmpty 
        ? logoUrl 
        : ((court['image'] != null && court['image'].toString().isNotEmpty) 
            ? court['image'].toString() 
            : '');

    String priceText = '₱${court['price'] ?? 350}/hr';
    String? nightPriceText;
    if (court['variable_prices'] != null && court['variable_prices'] is List && (court['variable_prices'] as List).isNotEmpty) {
      final vp = court['variable_prices'] as List;
      int dayStart = parseHourValue(court['day_start_hour'] ?? court['dayStartHour'] ?? court['day_start'], 6);
      int nightStart = parseHourValue(court['night_start_hour'] ?? court['nightStartHour'] ?? court['night_start'], 18);
      String dayTimeStr = '${dayStart.toString().padLeft(2, '0')}:00';
      String nightTimeStr = '${nightStart.toString().padLeft(2, '0')}:00';

      var dayPriceObj = vp.firstWhere((p) => p['time'] == dayTimeStr, orElse: () => vp.firstWhere((p) => p['time'] == '12:00', orElse: () => null));
      var nightPriceObj = vp.firstWhere((p) => p['time'] == nightTimeStr, orElse: () => vp.firstWhere((p) => p['time'] == '18:00', orElse: () => null));
      if (dayPriceObj != null && nightPriceObj != null) {
        final dayP = dayPriceObj['price'];
        final nightP = nightPriceObj['price'];
        if (dayP != nightP) {
          priceText = 'Day: ₱$dayP/hr';
          nightPriceText = 'Night: ₱$nightP/hr';
        }
      }
    }

    List<dynamic> facilities = court['facilities'] is List ? court['facilities'] : [];

    return Container(
      decoration: BoxDecoration(
        color: AppColors.softWhite,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: AppColors.richBlack.withOpacity(0.04), blurRadius: 6, offset: Offset(0, 3)),
        ],
        border: Border.all(color: Colors.grey.shade200, width: 0.8),
      ),
      clipBehavior: Clip.hardEdge,
      child: InkWell(
        onTap: () {
          final matchingVenue = _findVenueForCourt(court);
          _navigateToBookingScreen(
            venue: matchingVenue,
            initialServiceName: court['name'],
            skipServiceSelection: true,
          );
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 105,
              width: double.infinity,
              child: Stack(
                children: [
                  Container(
                    width: double.infinity,
                    height: 105,
                    decoration: BoxDecoration(
                      color: AppColors.primaryGreen,
                      image: displayPhoto.isNotEmpty
                          ? DecorationImage(
                              image: NetworkImage(displayPhoto),
                              fit: BoxFit.cover,
                              colorFilter: ColorFilter.mode(Colors.black.withOpacity(0.3), BlendMode.darken),
                            )
                          : null,
                    ),
                    child: displayPhoto.isEmpty
                        ? Center(
                            child: CustomPaddleIcon(color: AppColors.softWhite, size: 36),
                          )
                        : null,
                  ),
                  Positioned(
                    top: 6,
                    left: 6,
                    child: Container(
                      padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.5),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.star, color: Colors.amber, size: 10),
                          SizedBox(width: 3),
                          Text(
                            court['rating']?.toString() ?? '4.8',
                            style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (court['is_verified'] == true ||
                      court['isVerified'] == true ||
                      _verifiedCourtIdsCache.contains(court['id']?.toString()) ||
                      _verifiedVenuesCache.contains((court['name'] ?? '').toString().trim().toLowerCase()) ||
                      _verifiedVenuesCache.contains((court['venueName'] ?? court['venue_name'] ?? court['venue'] ?? '').toString().trim().toLowerCase()))
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFF38BDF8).withOpacity(0.6), width: 0.8),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF0284C7).withOpacity(0.35),
                              blurRadius: 4,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(Icons.verified_rounded, color: Color(0xFF38BDF8), size: 10),
                            SizedBox(width: 3),
                            Text(
                              'VERIFIED',
                              style: TextStyle(
                                fontFamily: 'Poppins',
                                color: Colors.white,
                                fontSize: 8.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      court['name'] ?? 'Court',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.richBlack),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(Icons.location_on, size: 11, color: Colors.grey.shade500),
                        SizedBox(width: 2),
                        Expanded(
                          child: Text(
                            court['address'] ?? 'Cayang, Bogo',
                            style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 4),
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.primaryGreen.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        nightPriceText != null ? '$priceText | $nightPriceText' : priceText,
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.deepTeal),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (facilities.isNotEmpty) ...[
                      SizedBox(height: 4),
                      Wrap(
                        spacing: 3,
                        runSpacing: 2,
                        children: facilities.take(2).map<Widget>((f) {
                          return Container(
                            padding: EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: Text(
                              f.toString(),
                              style: TextStyle(fontSize: 8, color: Colors.grey.shade700),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                    Spacer(),
                    SizedBox(
                      width: double.infinity,
                      height: 28,
                      child: ElevatedButton(
                        onPressed: () {
                          final matchingVenue = _findVenueForCourt(court);
                          _navigateToBookingScreen(
                            venue: matchingVenue,
                            initialServiceName: court['name'],
                            skipServiceSelection: true,
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryGreen,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        child: Text('Book Court', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmCancelBooking(int bookingId) async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Cancel Booking'),
        content: Text('Are you sure you want to cancel this booking? This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Keep', style: TextStyle(color: Colors.grey.shade700)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: Text('Cancel Booking', style: TextStyle(color: AppColors.softWhite, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final success = await _apiService.cancelUserBooking(bookingId, _userEmail);
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Booking cancelled successfully'), backgroundColor: Colors.green),
        );
        _fetchBookings(_userEmail);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to cancel booking'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Widget _buildBookingsTabView() {
    return DefaultTabController(
      length: 2,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            SizedBox(height: 6),
            TabBar(
              indicatorColor: AppColors.primaryGreen,
              labelColor: AppColors.primaryGreen,
              unselectedLabelColor: Colors.grey.shade600,
              tabs: [
                Tab(text: 'Upcoming (${_upcomingBookings.length})'),
                Tab(text: 'Past (${_pastBookings.length})'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _buildBookingList(_upcomingBookings, isUpcoming: true),
                  _buildBookingList(_pastBookings, isUpcoming: false),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBookingList(List<dynamic> bookings, {required bool isUpcoming, VoidCallback? onStateChanged}) {
    if (bookings.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.calendar_today, size: 48, color: Colors.grey.shade400),
            SizedBox(height: 16),
            Text(
              isUpcoming ? 'No upcoming bookings' : 'No past bookings',
              style: TextStyle(color: Colors.grey.shade700, fontSize: 15, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: EdgeInsets.all(16),
      itemCount: bookings.length,
      itemBuilder: (context, index) {
        final b = bookings[index];
        String displayDate = b['appointment_date'] ?? '';
        try {
          if (displayDate.isNotEmpty) {
            final parsedUtc = DateTime.parse(displayDate);
            final local = parsedUtc.toLocal();
            displayDate = '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
          }
        } catch (_) {}

        bool isOpenPlay = b['is_open_play'] == true || b['is_open_play'] == 'true' || b['is_open_play'] == 1 || b['is_open_play'] == '1';
        bool isAssume = b['is_assume'] == true || b['is_assume'] == 'true' || b['is_assume'] == 1 || b['is_assume'] == '1';
        bool isOpenChallenge = b['is_open_challenge'] == true || b['is_open_challenge'] == 'true' || b['is_open_challenge'] == 1 || b['is_open_challenge'] == '1';
        String bStatus = (b['status'] ?? '').toString().toLowerCase();

        String tagLabel = isUpcoming ? 'UPCOMING' : 'COMPLETED';
        if (isOpenPlay) tagLabel = 'OPEN PLAY';
        else if (isOpenChallenge) tagLabel = 'CHALLENGE';
        else if (isAssume) tagLabel = 'PASALO';

        return Card(
          elevation: 4,
          margin: EdgeInsets.only(bottom: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          color: Colors.white,
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: isUpcoming ? AppColors.accentLime : Colors.grey.shade200,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        tagLabel,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          color: isUpcoming ? AppColors.richBlack : Colors.grey.shade700,
                        ),
                      ),
                    ),
                    Text(
                      displayDate,
                      style: TextStyle(color: AppColors.primaryGreen, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                SizedBox(height: 12),
                Text(
                  b['service_type'] ?? 'Pickleball Court',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.richBlack),
                ),
                SizedBox(height: 4),
                Text(
                  'Time: ${b['appointment_time'] ?? ''}',
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
                ),
                if (b['court_address'] != null && b['court_address'].toString().isNotEmpty) ...[
                  Text(
                    'Location: ${b['court_address']}',
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                Text(
                  'Amount Paid: ₱${b['total_amount'] ?? b['amount'] ?? '0'}',
                  style: TextStyle(color: Colors.grey.shade800, fontSize: 14, fontWeight: FontWeight.w600),
                ),
                if (b['notes'] != null && b['notes'].toString().isNotEmpty) ...[
                  SizedBox(height: 8),
                  Text(
                    'Details: ${b['notes']}',
                    style: TextStyle(color: Colors.grey.shade800, fontSize: 14, fontStyle: FontStyle.italic),
                  ),
                ],
                SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryGreen,
                          foregroundColor: AppColors.softWhite,
                          padding: EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        onPressed: () => _showBookingDetailDialog(b),
                        child: Text('View Details', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                      ),
                    ),
                    if (b['id'] != null) ...[
                      SizedBox(width: 8),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.accentLime,
                          foregroundColor: AppColors.richBlack,
                          padding: EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => CourtPassScreen(bookingId: b['id'].toString()),
                            ),
                          );
                        },
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(Icons.confirmation_number_outlined, size: 15),
                            SizedBox(width: 4),
                            Text('Pass', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                          ],
                        ),
                      ),
                    ],
                    if (isUpcoming && b['id'] != null) ...[
                      if (!isOpenPlay && !isAssume && !isOpenChallenge && bStatus != 'cancelled' && bStatus != 'completed') ...[
                        SizedBox(width: 8),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.accentLime,
                            foregroundColor: AppColors.richBlack,
                            padding: EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          onPressed: () {
                            _showPostPasaloDialog(b);
                            onStateChanged?.call();
                          },
                          child: Text('Pasalo', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                        ),
                      ],
                      if (isAssume) ...[
                        SizedBox(width: 8),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.accentLime,
                            foregroundColor: AppColors.richBlack,
                            padding: EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          onPressed: () {
                            _showPasaloRequestsDialog(b);
                            onStateChanged?.call();
                          },
                          child: Text('Requests', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                        ),
                      ],
                      SizedBox(width: 8),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red.shade700,
                          side: BorderSide(color: Colors.red.shade300),
                          padding: EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        onPressed: () async {
                          await _confirmCancelBooking(b['id']);
                          onStateChanged?.call();
                        },
                        child: Text('Cancel', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBottomNavigationBar() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.softWhite,
        border: Border(top: BorderSide(color: Colors.grey.shade200, width: 1)),
      ),
      child: BottomNavigationBar(
        currentIndex: _selectedNavIndex,
        onTap: (index) {
          setState(() {
            _selectedNavIndex = index;
          });
        },
        type: BottomNavigationBarType.fixed,
        backgroundColor: AppColors.softWhite,
        selectedItemColor: AppColors.primaryGreen,
        unselectedItemColor: Colors.grey.shade400,
        selectedLabelStyle: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
        unselectedLabelStyle: TextStyle(fontWeight: FontWeight.normal, fontSize: 12),
        elevation: 0,
        items: [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.grid_view_rounded),
            label: 'Courts',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.calendar_month_rounded),
            label: 'Bookings',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person_outline_rounded),
            label: 'Profile',
          ),
        ],
      ),
    );
  }

  Widget _buildMyPasaloRequestsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(
            'My Pasalo Requests',
            style: TextStyle(fontFamily: 'Poppins', fontSize: 22, fontWeight: FontWeight.w600, letterSpacing: -0.5, color: AppColors.deepTeal),
          ),
        ),
        SizedBox(height: 16),
        ListView.separated(
          shrinkWrap: true,
          physics: NeverScrollableScrollPhysics(),
          padding: EdgeInsets.symmetric(horizontal: 24),
          itemCount: _outgoingPasaloRequests.length,
          separatorBuilder: (context, index) => SizedBox(height: 12),
          itemBuilder: (context, index) {
            final req = _outgoingPasaloRequests[index];
            final date = req['preferred_date']?.split('T')[0] ?? '';
            final time = _normalizeTime(req['preferred_time'] ?? '');
            
            return Card(
              elevation: 2,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(req['court_name'] ?? 'Court', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.deepTeal)),
                    SizedBox(height: 4),
                    Text('$date at $time', style: TextStyle(color: Colors.grey.shade600)),
                    Text('Owner: ${req['owner_name']} | Price: P${req['assume_price'] ?? '0'}', style: TextStyle(color: Colors.grey.shade800)),
                    SizedBox(height: 12),
                    Row(
                      children: [
                        Text('Status: ', style: TextStyle(color: Colors.grey.shade700)),
                        Text(
                          req['status'] == 'pending' ? 'Pending Approval' : 
                          (req['status'] == 'accepted' ? 'Accepted - Payment Required' : 
                          (req['status'] == 'payment_sent' ? 'Payment Uploaded - Verifying' : req['status'])),
                          style: TextStyle(
                            fontWeight: FontWeight.bold, 
                            color: req['status'] == 'pending' ? Colors.orange : 
                                   (req['status'] == 'accepted' ? Colors.red : AppColors.primaryGreen)
                          ),
                        ),
                      ],
                    ),
                    if (req['status'] == 'accepted') ...[
                      SizedBox(height: 16),
                      Text('Payment Details:', style: TextStyle(fontWeight: FontWeight.bold)),
                      if (req['gcash_number'] != null && req['gcash_number'].isNotEmpty) Text('GCash: ${req['gcash_number']}'),
                      if (req['bank_account'] != null && req['bank_account'].isNotEmpty) Text('Bank: ${req['bank_account']} (${req['bank_account_name']})'),
                      SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () => _showUploadPaymentDialog(req),
                          style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryGreen, foregroundColor: Colors.white),
                          child: Text('Upload Proof of Payment'),
                        ),
                      ),
                    ]
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  void _showUploadPaymentDialog(dynamic req) {
    String? base64Image;
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) => StatefulBuilder(
        builder: (context, setStateSB) {
          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
            child: SingleChildScrollView(
              padding: EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Upload Payment', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  SizedBox(height: 16),
                  Text('Please send the exact amount and upload a clear screenshot of the receipt.'),
                  SizedBox(height: 16),
                  
                  GestureDetector(
                    onTap: () async {
                      final ImagePicker _picker = ImagePicker();
                      final XFile? image = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 50);
                      if (image != null) {
                        final bytes = await image.readAsBytes();
                        setStateSB(() {
                          base64Image = base64Encode(bytes);
                        });
                      }
                    },
                    child: Container(
                      height: 150,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        border: Border.all(color: Colors.grey.shade300, style: BorderStyle.solid),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: base64Image != null
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Image.memory(base64Decode(base64Image!), fit: BoxFit.cover),
                            )
                          : Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.upload_file, size: 40, color: Colors.grey.shade400),
                                SizedBox(height: 8),
                                Text('Tap to upload receipt', style: TextStyle(color: Colors.grey.shade600)),
                              ],
                            ),
                    ),
                  ),
                  
                  SizedBox(height: 24),
                  if (isSubmitting)
                    Center(child: CircularProgressIndicator())
                  else
                    ElevatedButton(
                      onPressed: () async {
                        if (base64Image == null) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Please upload a proof of payment')));
                          return;
                        }
                        
                        setStateSB(() => isSubmitting = true);
                        final success = await _apiService.uploadPasaloPayment(req['id'].toString(), base64Image!);
                        
                        if (mounted) {
                          if (success) {
                            Navigator.pop(context);
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Receipt uploaded successfully!'), backgroundColor: AppColors.primaryGreen));
                            _fetchOutgoingPasaloRequests();
                          } else {
                            setStateSB(() => isSubmitting = false);
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to upload receipt'), backgroundColor: Colors.red));
                          }
                        }
                      },
                      style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryGreen, foregroundColor: Colors.white, padding: EdgeInsets.symmetric(vertical: 16)),
                      child: Text('Submit Payment', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildPasaloCourtsSection() {
    return ExpansionTile(
      shape: const Border(),
      collapsedShape: const Border(),
      initiallyExpanded: false,
      onExpansionChanged: (expanded) {
        if (expanded && !_pasaloCourtsFetched) {
          _fetchPasaloCourts();
          setState(() { _pasaloCourtsFetched = true; });
        }
      },
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(Icons.swap_horiz, size: 22, color: AppColors.primaryGreen),
              SizedBox(width: 8),
              Text(
            'Pasalo Courts',
            style: TextStyle(fontFamily: 'Poppins', fontSize:  18 , fontWeight: FontWeight.w600, letterSpacing: -0.5, color: AppColors.deepTeal),
          ),
            ],
          ),
          if (_pasaloCourts.isNotEmpty)
            GestureDetector(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => PasaloCourtsScreen(),
                  ),
                );
              },
              child: Text('See All', style: TextStyle(color: AppColors.primaryGreen, fontWeight: FontWeight.bold, fontSize: 14)),
            ),
        ],
      ),
      children: [
        if (!_pasaloCourtsFetched)
          Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator(color: AppColors.accentLime))
        else
        if (_pasaloCourts.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Container(
            padding: EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Row(
              children: [
                CustomPaddleIcon(color: Colors.grey.shade400),
                SizedBox(width: 16),
                Expanded(
                  child: Text(
                    'No pasalo courts available right now.',
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
          )
        else
          SizedBox(
            height: 190,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              scrollDirection: Axis.horizontal,
              itemCount: _pasaloCourts.length,
              separatorBuilder: (context, index) => SizedBox(width: 16),
              itemBuilder: (context, index) {
                final pasalo = _pasaloCourts[index];
                
                final String rawTimeStr = _normalizeTime(pasalo['preferred_time'] ?? '');
                final String timeStr = rawTimeStr.replaceAll(':00', '').replaceAll(' AM', 'AM').replaceAll(' PM', 'PM');
                String month = '';
                String day = '';
                try {
                  final date = DateTime.parse(pasalo['preferred_date']?.split('T')[0] ?? '');
                  const months = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
                  month = months[date.month - 1];
                  day = date.day.toString();
                } catch(e) {
                  month = 'TBA';
                  day = '-';
                }
                
                final content = Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: MediaQuery.of(context).size.width - 48,
                      margin: EdgeInsets.only(top: 6, left: 6, bottom: 6),
                      decoration: BoxDecoration(
                        color: AppColors.softWhite,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(color: AppColors.richBlack.withOpacity(0.08), blurRadius: 10, offset: Offset(0, 4)),
                        ],
                      ),
                      clipBehavior: Clip.hardEdge,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Left side: Date Block
                          Container(
                            width: 72,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [Colors.orange.shade400, Colors.deepOrange],
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(month, style: TextStyle(color: AppColors.softWhite.withOpacity(0.9), fontSize: 13, fontWeight: FontWeight.bold, letterSpacing: 1)),
                                Text(day, style: TextStyle(color: AppColors.softWhite, fontSize: 26, fontWeight: FontWeight.w900, height: 1.1)),
                                SizedBox(height: 8),
                                Container(
                                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: AppColors.richBlack.withOpacity(0.2),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(timeStr, style: TextStyle(color: AppColors.softWhite, fontSize: 9, fontWeight: FontWeight.bold)),
                                ),
                              ],
                            ),
                          ),
                          
                          // Right side: Details
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(pasalo['court_name'] ?? 'Court', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.deepTeal), maxLines: 1, overflow: TextOverflow.ellipsis),
                                            SizedBox(height: 2),
                                            Text('Owner: ${pasalo['current_owner_name'] ?? 'Unknown'}', style: TextStyle(color: AppColors.stoneGray, fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis),
                                            SizedBox(height: 2),
                                            Row(
                                              children: [
                                                Icon(Icons.location_on, size: 10, color: Colors.grey),
                                                SizedBox(width: 4),
                                                Expanded(
                                                  child: Text(
                                                    pasalo['court_address'] != null && pasalo['court_address'].isNotEmpty ? pasalo['court_address'] : 'Address not provided',
                                                    style: TextStyle(color: Colors.grey.shade600, fontSize: 10),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  )
                                                ),
                                              ],
                                            ),
                                            SizedBox(height: 2),
                                            Text('Price: P${pasalo['assume_price'] ?? '0'}', style: TextStyle(color: Colors.orange, fontSize: 13, fontWeight: FontWeight.bold)),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  Spacer(),
                                  SizedBox(
                                    width: double.infinity,
                                    height: 32,
                                    child: ElevatedButton(
                                      onPressed: () {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (context) => PasaloCourtsScreen(),
                                          ),
                                        );
                                      },
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.orange,
                                        foregroundColor: Colors.white,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                                        padding: EdgeInsets.zero,
                                      ),
                                      child: Text('Assume', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
                
                return GestureDetector(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => PasaloCourtsScreen(),
                      ),
                    );
                  },
                  child: content,
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildSportCategoryChip(String catKey, String label) {
    final bool isSelected = _selectedSportCategory == catKey;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontFamily: 'Poppins',
          fontSize: 12,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
          color: isSelected ? AppColors.softWhite : AppColors.richBlack,
        ),
      ),
      selected: isSelected,
      selectedColor: AppColors.primaryGreen,
      backgroundColor: Colors.white,
      elevation: isSelected ? 2 : 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: isSelected ? AppColors.primaryGreen : Colors.grey.shade300),
      ),
      onSelected: (selected) {
        if (selected) {
          setState(() {
            _selectedSportCategory = catKey;
          });
        }
      },
    );
  }

  Widget _buildFeaturedCoachesSection() {
    final filteredCoaches = _coachesList.where((c) {
      if (_searchQuery.trim().isEmpty) return true;
      final q = _searchQuery.trim().toLowerCase();
      return c.fullName.toLowerCase().contains(q) ||
          c.headline.toLowerCase().contains(q) ||
          c.location.toLowerCase().contains(q) ||
          c.preferredVenues.toLowerCase().contains(q) ||
          c.bio.toLowerCase().contains(q);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Featured Coaches',
                style: TextStyle(
                  fontFamily: 'Poppins',
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.5,
                  color: AppColors.deepTeal,
                ),
              ),
              InkWell(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const CoachesDirectoryScreen()),
                  ).then((_) => _fetchCoaches());
                },
                child: Row(
                  children: [
                    Text(
                      'See All ',
                      style: TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: AppColors.richBlack,
                      ),
                    ),
                    Icon(Icons.arrow_forward_ios, size: 12, color: AppColors.richBlack),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (_isLoadingCoaches)
          SizedBox(
            height: 140,
            child: Center(
              child: CircularProgressIndicator(color: AppColors.primaryGreen, strokeWidth: 2.5),
            ),
          )
        else if (filteredCoaches.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.softWhite,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.primaryGreen.withValues(alpha: 0.22)),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.richBlack.withValues(alpha: 0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: AppColors.primaryGreen.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.school_rounded, color: AppColors.primaryGreen, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _searchQuery.isNotEmpty ? 'No coaches match "$_searchQuery"' : 'Are you a Pickleball Coach?',
                          style: const TextStyle(
                            fontFamily: 'Poppins',
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.richBlack,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _searchQuery.isNotEmpty
                              ? 'Browse all available coaches in the directory.'
                              : 'Create your booking page & share your coaching rates.',
                          style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () {
                      if (_searchQuery.isNotEmpty) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const CoachesDirectoryScreen()),
                        );
                      } else {
                        _openCoachPortal();
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryGreen,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      elevation: 0,
                    ),
                    child: Text(
                      _searchQuery.isNotEmpty ? 'Browse' : 'Apply',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          SizedBox(
            height: 226,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              scrollDirection: Axis.horizontal,
              itemCount: filteredCoaches.length,
              separatorBuilder: (_, __) => const SizedBox(width: 16),
              itemBuilder: (context, index) => _buildCoachCard(filteredCoaches[index]),
            ),
          ),
      ],
    );
  }

  Widget _buildCoachCard(CoachModel coach) {
    return Container(
      width: 192,
      decoration: BoxDecoration(
        color: AppColors.softWhite,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.richBlack.withValues(alpha: 0.06),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.hardEdge,
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => CoachBookingScreen(coach: coach)),
          );
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                Container(
                  height: 112,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [AppColors.deepTeal, AppColors.primaryGreen],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: coach.photoUrl.startsWith('http')
                      ? Image.network(
                          coach.photoUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Center(
                            child: Text(
                              coach.fullName.isNotEmpty ? coach.fullName[0].toUpperCase() : 'C',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 34,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        )
                      : Center(
                          child: Text(
                            coach.fullName.isNotEmpty ? coach.fullName[0].toUpperCase() : 'C',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 34,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                ),
                if (coach.isVerified)
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.verified, size: 12, color: Colors.blue),
                          SizedBox(width: 3),
                          Text(
                            'Verified',
                            style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: AppColors.richBlack),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (coach.reviewCount > 0)
                  Positioned(
                    bottom: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.star_rounded, size: 12, color: Color(0xFFF59E0B)),
                          const SizedBox(width: 2),
                          Text(
                            '${coach.avgRating.toStringAsFixed(1)} (${coach.reviewCount})',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: AppColors.richBlack,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (coach.duprRating.isNotEmpty)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.richBlack.withValues(alpha: 0.78),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'DUPR ${coach.duprRating}',
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: AppColors.accentLime,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          coach.fullName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Poppins',
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.richBlack,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          coach.location.isNotEmpty ? coach.location : coach.headline,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'From ₱${coach.lowestRate.toStringAsFixed(0)}/hr',
                          style: const TextStyle(
                            fontFamily: 'Poppins',
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryGreen,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppColors.primaryGreen,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Text(
                            'Book',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVenueCard(Map<String, dynamic> venue, String venueId, bool isFav) {
    final List<dynamic> courts = venue['courts'] ?? [];
    final List<dynamic> sports = venue['sports'] ?? ['Pickleball'];

    String logoUrl = _extractCourtLogo(venue);
    if (logoUrl.isEmpty && courts.isNotEmpty) {
      for (var c in courts) {
        String found = _extractCourtLogo(c);
        if (found.isNotEmpty) {
          logoUrl = found;
          break;
        }
      }
    }

    String displayPhoto = logoUrl.isNotEmpty 
        ? logoUrl 
        : ((venue['image'] != null && venue['image'].toString().isNotEmpty) ? venue['image'].toString() : '');

    return Container(
      width: 200,
      decoration: BoxDecoration(
        color: AppColors.softWhite,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(color: AppColors.richBlack.withOpacity(0.05), blurRadius: 8, offset: Offset(0, 4)),
        ],
      ),
      clipBehavior: Clip.hardEdge,
      child: InkWell(
        onTap: () {
          _navigateToBookingScreen(
            venue: venue,
            initialServiceName: venue['venueName'],
            skipServiceSelection: false,
          );
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Image Header Card with Court Logo Overlay
            SizedBox(
              width: double.infinity,
              height: 115,
              child: Stack(
                children: [
                  Container(
                    width: double.infinity,
                    height: 115,
                    decoration: BoxDecoration(
                      color: AppColors.primaryGreen,
                      image: displayPhoto.isNotEmpty
                          ? DecorationImage(
                              image: NetworkImage(displayPhoto),
                              fit: BoxFit.cover,
                              colorFilter: ColorFilter.mode(Colors.black.withOpacity(0.35), BlendMode.darken),
                            )
                          : null,
                    ),
                  ),
                  if (venue['is_verified'] == true ||
                      venue['isVerified'] == true ||
                      _verifiedVenuesCache.contains((venue['venueName'] ?? '').toString().trim().toLowerCase()) ||
                      _verifiedVenuesCache.contains((venue['venueKey'] ?? '').toString().trim().toLowerCase()) ||
                      courts.any((c) =>
                          c['is_verified'] == true ||
                          c['isVerified'] == true ||
                          _verifiedCourtIdsCache.contains(c['id']?.toString()) ||
                          _verifiedVenuesCache.contains((c['name'] ?? '').toString().trim().toLowerCase())))
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: const Color(0xFF38BDF8).withOpacity(0.6), width: 1.0),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF0284C7).withOpacity(0.35),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(Icons.verified_rounded, color: Color(0xFF38BDF8), size: 13),
                            SizedBox(width: 4),
                            Text(
                              'VERIFIED',
                              style: TextStyle(
                                fontFamily: 'Poppins',
                                color: Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            
            // 3. White Body
            Expanded(
              child: Padding(
                padding: EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      venue['venueName'] ?? 'Venue',
                      style: TextStyle(color: AppColors.richBlack, fontSize: 14, fontWeight: FontWeight.bold),
                      maxLines: 2, overflow: TextOverflow.ellipsis,
                    ),
                    SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Icon(Icons.location_on, size: 12, color: Colors.grey.shade500),
                        SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            venue['address'] ?? 'Cayang, Bogo',
                            style: TextStyle(fontWeight: FontWeight.normal, fontSize: 11, color: Colors.grey.shade700),
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 4),
                    Wrap(
                      spacing: 4,
                      children: sports.map<Widget>((sp) {
                        return Container(
                          padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(4)),
                          child: Text(
                            sp == 'Pickleball' ? '🏓 Pickleball' : '🎾 Tennis',
                            style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: AppColors.deepTeal),
                          ),
                        );
                      }).toList(),
                    ),
                    Spacer(),
                    SizedBox(
                      width: double.infinity,
                      height: 32,
                      child: ElevatedButton(
                        onPressed: () {
                          _navigateToBookingScreen(
                            venue: venue,
                            initialServiceName: venue['venueName'],
                            skipServiceSelection: false,
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryGreen,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          padding: EdgeInsets.zero,
                        ),
                        child: const Text('Book Court', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CloudinaryBannerCarousel extends StatefulWidget {
  final List<Map<String, String>> banners;

  const _CloudinaryBannerCarousel({
    required this.banners,
  });

  @override
  State<_CloudinaryBannerCarousel> createState() => _CloudinaryBannerCarouselState();
}

class _CloudinaryBannerCarouselState extends State<_CloudinaryBannerCarousel> {
  late final PageController _pageController;
  int _currentPage = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _pageController.addListener(() {
      final page = _pageController.page?.round() ?? 0;
      if (page != _currentPage && mounted) {
        setState(() => _currentPage = page);
      }
    });

    if (widget.banners.length > 1) {
      _timer = Timer.periodic(const Duration(seconds: 4), (_) {
        if (!mounted || !_pageController.hasClients) return;
        int nextPage = (_currentPage + 1) % widget.banners.length;
        _pageController.animateToPage(
          nextPage,
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeInOut,
        );
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.banners.isEmpty) return const SizedBox.shrink();

    if (widget.banners.length == 1) {
      final banner = widget.banners.first;
      final String imgUrl = banner['image'] ?? '';
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: AspectRatio(
            aspectRatio: 1024 / 403,
            child: imgUrl.startsWith('assets/')
                ? Image.asset(
                    imgUrl,
                    fit: BoxFit.cover,
                  )
                : Image.network(
                    imgUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Image.asset(
                      'assets/hero_banner.png',
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        color: AppColors.primaryGreen.withOpacity(0.12),
                        child: const Center(
                          child: Icon(Icons.sports_tennis, size: 48, color: AppColors.primaryGreen),
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      );
    }

    return SizedBox(
      height: 165,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          PageView.builder(
            controller: _pageController,
            itemCount: widget.banners.length,
            itemBuilder: (context, index) {
              final banner = widget.banners[index];
              final String itemImg = banner['image'] ?? '';
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: itemImg.startsWith('assets/')
                            ? Image.asset(
                                itemImg,
                                fit: BoxFit.cover,
                              )
                            : Image.network(
                                itemImg,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Image.asset(
                                  'assets/hero_banner.png',
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(
                                    color: AppColors.primaryGreen.withOpacity(0.12),
                                    child: const Center(
                                      child: Icon(Icons.sports_tennis, size: 48, color: AppColors.primaryGreen),
                                    ),
                                  ),
                                ),
                              ),
                      ),
                      // Dark gradient overlay (only if title is present)
                      if ((banner['title'] ?? '').isNotEmpty)
                        Positioned.fill(
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Colors.black.withOpacity(0.05),
                                  Colors.black.withOpacity(0.70),
                                ],
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                              ),
                            ),
                          ),
                        ),
                      // Top Pill Badge
                      if ((banner['badge'] ?? '').isNotEmpty)
                        Positioned(
                          top: 12,
                          left: 14,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.richBlack.withOpacity(0.65),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.white.withOpacity(0.3), width: 0.5),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.stars, color: Colors.amber, size: 12),
                                const SizedBox(width: 4),
                                Text(
                                  banner['badge']!,
                                  style: GoogleFonts.outfit(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      // Bottom Details
                      if ((banner['title'] ?? '').isNotEmpty)
                        Positioned(
                          bottom: 14,
                          left: 16,
                          right: 60,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                banner['title']!,
                                style: GoogleFonts.outfit(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (banner['subtitle'] != null && banner['subtitle']!.isNotEmpty)
                                Text(
                                  banner['subtitle']!,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11,
                                    fontFamily: 'Poppins',
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
          // Page Indicator Dots
          if (widget.banners.length > 1)
            Positioned(
              bottom: 12,
              right: 32,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(widget.banners.length, (idx) {
                  final isActive = idx == _currentPage;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    margin: const EdgeInsets.symmetric(horizontal: 2.5),
                    width: isActive ? 16 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: isActive ? Colors.white : Colors.white.withOpacity(0.4),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  );
                }),
              ),
            ),
        ],
      ),
    );
  }
}

class _NextBookingCarousel extends StatefulWidget {
  final List<dynamic> bookings;
  final Function(dynamic) onView;
  final Function(dynamic) onGetDirection;
  final Function(dynamic) onPasalo;
  final String Function(int) getWeekday;
  final String Function(int) getMonth;

  const _NextBookingCarousel({
    required this.bookings,
    required this.onView,
    required this.onGetDirection,
    required this.onPasalo,
    required this.getWeekday,
    required this.getMonth,
  });

  @override
  State<_NextBookingCarousel> createState() => _NextBookingCarouselState();
}

class _NextBookingCarouselState extends State<_NextBookingCarousel> {
  late final PageController _pageController;
  int _currentPage = 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _pageController.addListener(() {
      final page = _pageController.page?.round() ?? 0;
      if (page != _currentPage) {
        setState(() => _currentPage = page);
      }
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 185,
      child: PageView.builder(
        controller: _pageController,
        itemCount: widget.bookings.length,
        itemBuilder: (context, index) {
          final booking = widget.bookings[index];
          String dateStr = '';

          try {
            if (booking['appointment_date'] != null) {
              final DateTime parsedUtc = DateTime.parse(booking['appointment_date'].toString());
              final DateTime local = parsedUtc.toLocal();
              dateStr = '${widget.getWeekday(local.weekday)}, ${widget.getMonth(local.month)} ${local.day}';
            }
          } catch (_) {}

          final int distance = (index - _currentPage).abs();

          final String rawStatus = (booking['status'] ?? 'confirmed').toString();
          final String displayStatus = rawStatus[0].toUpperCase() + rawStatus.substring(1);

          bool isOpenPlay = booking['is_open_play'] == true || booking['is_open_play'] == 'true' || booking['is_open_play'] == 1 || booking['is_open_play'] == '1';
          bool isAssume = booking['is_assume'] == true || booking['is_assume'] == 'true' || booking['is_assume'] == 1 || booking['is_assume'] == '1';
          bool isOpenChallenge = booking['is_open_challenge'] == true || booking['is_open_challenge'] == 'true' || booking['is_open_challenge'] == 1 || booking['is_open_challenge'] == '1';
          String bStatus = (booking['status'] ?? '').toString().toLowerCase();
          bool showPasalo = !isOpenPlay && !isAssume && !isOpenChallenge && bStatus != 'cancelled' && bStatus != 'completed';

          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
            child: Stack(
              children: [
                // Card body
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(color: AppColors.richBlack.withOpacity(0.06), blurRadius: 10, offset: Offset(0, 4)),
                    ],
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Top row: badge + ID
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: AppColors.accentLime,
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.calendar_today, size: 10, color: AppColors.richBlack),
                                        const SizedBox(width: 4),
                                        Text(isOpenPlay ? 'Open Play' : (isOpenChallenge ? 'Open Challenge' : 'My Booking'), style: const TextStyle(fontFamily: 'Poppins', fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.richBlack)),
                                      ],
                                    ),
                                  ),
                                  Row(
                                    children: [
                                      if (isAssume)
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                          margin: const EdgeInsets.only(right: 6),
                                          decoration: BoxDecoration(
                                            color: AppColors.accentLime,
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: const Text('PASALO POSTED', style: TextStyle(fontFamily: 'Poppins', fontSize: 9, fontWeight: FontWeight.bold, color: AppColors.richBlack)),
                                        ),
                                      if (booking['id'] != null)
                                        Text(
                                          '#${booking['id']}',
                                          style: TextStyle(fontFamily: 'Poppins', fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.primaryGreen),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              // Service name
                              Text(
                                booking['service_type'] ?? 'Court Booking',
                                style: const TextStyle(fontFamily: 'Poppins', fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.richBlack, letterSpacing: -0.3),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                booking['court_address'] ?? '',
                                style: TextStyle(fontFamily: 'Poppins', fontSize: 12, color: Colors.grey.shade600),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 6),
                              // Date & time
                              Row(
                                children: [
                                  const Icon(Icons.event, size: 13, color: AppColors.primaryGreen),
                                  const SizedBox(width: 4),
                                  Text(dateStr, style: const TextStyle(fontFamily: 'Poppins', fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.primaryGreen)),
                                  const SizedBox(width: 12),
                                  Icon(Icons.access_time, size: 13, color: Colors.grey.shade600),
                                  const SizedBox(width: 4),
                                  Text(
                                    booking['appointment_time'] ?? 'N/A',
                                    style: TextStyle(fontFamily: 'Poppins', fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey.shade600),
                                  ),
                                ],
                              ),
                              const Spacer(),
                              // Buttons
                              const SizedBox(height: 10),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.start,
                                children: [
                                  GestureDetector(
                                    onTap: () => widget.onView(booking),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                      decoration: BoxDecoration(
                                        color: AppColors.primaryGreen,
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: const Text('View Details', style: TextStyle(fontFamily: 'Poppins', fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.softWhite)),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  GestureDetector(
                                    onTap: () => widget.onGetDirection(booking),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      decoration: BoxDecoration(
                                        color: Colors.transparent,
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(color: AppColors.richBlack.withOpacity(0.3)),
                                      ),
                                      child: const Text('Directions', style: TextStyle(fontFamily: 'Poppins', fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.richBlack)),
                                    ),
                                  ),
                                  if (showPasalo) ...[
                                    const SizedBox(width: 6),
                                    GestureDetector(
                                      onTap: () => widget.onPasalo(booking),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                        decoration: BoxDecoration(
                                          color: AppColors.accentLime,
                                          borderRadius: BorderRadius.circular(20),
                                        ),
                                        child: const Text('Pasalo', style: TextStyle(fontFamily: 'Poppins', fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.richBlack)),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ), // closes outer Container
              ],
            ),
          );
        },
      ),
    );
  }

}

class _StandaloneBookingsScreen extends StatefulWidget {
  final _DashboardScreenState dashboardState;
  const _StandaloneBookingsScreen({required this.dashboardState});

  @override
  State<_StandaloneBookingsScreen> createState() => _StandaloneBookingsScreenState();
}

class _StandaloneBookingsScreenState extends State<_StandaloneBookingsScreen> {
  @override
  Widget build(BuildContext context) {
    final ds = widget.dashboardState;
    return Scaffold(
      backgroundColor: AppColors.softWhite,
      appBar: AppBar(
        backgroundColor: AppColors.softWhite,
        elevation: 0,
        title: Text('My Bookings', style: TextStyle(color: AppColors.richBlack, fontWeight: FontWeight.bold)),
        iconTheme: IconThemeData(color: AppColors.richBlack),
      ),
      body: DefaultTabController(
        length: 2,
        child: Column(
          children: [
            SizedBox(height: 6),
            TabBar(
              indicatorColor: AppColors.primaryGreen,
              labelColor: AppColors.primaryGreen,
              unselectedLabelColor: Colors.grey.shade600,
              tabs: [
                Tab(text: 'Upcoming (${ds._upcomingBookings.length})'),
                Tab(text: 'Past (${ds._pastBookings.length})'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  RefreshIndicator(
                    color: AppColors.primaryGreen,
                    onRefresh: () async {
                      await ds._fetchBookings(ds._userEmail);
                      if (mounted) setState(() {});
                    },
                    child: ds._buildBookingList(
                      ds._upcomingBookings,
                      isUpcoming: true,
                      onStateChanged: () {
                        if (mounted) setState(() {});
                      },
                    ),
                  ),
                  RefreshIndicator(
                    color: AppColors.primaryGreen,
                    onRefresh: () async {
                      await ds._fetchBookings(ds._userEmail);
                      if (mounted) setState(() {});
                    },
                    child: ds._buildBookingList(
                      ds._pastBookings,
                      isUpcoming: false,
                      onStateChanged: () {
                        if (mounted) setState(() {});
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
