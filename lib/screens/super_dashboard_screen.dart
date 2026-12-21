import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/coach_model.dart';
import '../models/customer_model.dart';
import '../services/api_service.dart';
import '../theme/app_colors.dart';
import 'add_court_screen.dart';
import 'coach_booking_screen.dart';
import 'earnings_screen.dart';
import 'inbox_screen.dart';
import 'login_screen.dart';
import 'notifications_screen.dart';
import 'profile_screen.dart';
import 'court_owner_ledger_screen.dart';
import '../widgets/booking_logs_widget.dart';

class SuperDashboardScreen extends StatefulWidget {
  @override
  _SuperDashboardScreenState createState() => _SuperDashboardScreenState();
}

class _SuperDashboardScreenState extends State<SuperDashboardScreen> {
  final ApiService _apiService = ApiService();
  bool _isLoading = true;

  List<dynamic> _allBookings = [];
  List<dynamic> _allCourts = [];
  List<CustomerModel> _allCustomers = [];
  List<CoachModel> _allCoaches = [];
  String _coachStatusFilter = 'ALL';
  
  // Navigation & Filter States
  String _currentTab = 'calendar'; // 'calendar', 'upcoming', 'courts', 'coaches', 'loyalty', 'ledger', 'audit'
  String _selectedVenueKey = 'ALL'; // 'ALL' or 'VenueName (owner_email)'
  String _selectedStatus = 'ALL';
  String _searchQuery = '';

  final TextEditingController _searchController = TextEditingController();

  // Calendar States
  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay;

  // Disabled Venues / Owners Tracking
  Set<String> _disabledVenues = {};
  Set<String> _disabledOwners = {};

  // Verified Venues / Owners Tracking
  Set<String> _verifiedVenues = {};
  Set<String> _verifiedOwners = {};
  Set<String> _verifiedCourtIds = {};

  // Unread badges
  int _unreadMessageCount = 0;
  int _unreadCount = 0;
  String _userEmail = 'superadmin@system.com';
  String _userName = 'Super Admin';

  void _showReceiptDialog(String imageUrl) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        clipBehavior: Clip.antiAlias,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 500, maxHeight: 600),
          color: Colors.white,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppBar(
                backgroundColor: AppColors.richBlack,
                elevation: 0,
                title: const Text(
                  'Payment Proof Receipt',
                  style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                ),
                leading: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white),
                  onPressed: () => Navigator.pop(ctx),
                ),
                actions: [
                  IconButton(
                    icon: const Icon(Icons.open_in_new, color: Colors.white),
                    tooltip: 'Open in new tab',
                    onPressed: () => launchUrl(Uri.parse(imageUrl), mode: LaunchMode.externalApplication),
                  ),
                ],
              ),
              Flexible(
                child: InteractiveViewer(
                  panEnabled: true,
                  boundaryMargin: const EdgeInsets.all(20),
                  minScale: 0.5,
                  maxScale: 4.0,
                  child: Center(
                    child: Image.network(
                      imageUrl,
                      fit: BoxFit.contain,
                      loadingBuilder: (context, child, progress) {
                        if (progress == null) return child;
                        return const Center(
                          child: Padding(
                            padding: EdgeInsets.all(32.0),
                            child: CircularProgressIndicator(),
                          ),
                        );
                      },
                      errorBuilder: (context, error, stackTrace) => const Center(
                        child: Padding(
                          padding: EdgeInsets.all(32.0),
                          child: Text('Failed to load receipt image'),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _selectedDay = _focusedDay;
    _loadUserData();
    _loadDisabledLists();
    _loadVerifiedLists();
    _loadDashboardData();
  }

  Future<void> _loadUserData() async {
    final prefs = await SharedPreferences.getInstance();
    final userStr = prefs.getString('user');
    if (userStr != null) {
      try {
        final userData = json.decode(userStr);
        setState(() {
          _userName = userData['name'] ?? userData['full_name'] ?? 'Super Admin';
          _userEmail = userData['email'] ?? 'superadmin@system.com';
        });
      } catch (_) {}
    }
  }

  Future<void> _loadDisabledLists() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _disabledVenues = (prefs.getStringList('deactivated_venues') ?? []).map((e) => e.toLowerCase()).toSet();
        _disabledOwners = (prefs.getStringList('deactivated_owners') ?? []).map((e) => e.toLowerCase()).toSet();
      });
    }
  }

  Future<void> _loadVerifiedLists() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _verifiedVenues = (prefs.getStringList('verified_venues') ?? []).map((e) => e.toLowerCase()).toSet();
        _verifiedOwners = (prefs.getStringList('verified_owners') ?? []).map((e) => e.toLowerCase()).toSet();
        _verifiedCourtIds = (prefs.getStringList('verified_court_ids') ?? []).toSet();
      });
    }
  }

  bool _isVenueCurrentlyActive(String venueName, String ownerEmail) {
    String vKey = venueName.trim().toLowerCase();
    String oKey = ownerEmail.trim().toLowerCase();
    if (_disabledVenues.contains(vKey) || (oKey.isNotEmpty && _disabledOwners.contains(oKey))) {
      return false;
    }
    return true;
  }

  bool _isVenueCurrentlyVerified(String venueName, String ownerEmail, dynamic courtId, {String? courtName}) {
    String vKey = venueName.trim().toLowerCase();
    String cKey = (courtName ?? '').trim().toLowerCase();
    String oKey = ownerEmail.trim().toLowerCase();
    String idKey = courtId != null ? courtId.toString() : '';

    if (idKey.isNotEmpty && _verifiedCourtIds.contains(idKey)) return true;
    if (vKey.isNotEmpty && _verifiedVenues.contains(vKey)) return true;
    if (cKey.isNotEmpty && _verifiedVenues.contains(cKey)) return true;
    if (oKey.isNotEmpty && _verifiedOwners.contains(oKey)) return true;
    return false;
  }

  Future<void> _handleToggleVenueActivation(String venueName, String ownerEmail, dynamic courtId, bool currentStatus) async {
    bool nextStatus = !currentStatus;
    bool success = await _apiService.toggleCourtActivation(courtId, venueName, ownerEmail, nextStatus);

    if (success) {
      await _loadDisabledLists();
      setState(() {});

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              nextStatus
                  ? '🟢 $venueName has been ACTIVATED and is visible to users.'
                  : '🔴 $venueName is DEACTIVATED and hidden from users.',
              style: GoogleFonts.outfit(fontWeight: FontWeight.w600),
            ),
            backgroundColor: nextStatus ? AppColors.primaryGreen : Colors.redAccent,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  Future<void> _handleToggleVenueVerification(String venueName, String ownerEmail, dynamic courtId, bool currentStatus, {String? courtName}) async {
    bool nextStatus = !currentStatus;
    bool success = await _apiService.toggleCourtVerification(courtId, venueName, ownerEmail, nextStatus, courtName: courtName);

    if (success) {
      await _loadVerifiedLists();
      setState(() {
        for (var c in _allCourts) {
          String cvName = (c['venue_name'] ?? c['venueName'] ?? '').toString().trim();
          String cName = (c['name'] ?? '').toString().trim();
          String coEmail = (c['owner_email'] ?? c['ownerEmail'] ?? '').toString().trim();
          if (c['id'] == courtId || 
              (venueName.isNotEmpty && cvName.toLowerCase() == venueName.toLowerCase()) ||
              (courtName != null && courtName.isNotEmpty && cName.toLowerCase() == courtName.toLowerCase())) {
            c['is_verified'] = nextStatus;
            c['isVerified'] = nextStatus;
          }
        }
      });

      if (mounted) {
        final label = courtName != null && courtName.isNotEmpty ? courtName : venueName;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              nextStatus
                  ? '✅ $label marked as "VERIFIED" (Badge active on Nearby Venues & Courts).'
                  : 'ℹ️ $label verification removed.',
              style: GoogleFonts.outfit(fontWeight: FontWeight.w600),
            ),
            backgroundColor: nextStatus ? AppColors.primaryGreen : Colors.grey.shade800,
            duration: const Duration(seconds: 3),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _loadDashboardData() async {
    setState(() => _isLoading = true);
    await _loadDisabledLists();
    await _loadVerifiedLists();
    
    // Load cached bookings if available
    final prefs = await SharedPreferences.getInstance();
    final cachedBookingsStr = prefs.getString('super_admin_cached_bookings');
    if (cachedBookingsStr != null) {
      try {
        final cached = json.decode(cachedBookingsStr);
        if (cached is List && cached.isNotEmpty) {
          _allBookings = cached;
          setState(() => _isLoading = false);
        }
      } catch (_) {}
    }

    try {
      final results = await Future.wait([
        _apiService.fetchSuperAdminBookings(),
        _apiService.fetchRawServices(),
        _apiService.fetchAdminCoaches(),
      ]);

      final List fetchedBookings = results[0] as List;
      final List rawServices = results[1] as List;
      final List<CoachModel> fetchedCoaches = results[2] as List<CoachModel>;

      if (fetchedBookings.isNotEmpty) {
        _allBookings = fetchedBookings;
      }

      _allCourts = rawServices;
      _allCoaches = fetchedCoaches;

      if (fetchedBookings.isNotEmpty) {
        try {
          final encodedBookings = json.encode(fetchedBookings);
          if (encodedBookings.length < 1500000) {
            await prefs.setString('super_admin_cached_bookings', encodedBookings);
          }
        } catch (_) {}
      }

      // Fetch member loyalty customers across all registered court owners
      Set<String> ownerEmails = rawServices
          .map((c) => (c['owner_email'] ?? c['ownerEmail'] ?? '').toString().trim())
          .where((e) => e.isNotEmpty)
          .toSet();

      List<CustomerModel> combinedCustomers = [];
      for (var email in ownerEmails) {
        try {
          final custs = await _apiService.fetchOwnerCustomers(email);
          combinedCustomers.addAll(custs);
        } catch (err) {
          print('Error fetching customers for $email: $err');
        }
      }
      _allCustomers = combinedCustomers;
    } catch (e) {
      print('Super Dashboard fetch error: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  // Precise Venue Matching Helper (Differentiates multi-venue court owners)
  bool _isBookingForSelectedVenue(dynamic b) {
    if (_selectedVenueKey == 'ALL') return true;

    String venueName = (b['court_name'] ?? b['venue_name'] ?? b['service_type'] ?? '').toString().trim().toLowerCase();
    String ownerEmail = (b['owner_email'] ?? b['court_owner'] ?? b['owner'] ?? '').toString().trim().toLowerCase();
    String specId = (b['specialist_id'] ?? '').toString().trim();

    String targetVenue = _selectedVenueKey;
    String targetEmail = '';
    if (_selectedVenueKey.contains('(') && _selectedVenueKey.endsWith(')')) {
      int openParen = _selectedVenueKey.lastIndexOf('(');
      targetVenue = _selectedVenueKey.substring(0, openParen).trim().toLowerCase();
      targetEmail = _selectedVenueKey.substring(openParen + 1, _selectedVenueKey.length - 1).trim().toLowerCase();
    } else {
      targetVenue = _selectedVenueKey.trim().toLowerCase();
    }

    String cleanTargetVenue = targetVenue.replaceAll(RegExp(r'\s*\([^)]*\)'), '').split('-')[0].trim();

    // 1. Check against registered courts metadata (_allCourts)
    for (var c in _allCourts) {
      String cId = (c['id'] ?? '').toString().trim();
      String cName = (c['name'] ?? '').toString().trim().toLowerCase();
      String cVenue = (c['venue_name'] ?? c['venue'] ?? '').toString().trim().toLowerCase();
      String cEmail = (c['owner_email'] ?? c['ownerEmail'] ?? '').toString().trim().toLowerCase();
      String cleanCVenue = cVenue.replaceAll(RegExp(r'\s*\([^)]*\)'), '').split('-')[0].trim();

      bool courtMatchesBooking = (specId.isNotEmpty && specId == cId) ||
          (cName.isNotEmpty && (venueName == cName || venueName.contains(cName) || cName.contains(venueName)));

      if (courtMatchesBooking) {
        if (targetEmail.isNotEmpty && cEmail.isNotEmpty && targetEmail == cEmail) return true;
        if (cleanTargetVenue.isNotEmpty && (cVenue == targetVenue || cleanCVenue == cleanTargetVenue || cVenue.contains(cleanTargetVenue) || cleanTargetVenue.contains(cleanCVenue))) return true;
      }
    }

    // 2. Direct email match
    if (targetEmail.isNotEmpty && ownerEmail.isNotEmpty && targetEmail == ownerEmail) {
      return true;
    }

    // 3. Direct venue name match
    if (venueName.isNotEmpty && targetVenue.isNotEmpty) {
      String cleanVenueName = venueName.replaceAll(RegExp(r'\s*\([^)]*\)'), '').split('-')[0].trim();
      if (venueName == targetVenue ||
          cleanVenueName == cleanTargetVenue ||
          venueName.contains(cleanTargetVenue) ||
          cleanTargetVenue.contains(cleanVenueName)) {
        return true;
      }
    }

    return false;
  }

  // Filter Bookings by Selected Venue Dropdown, Status, and Search Query
  List<dynamic> _getFilteredBookings() {
    return _allBookings.where((b) {
      final status = (b['status'] ?? '').toString().toLowerCase().trim();
      final pName = (b['player_name'] ?? b['full_name'] ?? '').toString().toLowerCase().trim();
      if (status == 'cancelled' || status == 'blocked' || status == 'rejected' || status == 'held' || pName == 'temporary hold') return false;

      // Status Filter
      if (_selectedStatus != 'ALL') {
        String bStatus = (b['status'] ?? 'confirmed').toString().toUpperCase();
        if (bStatus != _selectedStatus) return false;
      }

      // Venue Dropdown Filter
      if (!_isBookingForSelectedVenue(b)) return false;

      // Search Query
      if (_searchQuery.trim().isNotEmpty) {
        String query = _searchQuery.toLowerCase().trim();
        String venue = (b['court_name'] ?? b['venue_name'] ?? b['service_type'] ?? '').toString().toLowerCase();
        String owner = (b['owner_email'] ?? b['court_owner'] ?? '').toString().toLowerCase();
        String customer = (b['player_name'] ?? b['full_name'] ?? b['user_email'] ?? '').toString().toLowerCase();
        String id = (b['id'] ?? '').toString().toLowerCase();

        if (!venue.contains(query) && !owner.contains(query) && !customer.contains(query) && !id.contains(query)) {
          return false;
        }
      }

      return true;
    }).toList();
  }

  // Filter Registered Courts for Venues Tab
  List<dynamic> _getFilteredCourts() {
    if (_selectedVenueKey == 'ALL') return _allCourts;
    
    return _allCourts.where((c) {
      String vName = (c['name'] ?? c['venue_name'] ?? '').toString().trim();
      String oEmail = (c['owner_email'] ?? c['ownerEmail'] ?? '').toString().trim();
      String key = '$vName (${oEmail.isNotEmpty ? oEmail : "rodge1109@yahoo.com"})';
      
      if (key == _selectedVenueKey) return true;
      
      if (_selectedVenueKey.contains('(') && _selectedVenueKey.endsWith(')')) {
        int openParen = _selectedVenueKey.lastIndexOf('(');
        String targetVenue = _selectedVenueKey.substring(0, openParen).trim().toLowerCase();
        String targetEmail = _selectedVenueKey.substring(openParen + 1, _selectedVenueKey.length - 1).trim().toLowerCase();
        
        String cleanVName = vName.replaceAll(RegExp(r'\s*\([^)]*\)'), '').split('-')[0].trim().toLowerCase();
        String cleanTargetVenue = targetVenue.replaceAll(RegExp(r'\s*\([^)]*\)'), '').split('-')[0].trim().toLowerCase();

        if (oEmail.isNotEmpty && oEmail.toLowerCase() == targetEmail && cleanVName == cleanTargetVenue) {
          return true;
        }
      }
      return false;
    }).toList();
  }

  // Filter Customers by Selected Venue Dropdown and Search Query
  List<CustomerModel> _getFilteredCustomers() {
    List<CustomerModel> list = List.from(_allCustomers);

    if (_selectedVenueKey != 'ALL') {
      String targetEmail = '';
      if (_selectedVenueKey.contains('(') && _selectedVenueKey.endsWith(')')) {
        int openParen = _selectedVenueKey.lastIndexOf('(');
        targetEmail = _selectedVenueKey.substring(openParen + 1, _selectedVenueKey.length - 1).trim().toLowerCase();
      }
      if (targetEmail.isNotEmpty) {
        list = list.where((c) => c.ownerEmail.trim().toLowerCase() == targetEmail).toList();
      }
    }

    if (_searchQuery.trim().isNotEmpty) {
      String q = _searchQuery.trim().toLowerCase();
      list = list.where((c) =>
        c.fullName.toLowerCase().contains(q) ||
        c.email.toLowerCase().contains(q) ||
        (c.phone != null && c.phone!.toLowerCase().contains(q))
      ).toList();
    }

    return list;
  }

  // Group Bookings into Checkout Sessions for Platform Fee Calculation
  Map<String, double> _calculateFinancials() {
    List<dynamic> filtered = _getFilteredBookings();
    Map<String, Map<String, dynamic>> sessionMap = {};

    for (var b in filtered) {
      String player = (b['player_name'] ?? b['full_name'] ?? 'Player').toString().trim();
      String court = (b['court_name'] ?? b['venue_name'] ?? b['service_type'] ?? 'Court').toString().trim();
      String date = (b['preferred_date'] ?? b['appointment_date'] ?? b['date'] ?? '').toString().trim();
      String createdAt = (b['created_at'] ?? '').toString().trim();
      String createdMinute = createdAt.length >= 16 ? createdAt.substring(0, 16) : createdAt;

      String sessionKey = '${player}_${court}_${date}_$createdMinute';

      if (!sessionMap.containsKey(sessionKey)) {
        sessionMap[sessionKey] = {
          'courtAmount': 0.0,
          'time_list': <String>[],
          'booking_type': b['booking_type'],
          'status': b['status'],
          'player_name': player,
          'payment_method': b['payment_method'] ?? b['payment_type'],
        };
      }

      double slotAmount = 0;
      if (b['total_amount'] != null) {
        slotAmount = (b['total_amount'] is num) ? (b['total_amount'] as num).toDouble() : (double.tryParse(b['total_amount'].toString()) ?? 0);
      } else if (b['amount'] != null) {
        slotAmount = (b['amount'] is num) ? (b['amount'] as num).toDouble() : (double.tryParse(b['amount'].toString()) ?? 0);
      }

      sessionMap[sessionKey]!['courtAmount'] = (sessionMap[sessionKey]!['courtAmount'] as double) + slotAmount;

      String slotTime = (b['preferred_time'] ?? b['appointment_time'] ?? '').toString().trim();
      if (slotTime.isNotEmpty && !(sessionMap[sessionKey]!['time_list'] as List<String>).contains(slotTime)) {
        (sessionMap[sessionKey]!['time_list'] as List<String>).add(slotTime);
      }
    }

    double totalGross = 0;
    double totalAppFee = 0;
    double totalNetOwners = 0;

    for (var session in sessionMap.values) {
      List<String> times = List<String>.from(session['time_list']);
      int hours = times.isNotEmpty ? times.length : 1;

      // ₱15 per 5-hour checkout block rule
      double fee = (hours / 5.0).ceil() * 15.0;
      double courtAmount = (session['courtAmount'] as double);

      final bType = (session['booking_type'] ?? '').toString().toLowerCase().trim();
      final status = (session['status'] ?? '').toString().toLowerCase().trim();
      final pName = (session['player_name'] ?? '').toString().toLowerCase().trim();
      final pMethod = (session['payment_method'] ?? '').toString().toLowerCase().trim();

      bool isOfflineBlock = bType == 'owner_block' ||
          bType == 'offline' ||
          bType == 'walkin' ||
          bType == 'walk-in' ||
          bType == 'maintenance' ||
          bType == 'maintenance_block' ||
          bType == 'block' ||
          bType.contains('offline') ||
          bType.contains('block') ||
          bType.contains('maintenance') ||
          bType.contains('walk') ||
          status == 'blocked' ||
          status == 'maintenance' ||
          status.contains('block') ||
          status.contains('maintenance') ||
          pName.contains('offline') ||
          pName.contains('walk-in') ||
          pName.contains('walkin') ||
          pName.contains('maintenance') ||
          pName.contains('block') ||
          pMethod == 'cash' ||
          pMethod == 'offline';

      if (isOfflineBlock) {
        totalGross += 0.0;
        totalNetOwners += 0.0;
      } else {
        totalGross += courtAmount;
        totalNetOwners += (courtAmount > fee ? courtAmount - fee : courtAmount);
      }
      totalAppFee += fee;
    }

    return {
      'gross': totalGross,
      'appFee': totalAppFee,
      'net': totalNetOwners,
      'sessions': sessionMap.length.toDouble(),
    };
  }

  // Calendar Event Loader
  List<dynamic> _getBookingsForDay(DateTime day) {
    String dayString = DateFormat('yyyy-MM-dd').format(day);
    List<dynamic> filtered = _getFilteredBookings();

    return filtered.where((b) {
      String? dateStr = b['preferred_date'] ?? b['appointment_date'] ?? b['date'];
      if (dateStr == null) return false;
      try {
        String formatted = dateStr.toString().split('T')[0].trim();
        return formatted == dayString;
      } catch (_) {
        return false;
      }
    }).toList();
  }

  DateTime _parseTime(String timeString) {
    if (timeString.isEmpty) return DateTime(2000);
    try {
      int hour = int.parse(timeString.split(':')[0]);
      int minute = int.parse(timeString.split(':')[1].substring(0, 2));
      bool isPM = timeString.toUpperCase().contains('PM');
      
      if (isPM && hour < 12) hour += 12;
      if (!isPM && hour == 12) hour = 0;
      
      return DateTime(2000, 1, 1, hour, minute);
    } catch (_) {
      return DateTime(2000);
    }
  }

  String _formatDateCreated(dynamic dateInput) {
    if (dateInput == null || dateInput.toString().trim().isEmpty) return 'N/A';
    try {
      String raw = dateInput.toString().trim();
      raw = raw.replaceAll(RegExp(r'Z$|[+-]\d{2}:?\d{2}$', caseSensitive: false), '');
      final parsed = DateTime.parse(raw);
      return DateFormat('MMM d, yyyy • h:mm a').format(parsed);
    } catch (_) {
      return dateInput.toString();
    }
  }

  String _toTitleCase(String text) {
    if (text.isEmpty) return text;
    return text.toLowerCase().split(' ').map((word) {
      if (word.isEmpty) return word;
      return word[0].toUpperCase() + word.substring(1);
    }).join(' ');
  }

  // Security PIN Verification State
  bool _isPinVerified = false;
  final TextEditingController _pinController = TextEditingController();
  bool _pinError = false;
  String _pinErrorMessage = '';
  bool _obscurePin = true;


  void _verifyPin() {
    final enteredPin = _pinController.text.trim();
    if (enteredPin == '110911') {
      setState(() {
        _isPinVerified = true;
        _pinError = false;
        _pinErrorMessage = '';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('⚡ Super Admin PIN Verified. Access Granted!'),
          backgroundColor: AppColors.primaryGreen,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    } else {
      setState(() {
        _pinError = true;
        _pinErrorMessage = 'Invalid Security PIN. Access Denied.';
        _pinController.clear();
      });
    }
  }

  Widget _buildPinVerificationScreen() {
    return Scaffold(
      backgroundColor: AppColors.creamWhite,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: AppColors.richBlack),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Super Admin Security Gate',
          style: GoogleFonts.outfit(
            color: AppColors.richBlack,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        centerTitle: true,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.primaryGreen.withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.shield,
                  size: 56,
                  color: AppColors.primaryGreen,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Security PIN Required',
                textAlign: TextAlign.center,
                style: GoogleFonts.outfit(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppColors.richBlack,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Enter the 6-digit Super Admin Security PIN to access management options.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.grey.shade700,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 28),

              // PIN Input Container
              Container(
                width: 300,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: _pinError ? Colors.redAccent : AppColors.primaryGreen.withOpacity(0.4),
                    width: _pinError ? 2 : 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.richBlack.withOpacity(0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: TextField(
                  controller: _pinController,
                  keyboardType: TextInputType.number,
                  obscureText: _obscurePin,
                  maxLength: 6,
                  textAlign: TextAlign.center,
                  autofocus: true,
                  style: GoogleFonts.outfit(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 10,
                    color: AppColors.richBlack,
                  ),
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: '••••••',
                    hintStyle: TextStyle(
                      letterSpacing: 8,
                      color: Colors.grey.shade400,
                      fontSize: 24,
                    ),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePin ? Icons.visibility_off : Icons.visibility,
                        color: Colors.grey.shade600,
                        size: 20,
                      ),
                      onPressed: () {
                        setState(() {
                          _obscurePin = !_obscurePin;
                        });
                      },
                    ),
                  ),
                  onChanged: (val) {
                    if (_pinError) {
                      setState(() {
                        _pinError = false;
                        _pinErrorMessage = '';
                      });
                    }
                    if (val.trim().length == 6) {
                      _verifyPin();
                    }
                  },
                ),
              ),

              if (_pinError) ...[
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.error_outline, color: Colors.redAccent, size: 16),
                    const SizedBox(width: 6),
                    Text(
                      _pinErrorMessage,
                      style: const TextStyle(
                        color: Colors.redAccent,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ],

              const SizedBox(height: 24),

              // Verify Button
              SizedBox(
                width: 300,
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: _verifyPin,
                  icon: const Icon(Icons.lock_open, color: Colors.white, size: 18),
                  label: Text(
                    'Unlock Super Admin',
                    style: GoogleFonts.outfit(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryGreen,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 16),

              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  'Cancel & Go Back',
                  style: TextStyle(
                    color: Colors.grey.shade700,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_isPinVerified) {
      return _buildPinVerificationScreen();
    }

    final financials = _calculateFinancials();
    final double appFeeEarnings = financials['appFee']!;
    final List<dynamic> filteredBookings = _getFilteredBookings();
    final List<dynamic> filteredCourts = _getFilteredCourts();
    final List<CustomerModel> filteredCustomers = _getFilteredCustomers();

    // Prepare Venue Dropdown Items
    Set<String> venueOptions = {'ALL', 'Court 1 (rodge1109@yahoo.com)'};
    for (var c in _allCourts) {
      String rawV = (c['venue_name'] ?? c['venue'] ?? c['name'] ?? 'Court Venue').toString().trim();
      String cleanV = rawV.replaceAll(RegExp(r'\s*\([^)]*\)'), '').trim();
      String vName = cleanV.isNotEmpty ? cleanV : rawV;
      String oEmail = (c['owner_email'] ?? c['ownerEmail'] ?? '').toString().trim();
      venueOptions.add('$vName (${oEmail.isNotEmpty ? oEmail : "rodge1109@yahoo.com"})');
    }

    return Scaffold(
      backgroundColor: Colors.white,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        title: SizedBox(
          height: 32,
          child: Image.asset(
            'assets/logo_small.png',
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
            isAntiAlias: true,
          ),
        ),
        actions: [
          Badge(
            isLabelVisible: _unreadMessageCount > 0,
            label: Text(_unreadMessageCount.toString()),
            offset: const Offset(-8, 8),
            backgroundColor: Colors.redAccent,
            child: IconButton(
              icon: Icon(Icons.chat_bubble_outline, color: AppColors.richBlack, size: 24),
              onPressed: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => InboxScreen()));
              },
            ),
          ),
          Badge(
            isLabelVisible: _unreadCount > 0,
            label: Text(_unreadCount.toString()),
            offset: const Offset(-8, 8),
            child: IconButton(
              icon: Icon(Icons.notifications_outlined, color: AppColors.richBlack),
              onPressed: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => NotificationsScreen()));
              },
            ),
          ),
          IconButton(
            icon: Icon(Icons.person_outline, color: AppColors.richBlack),
            onPressed: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen()));
              _loadUserData();
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _isLoading 
        ? Center(child: CircularProgressIndicator(color: AppColors.richBlack))
        : RefreshIndicator(
            color: AppColors.primaryGreen,
            onRefresh: () => _loadDashboardData(),
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: Column(
                children: [
                  // Top Header & Earnings Card (Identical Layout to Court Owner Dashboard)
                  Padding(
                    padding: EdgeInsets.only(
                      top: MediaQuery.of(context).padding.top + kToolbarHeight + 16.0, 
                      bottom: 12.0
                    ),
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 24),
                      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 20),
                      decoration: BoxDecoration(
                        color: AppColors.primaryGreen.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // User Name & Role Dropdown Row
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          'Hi, ${_toTitleCase(_userName)}',
                                          style: TextStyle(
                                            fontFamily: 'Poppins',
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.richBlack,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                                          decoration: BoxDecoration(
                                            color: AppColors.primaryGreen.withOpacity(0.12),
                                            borderRadius: BorderRadius.circular(14),
                                            border: Border.all(color: AppColors.primaryGreen, width: 1),
                                          ),
                                          child: DropdownButtonHideUnderline(
                                            child: DropdownButton<String>(
                                              value: 'super_admin',
                                              dropdownColor: Colors.white,
                                              icon: Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.primaryGreen, size: 16),
                                              isDense: true,
                                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.primaryGreen, fontFamily: 'Poppins'),
                                              onChanged: (val) async {
                                                if (val == 'signout') {
                                                  final prefs = await SharedPreferences.getInstance();
                                                  await prefs.remove('user');
                                                  if (!mounted) return;
                                                  Navigator.of(context).pushAndRemoveUntil(
                                                    MaterialPageRoute(builder: (context) => LoginScreen()),
                                                    (Route<dynamic> route) => false,
                                                  );
                                                }
                                              },
                                              items: const [
                                                DropdownMenuItem(
                                                  value: 'super_admin',
                                                  child: Row(
                                                    mainAxisSize: MainAxisSize.min,
                                                    children: [
                                                      Icon(Icons.admin_panel_settings_rounded, size: 12, color: AppColors.primaryGreen),
                                                      SizedBox(width: 3),
                                                      Text('Super Admin', style: TextStyle(color: AppColors.primaryGreen, fontSize: 10, fontWeight: FontWeight.bold)),
                                                    ],
                                                  ),
                                                ),
                                                DropdownMenuItem(
                                                  value: 'signout',
                                                  child: Row(
                                                    mainAxisSize: MainAxisSize.min,
                                                    children: [
                                                      Icon(Icons.logout_rounded, size: 12, color: Colors.redAccent),
                                                      SizedBox(width: 3),
                                                      Text('Sign Out', style: TextStyle(color: Colors.redAccent, fontSize: 10, fontWeight: FontWeight.bold)),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Super Admin Dashboard',
                                      style: TextStyle(fontSize: 12, color: Colors.grey.shade700, fontWeight: FontWeight.w500),
                                    ),
                                  ],
                                ),
                              ),
                              // Platform Fee Earnings Counter (Follows Selected Venue)
                              GestureDetector(
                                onTap: () {
                                  String? targetEmail;
                                  String? targetVenue;
                                  if (_selectedVenueKey != 'ALL' && _selectedVenueKey.contains('(') && _selectedVenueKey.endsWith(')')) {
                                    int openParen = _selectedVenueKey.lastIndexOf('(');
                                    String rawTarget = _selectedVenueKey.substring(0, openParen).trim();
                                    targetVenue = rawTarget.replaceAll(RegExp(r'\s*\([^)]*\)'), '').trim();
                                    if (targetVenue.isEmpty) targetVenue = rawTarget;
                                    targetEmail = _selectedVenueKey.substring(openParen + 1, _selectedVenueKey.length - 1).trim();
                                  }
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => EarningsScreen(
                                        ownerEmail: targetEmail,
                                        venueName: targetVenue,
                                      ),
                                    ),
                                  );
                                },
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        Text(
                                          'App Fee Income',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: AppColors.richBlack,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        Icon(Icons.arrow_forward_ios, size: 10, color: AppColors.richBlack),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '₱${appFeeEarnings.toStringAsFixed(2)}',
                                      style: TextStyle(
                                        fontFamily: 'Poppins',
                                        fontSize: 17,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.primaryGreen,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 14),
                          Divider(color: AppColors.primaryGreen.withOpacity(0.15), height: 1),
                          const SizedBox(height: 14),

                          // VENUE SELECTOR DROPDOWN
                          Row(
                            children: [
                              Icon(Icons.storefront_rounded, size: 18, color: AppColors.primaryGreen),
                              const SizedBox(width: 8),
                              Text(
                                'Venue:',
                                style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.richBlack),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: DropdownButtonHideUnderline(
                                    child: DropdownButton<String>(
                                      value: venueOptions.contains(_selectedVenueKey) ? _selectedVenueKey : 'ALL',
                                      isExpanded: true,
                                      icon: Icon(Icons.arrow_drop_down_circle_outlined, color: AppColors.primaryGreen, size: 20),
                                      style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.richBlack),
                                      onChanged: (val) {
                                        if (val != null) {
                                          setState(() {
                                            _selectedVenueKey = val;
                                          });
                                        }
                                      },
                                      items: venueOptions.map((vKey) {
                                        String label = vKey == 'ALL' ? '🌐 ALL VENUES (All Court Owners)' : vKey;
                                        return DropdownMenuItem<String>(
                                          value: vKey,
                                          child: Text(
                                            label,
                                            overflow: TextOverflow.ellipsis,
                                            style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.w600),
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Navigation Tabs Row (Follows Selected Venue)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20.0),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _buildNavButton(
                            icon: Icons.calendar_month, 
                            label: 'Calendar', 
                            isSelected: _currentTab == 'calendar',
                            onTap: () => setState(() => _currentTab = 'calendar'),
                          ),
                          const SizedBox(width: 8),
                          _buildNavButton(
                            icon: Icons.list_alt, 
                            label: 'Bookings (${filteredBookings.length})', 
                            isSelected: _currentTab == 'upcoming',
                            onTap: () => setState(() => _currentTab = 'upcoming'),
                          ),
                          const SizedBox(width: 8),
                          _buildNavButton(
                            icon: Icons.sports_tennis, 
                            label: 'Venues (${filteredCourts.length})', 
                            isSelected: _currentTab == 'courts',
                            onTap: () => setState(() => _currentTab = 'courts'),
                          ),
                          const SizedBox(width: 8),
                          _buildNavButton(
                            icon: Icons.school_rounded,
                            label: () {
                              final pending = _allCoaches.where((c) => c.approvalStatus == 'pending').length;
                              return pending > 0
                                  ? 'Coaches (${_allCoaches.length} • $pending new)'
                                  : 'Coaches (${_allCoaches.length})';
                            }(),
                            isSelected: _currentTab == 'coaches',
                            onTap: () => setState(() => _currentTab = 'coaches'),
                          ),
                          const SizedBox(width: 8),
                          _buildNavButton(
                            icon: Icons.card_membership_rounded, 
                            label: 'Loyalty (${filteredCustomers.length})', 
                            isSelected: _currentTab == 'loyalty',
                            onTap: () => setState(() => _currentTab = 'loyalty'),
                          ),
                          const SizedBox(width: 8),
                          _buildNavButton(
                            icon: Icons.account_balance_wallet_rounded, 
                            label: 'Ledgers', 
                            isSelected: _currentTab == 'ledger',
                            onTap: () => setState(() => _currentTab = 'ledger'),
                          ),
                          const SizedBox(width: 8),
                          _buildNavButton(
                            icon: Icons.receipt_long_rounded, 
                            label: 'Audit Logs', 
                            isSelected: _currentTab == 'audit',
                            onTap: () => setState(() => _currentTab = 'audit'),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),
                  _buildTabContent(filteredBookings, filteredCourts, filteredCustomers),
                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
    );
  }

  Widget _buildNavButton({
    required IconData icon,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primaryGreen : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(16),
          boxShadow: isSelected
              ? [BoxShadow(color: AppColors.primaryGreen.withOpacity(0.3), blurRadius: 8, offset: const Offset(0, 3))]
              : [],
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: isSelected ? AppColors.softWhite : AppColors.richBlack),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected ? AppColors.softWhite : AppColors.richBlack,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabContent(List<dynamic> filteredBookings, List<dynamic> filteredCourts, List<CustomerModel> filteredCustomers) {
    if (_currentTab == 'calendar') {
      return _buildCalendarView();
    } else if (_currentTab == 'upcoming') {
      return _buildUpcomingView(filteredBookings);
    } else if (_currentTab == 'courts') {
      return _buildCourtsView(filteredCourts);
    } else if (_currentTab == 'coaches') {
      return _buildCoachesView();
    } else if (_currentTab == 'ledger') {
      String? targetEmail;
      String? targetVenue;
      if (_selectedVenueKey != 'ALL' && _selectedVenueKey.contains('(') && _selectedVenueKey.endsWith(')')) {
        int openParen = _selectedVenueKey.lastIndexOf('(');
        String rawTarget = _selectedVenueKey.substring(0, openParen).trim();
        targetVenue = rawTarget.replaceAll(RegExp(r'\s*\([^)]*\)'), '').trim();
        if (targetVenue.isEmpty) targetVenue = rawTarget;
        targetEmail = _selectedVenueKey.substring(openParen + 1, _selectedVenueKey.length - 1).trim();
      }
      return CourtOwnerLedgerScreen(
        isSuperAdmin: true,
        embedded: true,
        initialOwnerEmail: targetEmail,
        initialVenueName: targetVenue,
        allCourts: _allCourts,
      );
    } else if (_currentTab == 'audit') {
      String? targetVenue;
      if (_selectedVenueKey != 'ALL' && _selectedVenueKey.contains('(')) {
        int openParen = _selectedVenueKey.lastIndexOf('(');
        String rawTarget = _selectedVenueKey.substring(0, openParen).trim();
        targetVenue = rawTarget.replaceAll(RegExp(r'\s*\([^)]*\)'), '').trim();
        if (targetVenue.isEmpty) targetVenue = rawTarget;
      } else if (_selectedVenueKey != 'ALL') {
        targetVenue = _selectedVenueKey;
      }
      return BookingLogsWidget(
        venueFilter: targetVenue,
      );
    } else {
      return _buildLoyaltyView(filteredCustomers);
    }
  }

  // 📅 CALENDAR VIEW
  Widget _buildCalendarView() {
    final selectedBookings = _selectedDay != null ? _getBookingsForDay(_selectedDay!) : [];
    selectedBookings.sort((a, b) {
      final timeA = _parseTime((a['preferred_time'] ?? a['appointment_time'] ?? '').toString());
      final timeB = _parseTime((b['preferred_time'] ?? b['appointment_time'] ?? '').toString());
      return timeA.compareTo(timeB);
    });
    
    return Column(
      children: [
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 24),
          decoration: BoxDecoration(
            color: AppColors.softWhite,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey.shade300),
          ),
          child: TableCalendar(
            firstDay: DateTime.utc(2020, 10, 16),
            lastDay: DateTime.utc(2030, 3, 14),
            focusedDay: _focusedDay,
            selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
            onDaySelected: (selectedDay, focusedDay) {
              setState(() {
                _selectedDay = selectedDay;
                _focusedDay = focusedDay;
              });
            },
            onPageChanged: (focusedDay) {
              setState(() {
                _focusedDay = focusedDay;
              });
            },
            eventLoader: _getBookingsForDay,
            calendarBuilders: CalendarBuilders(
              markerBuilder: (context, date, events) {
                if (events.isNotEmpty) {
                  return Positioned(
                    bottom: 1,
                    child: Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.primaryGreen.withOpacity(0.12),
                      ),
                      child: Center(
                        child: Text(
                          '${events.length}',
                          style: TextStyle(fontSize: 9, color: AppColors.primaryGreen, fontWeight: FontWeight.bold, height: 1.0),
                        ),
                      ),
                    ),
                  );
                }
                return null;
              },
            ),
            calendarStyle: CalendarStyle(
              selectedDecoration: const BoxDecoration(
                color: Color(0xFFE2F999),
                shape: BoxShape.circle,
              ),
              selectedTextStyle: TextStyle(color: AppColors.richBlack, fontWeight: FontWeight.bold),
              todayDecoration: BoxDecoration(
                color: Colors.grey.shade200,
                shape: BoxShape.circle,
              ),
              todayTextStyle: TextStyle(color: AppColors.richBlack),
              markerDecoration: BoxDecoration(
                color: AppColors.richBlack,
                shape: BoxShape.circle,
              ),
            ),
            headerStyle: const HeaderStyle(
              formatButtonVisible: false,
              titleCentered: true,
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (selectedBookings.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Center(child: Text("No bookings for this date", style: TextStyle(color: Colors.grey.shade600))),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              children: selectedBookings.map((booking) => _buildBookingCard(booking)).toList(),
            ),
          ),
      ],
    );
  }

  // 📋 UPCOMING & ALL BOOKINGS VIEW
  Widget _buildUpcomingView(List<dynamic> filteredBookings) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          // Search Bar
          TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: 'Search player, venue, owner email, ID...',
              hintStyle: GoogleFonts.outfit(fontSize: 13, color: Colors.grey.shade500),
              prefixIcon: Icon(Icons.search, color: AppColors.primaryGreen),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () {
                        setState(() {
                          _searchController.clear();
                          _searchQuery = '';
                        });
                      },
                    )
                  : null,
              contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: Colors.grey.shade300)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: Colors.grey.shade300)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: AppColors.primaryGreen, width: 1.5)),
            ),
            onChanged: (val) => setState(() => _searchQuery = val),
          ),
          const SizedBox(height: 12),

          if (filteredBookings.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Center(child: Text("No bookings found for selected venue", style: TextStyle(color: Colors.grey.shade600))),
            )
          else
            Column(
              children: filteredBookings.map((b) => _buildBookingCard(b)).toList(),
            ),
        ],
      ),
    );
  }

  // 🏟️ COURTS & VENUES VIEW (WITH COURT ACTIVATION TOGGLE)
  Widget _buildCourtsView(List<dynamic> filteredCourts) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.sports_tennis, color: AppColors.primaryGreen, size: 20),
                  const SizedBox(width: 8),
                  Text('Registered Venues', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.richBlack)),
                ],
              ),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.primaryGreen,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${filteredCourts.length} ${filteredCourts.length == 1 ? 'Venue' : 'Venues'}',
                      style: TextStyle(color: AppColors.softWhite, fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () async {
                      String defaultOwner = 'rodge1109@yahoo.com';
                      if (_selectedVenueKey != 'ALL' && _selectedVenueKey.contains('(')) {
                        final match = RegExp(r'\(([^)]+)\)').firstMatch(_selectedVenueKey);
                        if (match != null && match.group(1) != null) {
                          defaultOwner = match.group(1)!;
                        }
                      }
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => AddCourtScreen(userEmail: defaultOwner),
                        ),
                      );
                      _loadDashboardData();
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.richBlack,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.add, size: 14, color: Colors.white),
                          const SizedBox(width: 2),
                          Text(
                            'Add Venue',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        if (filteredCourts.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Center(child: Text("No registered venues found for selection", style: TextStyle(color: Colors.grey.shade600))),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              children: filteredCourts.map((c) {
                String cName = (c['name'] ?? '').toString().trim();
                String vTitle = (c['venue_name'] ?? c['venueName'] ?? '').toString().trim();
                if (vTitle.isEmpty) vTitle = cName;
                String displayName = vTitle.isNotEmpty && vTitle.toLowerCase() != cName.toLowerCase()
                    ? '$vTitle - $cName'
                    : (cName.isNotEmpty ? cName : vTitle);
                String oEmail = (c['owner_email'] ?? c['ownerEmail'] ?? '').toString().trim();
                bool isActive = _isVenueCurrentlyActive(vTitle, oEmail) || _isVenueCurrentlyActive(cName, oEmail);
                dynamic courtId = c['id'];
                bool isVerified = (c['is_verified'] == true || c['is_verified'] == 1 || c['is_verified'] == 'true' ||
                                   c['isVerified'] == true || c['isVerified'] == 1 || c['isVerified'] == 'true') ||
                                  _isVenueCurrentlyVerified(vTitle, oEmail, courtId, courtName: cName);

                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.primaryGreen.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  displayName,
                                  style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.richBlack),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (oEmail.isNotEmpty)
                                  Text(
                                    oEmail,
                                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          // COURT ACTIVATION TOGGLE BUTTON (aligned to match the Verified switch)
                          Padding(
                            padding: const EdgeInsets.only(right: 12.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  isActive ? 'ACTIVATED' : 'DEACTIVATED',
                                  style: GoogleFonts.outfit(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.5,
                                    color: isActive ? AppColors.primaryGreen : Colors.redAccent,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Switch(
                                  value: isActive,
                                  activeColor: AppColors.primaryGreen,
                                  inactiveThumbColor: Colors.grey,
                                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  onChanged: (val) {
                                    _handleToggleVenueActivation(vTitle, oEmail, courtId, isActive);
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      // VERIFIED VENUE TOGGLE OPTION
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: isVerified ? const Color(0xFFE3F2FD) : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.verified_rounded,
                                  size: 20,
                                  color: isVerified ? Colors.blue.shade700 : Colors.grey.shade400,
                                ),
                                const SizedBox(width: 8),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Verified Venue',
                                      style: GoogleFonts.outfit(
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        color: isVerified ? Colors.blue.shade900 : AppColors.richBlack,
                                      ),
                                    ),
                                    Text(
                                      isVerified ? 'Badge visible on Nearby Venues' : 'Hidden from Nearby Venues badge',
                                      style: GoogleFonts.outfit(
                                        fontSize: 11,
                                        color: isVerified ? Colors.blue.shade700 : AppColors.stoneGray,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            Switch(
                              value: isVerified,
                              activeColor: Colors.blue.shade600,
                              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              onChanged: (val) {
                                _handleToggleVenueVerification(vTitle, oEmail, courtId, isVerified, courtName: cName);
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Divider(height: 1, color: AppColors.primaryGreen.withOpacity(0.15)),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.monetization_on_outlined, size: 15, color: Colors.grey.shade700),
                              const SizedBox(width: 6),
                              Text(
                                'App Fee: ₱15 / checkout session',
                                style: TextStyle(fontSize: 12, color: Colors.grey.shade700, fontWeight: FontWeight.w500),
                              ),
                            ],
                          ),
                          InkWell(
                            onTap: () async {
                              Map<String, dynamic> courtData = Map<String, dynamic>.from(c is Map ? c : {});
                              if (courtData['owner_email'] == null && oEmail.isNotEmpty) {
                                courtData['owner_email'] = oEmail;
                              }
                              if ((courtData['court_number'] == null || courtData['court_number'].toString().isEmpty) && courtData['name'] != null) {
                                final match = RegExp(r'(\d+)\s*$').firstMatch(courtData['name'].toString().trim());
                                if (match != null) {
                                  courtData['court_number'] = match.group(1)!;
                                  courtData['courtNumber'] = match.group(1)!;
                                }
                              }
                              await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => AddCourtScreen(
                                    userEmail: oEmail.isNotEmpty ? oEmail : 'rodge1109@yahoo.com',
                                    court: courtData,
                                  ),
                                ),
                              );
                              _loadDashboardData();
                            },
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.tune, size: 14, color: AppColors.primaryGreen),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Edit Details',
                                    style: GoogleFonts.outfit(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.primaryGreen,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
      ],
    );
  }

  // 🎴 DETAILED BOOKING CARD (With Payment Ref No, Date Created, Proof of Payment)
  Widget _buildBookingCard(dynamic booking) {
    String player = (booking['player_name'] ?? booking['full_name'] ?? 'Player').toString().trim();
    String court = (booking['court_name'] ?? booking['venue_name'] ?? booking['service_type'] ?? 'Court').toString().trim();
    String date = (booking['preferred_date'] ?? booking['appointment_date'] ?? 'N/A').toString().split('T')[0];
    String time = (booking['preferred_time'] ?? booking['appointment_time'] ?? 'Full Day').toString();
    String status = (booking['status'] ?? 'confirmed').toString().toUpperCase();
    String paymentMethod = (booking['payment_method'] ?? 'GCASH').toString().toUpperCase();
    String ownerEmail = (booking['owner_email'] ?? booking['court_owner'] ?? '').toString();

    double amount = 0;
    if (booking['total_amount'] != null) {
      amount = (booking['total_amount'] is num) ? (booking['total_amount'] as num).toDouble() : (double.tryParse(booking['total_amount'].toString()) ?? 0);
    }

    String firstNonEmpty(List<dynamic> candidates) {
      for (var c in candidates) {
        if (c != null) {
          String s = c.toString().trim();
          if (s.isNotEmpty && s != 'null') {
            return s;
          }
        }
      }
      return '';
    }

    String payRef = '';
    String receiptUrl = '';
    String proof = (booking['proof_of_payment'] ?? '').toString().trim();
    final urlMatch = RegExp(r'https?://[^\s|]+').firstMatch(proof);
    if (urlMatch != null) {
      receiptUrl = urlMatch.group(0)!;
    }

    String rawRef = firstNonEmpty([
      booking['payment_reference'],
      booking['ref_no'],
      booking['payment_ref'],
      booking['agent_code'],
    ]);
    if (rawRef.isEmpty && proof.isNotEmpty) {
      rawRef = proof.replaceAll(RegExp(r'https?://[^\s|]+'), '').replaceAll('|', '').trim();
    }
    payRef = rawRef.replaceAll(RegExp(r'^REF:\s*', caseSensitive: false), '').trim();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.softWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(color: AppColors.richBlack.withOpacity(0.04), blurRadius: 10, offset: const Offset(0, 4))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  court,
                  style: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w800, fontSize: 17, letterSpacing: -0.5),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: status == 'COMPLETED'
                      ? Colors.blue.shade700
                      : (status == 'CANCELLED' ? Colors.red.shade700 : AppColors.primaryGreen),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  status,
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.softWhite),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          Row(
            children: [
              Icon(Icons.person, size: 16, color: Colors.grey.shade700),
              const SizedBox(width: 8),
              Text(
                player,
                style: TextStyle(color: AppColors.richBlack, fontWeight: FontWeight.w600, fontSize: 13),
              ),
            ],
          ),
          const SizedBox(height: 6),

          Row(
            children: [
              Icon(Icons.access_time, size: 16, color: Colors.grey.shade700),
              const SizedBox(width: 8),
              Text(
                '$date at $time',
                style: TextStyle(color: Colors.grey.shade800, fontSize: 13),
              ),
            ],
          ),
          const SizedBox(height: 6),

          if (booking['id'] != null) ...[
            Row(
              children: [
                Icon(Icons.receipt, size: 16, color: Colors.grey.shade700),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Ref #: ${booking['id']}',
                    style: TextStyle(color: Colors.grey.shade800, fontSize: 13),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
          ],

          if (booking['created_at'] != null && booking['created_at'].toString().trim().isNotEmpty) ...[
            Row(
              children: [
                Icon(Icons.calendar_today_outlined, size: 16, color: Colors.grey.shade700),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Date Created: ${_formatDateCreated(booking['created_at'])}',
                    style: TextStyle(color: Colors.grey.shade800, fontSize: 13),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
          ],

          if ((payRef.isNotEmpty && !payRef.startsWith('data:')) || receiptUrl.isNotEmpty) ...[
            Row(
              children: [
                Icon(Icons.payment, size: 16, color: Colors.grey.shade700),
                const SizedBox(width: 8),
                if (payRef.isNotEmpty && !payRef.startsWith('data:'))
                  Expanded(
                    child: Text(
                      'Payment Ref: $payRef',
                      style: TextStyle(color: Colors.grey.shade800, fontSize: 13, fontWeight: FontWeight.w600),
                      overflow: TextOverflow.ellipsis,
                    ),
                  )
                else
                  const Spacer(),
                if (receiptUrl.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () => _showReceiptDialog(receiptUrl),
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFF6366F1).withOpacity(0.12),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFF6366F1).withOpacity(0.4)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          Icon(Icons.receipt_long_rounded, size: 13, color: Color(0xFF6366F1)),
                          SizedBox(width: 4),
                          Text(
                            'View Receipt',
                            style: TextStyle(
                              color: Color(0xFF6366F1),
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
          ],

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Amount: ₱${amount.toStringAsFixed(2)} ($paymentMethod)',
                style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.primaryGreen, fontSize: 14),
              ),
              if (ownerEmail.isNotEmpty)
                Text(
                  ownerEmail,
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // 👑 MEMBER LOYALTY & CUSTOMERS VIEW
  Widget _buildLoyaltyView(List<CustomerModel> filteredCustomers) {
    int totalCount = filteredCustomers.length;
    int vipCount = filteredCustomers.where((c) => c.isMember).length;
    int freeCount = filteredCustomers.where((c) => c.stampCount >= 9).length;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Stat Summary Cards Row
          Row(
            children: [
              Expanded(
                child: _buildLoyaltyStatCard(
                  title: 'Total Customers',
                  count: totalCount.toString(),
                  icon: Icons.people_outline,
                  color: Colors.grey.shade100,
                  textColor: AppColors.richBlack,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildLoyaltyStatCard(
                  title: 'VIP Members',
                  count: vipCount.toString(),
                  icon: Icons.verified_user_outlined,
                  color: Colors.lightBlue.shade50,
                  textColor: Colors.lightBlue.shade900,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildLoyaltyStatCard(
                  title: 'Ready for Free 10th',
                  count: freeCount.toString(),
                  icon: Icons.card_giftcard_outlined,
                  color: Colors.orange.shade50,
                  textColor: Colors.deepOrange.shade900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Search Input Bar
          TextField(
            controller: _searchController,
            onChanged: (val) => setState(() => _searchQuery = val),
            decoration: InputDecoration(
              hintText: 'Search customer name or email...',
              hintStyle: GoogleFonts.outfit(fontSize: 13, color: Colors.grey.shade500),
              prefixIcon: Icon(Icons.search, size: 20, color: AppColors.primaryGreen),
              filled: true,
              fillColor: Colors.grey.shade50,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: Colors.grey.shade300),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: Colors.grey.shade300),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: AppColors.primaryGreen),
              ),
            ),
          ),
          const SizedBox(height: 16),

          if (filteredCustomers.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 40),
              alignment: Alignment.center,
              child: Column(
                children: [
                  Icon(Icons.people_outline, size: 48, color: Colors.grey.shade400),
                  const SizedBox(height: 12),
                  Text(
                    'No customer loyalty records found for this venue.',
                    style: GoogleFonts.outfit(fontSize: 14, color: Colors.grey.shade600, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: filteredCustomers.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final c = filteredCustomers[index];
                String initial = c.fullName.isNotEmpty ? c.fullName[0].toUpperCase() : 'C';

                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.grey.shade200),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.03),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 20,
                            backgroundColor: AppColors.primaryGreen.withOpacity(0.12),
                            child: Text(
                              initial,
                              style: GoogleFonts.outfit(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primaryGreen,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        c.fullName,
                                        style: GoogleFonts.outfit(
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                          color: AppColors.richBlack,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: c.isMember ? Colors.amber.shade100 : Colors.grey.shade100,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: c.isMember ? Colors.amber.shade600 : Colors.grey.shade300),
                                      ),
                                      child: Text(
                                        c.isMember ? '👑 VIP Member' : 'Regular',
                                        style: GoogleFonts.outfit(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: c.isMember ? Colors.amber.shade900 : Colors.grey.shade700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  c.email,
                                  style: GoogleFonts.outfit(fontSize: 12, color: Colors.grey.shade600),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Divider(height: 1),
                      const SizedBox(height: 10),

                      // Stamp Counter Progress
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.stars_rounded, size: 16, color: AppColors.primaryGreen),
                              const SizedBox(width: 6),
                              Text(
                                'Loyalty Stamps: ${c.stampCount} / 10',
                                style: GoogleFonts.outfit(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.richBlack,
                                ),
                              ),
                            ],
                          ),
                          Text(
                            'Bookings: ${c.totalCompletedBookings}',
                            style: GoogleFonts.outfit(fontSize: 11, color: Colors.grey.shade600),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: (c.stampCount / 10.0).clamp(0.0, 1.0),
                          backgroundColor: Colors.grey.shade200,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            c.stampCount >= 9 ? Colors.orangeAccent : AppColors.primaryGreen,
                          ),
                          minHeight: 6,
                        ),
                      ),
                      const SizedBox(height: 10),

                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              'Owner: ${c.ownerEmail}',
                              style: GoogleFonts.outfit(fontSize: 11, color: Colors.grey.shade500),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          InkWell(
                            onTap: () async {
                              bool nextMember = !c.isMember;
                              bool success = await _apiService.addOrUpdateCustomer(
                                ownerEmail: c.ownerEmail,
                                fullName: c.fullName,
                                email: c.email,
                                phone: c.phone,
                                isMember: nextMember,
                              );
                              if (success) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(nextMember ? 'Granted VIP Status to ${c.fullName}' : 'Revoked VIP Status for ${c.fullName}'),
                                    backgroundColor: nextMember ? AppColors.primaryGreen : Colors.grey.shade700,
                                  ),
                                );
                                _loadDashboardData();
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppColors.primaryGreen.withOpacity(0.08),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AppColors.primaryGreen.withOpacity(0.3)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(c.isMember ? Icons.star_border : Icons.star, size: 12, color: AppColors.primaryGreen),
                                  const SizedBox(width: 4),
                                  Text(
                                    c.isMember ? 'Demote Regular' : 'Make VIP',
                                    style: GoogleFonts.outfit(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.primaryGreen),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildLoyaltyStatCard({
    required String title,
    required String count,
    required IconData icon,
    required Color color,
    required Color textColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: textColor.withOpacity(0.15)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 20, color: textColor),
          const SizedBox(height: 6),
          Text(
            count,
            style: GoogleFonts.outfit(fontSize: 17, fontWeight: FontWeight.bold, color: textColor),
          ),
          const SizedBox(height: 2),
          Text(
            title,
            style: GoogleFonts.outfit(fontSize: 10, fontWeight: FontWeight.w600, color: textColor.withOpacity(0.85)),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  // 🎓 COACHES MANAGEMENT VIEW (Approve / Reject / Customize Service Fee / Verify / Active)
  Future<void> _handleCoachReview(
    CoachModel coach, {
    String? approvalStatus,
    double? serviceFee,
    bool? isVerified,
    bool? active,
    String? successMessage,
  }) async {
    final res = await _apiService.reviewCoachAdmin(
      coach.id,
      approvalStatus: approvalStatus,
      serviceFee: serviceFee,
      isVerified: isVerified,
      active: active,
    );
    if (!mounted) return;
    if (res['success'] == true) {
      final updatedList = await _apiService.fetchAdminCoaches();
      if (mounted) {
        setState(() => _allCoaches = updatedList);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              successMessage ?? 'Coach updated successfully.',
              style: GoogleFonts.outfit(fontWeight: FontWeight.w600),
            ),
            backgroundColor: AppColors.primaryGreen,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res['message']?.toString() ?? 'Failed to update coach.',
            style: GoogleFonts.outfit(fontWeight: FontWeight.w600),
          ),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _showEditCoachFeeDialog(CoachModel coach) async {
    final feeCtrl = TextEditingController(
      text: coach.serviceFee == coach.serviceFee.roundToDouble()
          ? coach.serviceFee.toInt().toString()
          : coach.serviceFee.toStringAsFixed(2),
    );
    final newFee = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          'Customize Service Fee',
          style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Set the PickleBook platform fee per coaching booking for ${coach.fullName}. Default is ₱50.00.',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700, height: 1.4),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: feeCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              autofocus: true,
              decoration: InputDecoration(
                prefixText: '₱ ',
                labelText: 'Service Fee (PHP)',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [0, 25, 50, 75, 100].map((preset) {
                return ActionChip(
                  label: Text('₱$preset', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  onPressed: () => feeCtrl.text = preset.toString(),
                );
              }).toList(),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryGreen,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () {
              final parsed = double.tryParse(feeCtrl.text.trim());
              if (parsed == null || parsed < 0) return;
              Navigator.pop(ctx, parsed);
            },
            child: const Text('Save Fee'),
          ),
        ],
      ),
    );
    feeCtrl.dispose();
    if (newFee != null) {
      await _handleCoachReview(
        coach,
        serviceFee: newFee,
        successMessage: 'Updated ${coach.fullName} service fee to ₱${newFee.toStringAsFixed(2)}',
      );
    }
  }

  Widget _buildCoachesView() {
    final pendingCount = _allCoaches.where((c) => c.approvalStatus == 'pending').length;
    final approvedCount = _allCoaches.where((c) => c.approvalStatus == 'approved').length;
    final totalFees = _allCoaches.fold<double>(0.0, (sum, c) => sum + c.totalFeeEarned);

    final filtered = _allCoaches.where((c) {
      if (_coachStatusFilter != 'ALL' && c.approvalStatus != _coachStatusFilter) {
        return false;
      }
      return true;
    }).toList();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _buildLoyaltyStatCard(
                  title: 'Pending Review',
                  count: pendingCount.toString(),
                  icon: Icons.hourglass_top_rounded,
                  color: Colors.orange.withOpacity(0.1),
                  textColor: Colors.orange.shade800,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildLoyaltyStatCard(
                  title: 'Approved Coaches',
                  count: approvedCount.toString(),
                  icon: Icons.verified_user_rounded,
                  color: AppColors.primaryGreen.withOpacity(0.1),
                  textColor: AppColors.primaryGreen,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildLoyaltyStatCard(
                  title: 'Coach Fee Income',
                  count: '₱${totalFees.toStringAsFixed(0)}',
                  icon: Icons.payments_rounded,
                  color: Colors.blue.withOpacity(0.08),
                  textColor: Colors.blue.shade800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final item in const [
                  ('ALL', 'All'),
                  ('pending', 'Pending'),
                  ('approved', 'Approved'),
                  ('rejected', 'Rejected'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(item.$2),
                      selected: _coachStatusFilter == item.$1,
                      selectedColor: AppColors.primaryGreen,
                      labelStyle: TextStyle(
                        color: _coachStatusFilter == item.$1 ? Colors.white : AppColors.richBlack,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                      onSelected: (_) => setState(() => _coachStatusFilter = item.$1),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (filtered.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Column(
                children: [
                  Icon(Icons.school_outlined, size: 40, color: Colors.grey.shade400),
                  const SizedBox(height: 8),
                  Text(
                    'No coach applications in this filter.',
                    style: GoogleFonts.outfit(color: Colors.grey.shade600, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: filtered.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final coach = filtered[index];
                final statusColor = coach.approvalStatus == 'approved'
                    ? AppColors.primaryGreen
                    : (coach.approvalStatus == 'rejected' ? Colors.redAccent : Colors.orange.shade800);

                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: coach.approvalStatus == 'pending'
                          ? Colors.orange.withOpacity(0.45)
                          : Colors.grey.shade200,
                      width: coach.approvalStatus == 'pending' ? 1.5 : 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.03),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            radius: 24,
                            backgroundColor: AppColors.primaryGreen.withOpacity(0.12),
                            backgroundImage: coach.photoUrl.isNotEmpty ? NetworkImage(coach.photoUrl) : null,
                            child: coach.photoUrl.isEmpty
                                ? Text(
                                    coach.fullName.isNotEmpty ? coach.fullName[0].toUpperCase() : 'C',
                                    style: GoogleFonts.outfit(
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.primaryGreen,
                                      fontSize: 18,
                                    ),
                                  )
                                : null,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        coach.fullName,
                                        style: GoogleFonts.outfit(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                          color: AppColors.richBlack,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (coach.isVerified) ...[
                                      const SizedBox(width: 4),
                                      const Icon(Icons.verified, size: 16, color: Colors.blue),
                                    ],
                                  ],
                                ),
                                Text(
                                  coach.ownerEmail,
                                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                                ),
                                const SizedBox(height: 4),
                                GestureDetector(
                                  onTap: () {
                                    Clipboard.setData(ClipboardData(text: coach.shareUrl));
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('Copied ${coach.shareUrl}'),
                                        duration: const Duration(seconds: 2),
                                      ),
                                    );
                                  },
                                  child: Row(
                                    children: [
                                      Icon(Icons.link, size: 13, color: AppColors.primaryGreen),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          'picklebook-ph.com/coaches/${coach.slug}',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: AppColors.primaryGreen,
                                            fontWeight: FontWeight.w600,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: statusColor.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              coach.approvalStatus.toUpperCase(),
                              style: GoogleFonts.outfit(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: statusColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (coach.location.isNotEmpty || coach.headline.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          [
                            if (coach.headline.isNotEmpty) coach.headline,
                            if (coach.location.isNotEmpty) coach.location,
                            if (coach.duprRating.isNotEmpty) 'DUPR ${coach.duprRating}',
                          ].join(' • '),
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                        ),
                      ],
                      if (coach.sessionOptions.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: coach.sessionOptions.map((opt) {
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${opt.name}: ₱${opt.price.toStringAsFixed(0)}',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppColors.primaryGreen.withOpacity(0.06),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Platform Service Fee',
                                  style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
                                ),
                                Text(
                                  '₱${coach.serviceFee.toStringAsFixed(2)} / booking',
                                  style: GoogleFonts.outfit(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.primaryGreen,
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              '${coach.totalBookings} bookings • ₱${coach.totalFeeEarned.toStringAsFixed(0)} fees',
                              style: TextStyle(fontSize: 11, color: Colors.grey.shade700, fontWeight: FontWeight.w600),
                            ),
                            TextButton.icon(
                              onPressed: () => _showEditCoachFeeDialog(coach),
                              icon: const Icon(Icons.edit, size: 14),
                              label: const Text('Fee', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.primaryGreen,
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (coach.approvalStatus != 'approved')
                            ElevatedButton.icon(
                              onPressed: () => _handleCoachReview(
                                coach,
                                approvalStatus: 'approved',
                                active: true,
                                successMessage: '✅ Approved ${coach.fullName}! Their coach page is now live.',
                              ),
                              icon: const Icon(Icons.check_circle_outline, size: 16),
                              label: const Text('Approve', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primaryGreen,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          if (coach.approvalStatus != 'rejected')
                            OutlinedButton.icon(
                              onPressed: () => _handleCoachReview(
                                coach,
                                approvalStatus: 'rejected',
                                successMessage: 'Rejected ${coach.fullName}.',
                              ),
                              icon: const Icon(Icons.cancel_outlined, size: 16),
                              label: const Text('Reject', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.redAccent,
                                side: const BorderSide(color: Colors.redAccent),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          OutlinedButton.icon(
                            onPressed: () => _handleCoachReview(
                              coach,
                              isVerified: !coach.isVerified,
                              successMessage: coach.isVerified
                                  ? 'Removed Verified badge for ${coach.fullName}.'
                                  : 'Verified ${coach.fullName}.',
                            ),
                            icon: Icon(
                              coach.isVerified ? Icons.verified : Icons.verified_outlined,
                              size: 16,
                            ),
                            label: Text(
                              coach.isVerified ? 'Verified' : 'Verify',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: coach.isVerified ? Colors.blue : Colors.grey.shade700,
                              side: BorderSide(color: coach.isVerified ? Colors.blue : Colors.grey.shade400),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _handleCoachReview(
                              coach,
                              active: !coach.active,
                              successMessage: coach.active
                                  ? 'Hidden ${coach.fullName} from public directory.'
                                  : 'Activated ${coach.fullName} in public directory.',
                            ),
                            icon: Icon(
                              coach.active ? Icons.visibility : Icons.visibility_off,
                              size: 16,
                            ),
                            label: Text(
                              coach.active ? 'Active' : 'Hidden',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: coach.active ? AppColors.primaryGreen : Colors.grey.shade700,
                              side: BorderSide(color: coach.active ? AppColors.primaryGreen : Colors.grey.shade400),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => CoachBookingScreen(coach: coach),
                                ),
                              );
                            },
                            icon: const Icon(Icons.open_in_new, size: 15),
                            label: const Text('Preview', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.richBlack,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
