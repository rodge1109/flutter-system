import 'package:flutter_project/theme/app_colors.dart';
import 'package:intl/intl.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../widgets/pickleball_icon.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/api_service.dart';
import 'dashboard_screen.dart';
import 'profile_screen.dart';
import 'notifications_screen.dart';
import 'inbox_screen.dart';
import 'manage_court_schedule_screen.dart';
import 'add_court_screen.dart';
import 'earnings_screen.dart';
import 'manage_customers_screen.dart';
import 'ai_promo_screen.dart';
import 'super_dashboard_screen.dart';
import 'login_screen.dart';
import 'court_owner_ledger_screen.dart';
import '../widgets/booking_logs_widget.dart';
import 'court_pass_screen.dart';

class OwnerDashboardScreen extends StatefulWidget {
  @override
  _OwnerDashboardScreenState createState() => _OwnerDashboardScreenState();
}

class _OwnerDashboardScreenState extends State<OwnerDashboardScreen> {
  DateTime _parseDateStandard(dynamic dateRaw) {
    if (dateRaw == null) return DateTime.now();
    String s = dateRaw.toString().trim();
    if (s.isEmpty) return DateTime.now();
    try {
      String clean = s.replaceAll(RegExp(r'Z$|[+-]\d{2}:?\d{2}$'), '');
      return DateTime.parse(clean);
    } catch (_) {
      try {
        return DateTime.parse(s);
      } catch (_) {
        return DateTime.now();
      }
    }
  }

  bool _isTemporaryHoldBooking(dynamic b) {
    if (b is! Map) return false;
    final status = (b['status'] ?? '').toString().trim().toLowerCase();
    final name = (b['full_name'] ?? b['player_name'] ?? '').toString().trim().toLowerCase();
    return status == 'held' || name == 'temporary hold';
  }

  String _formatDateCreated(dynamic rawCreatedAt) {
    if (rawCreatedAt == null || rawCreatedAt.toString().trim().isEmpty) return '';
    try {
      DateTime dt = _parseDateStandard(rawCreatedAt);
      return DateFormat('MMM dd, yyyy h:mm a').format(dt);
    } catch (_) {
      return rawCreatedAt.toString();
    }
  }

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

  final ApiService _apiService = ApiService();
  String _userName = 'Owner';
  String _userEmail = '';
  
  bool _isLoading = true;
  String _currentTab = 'calendar'; // 'calendar', 'upcoming', 'courts'
  int _unreadCount = 0;
  
  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay = DateTime.now();
  
  // Mocks for now until backend is fully wired
  List<dynamic> _allBookings = [];
  List<dynamic> _myCourts = [];
  int _unreadMessageCount = 0;
  Timer? _notificationTimer;
  int _lastNotificationId = 0;
  
  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  @override
  void dispose() {
    _notificationTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadUserData() async {
    final prefs = await SharedPreferences.getInstance();
    final userStr = prefs.getString('user');
    if (userStr != null) {
      final userObj = json.decode(userStr);
      final email = userObj['email'] ?? '';
      _userName = userObj['full_name'] ?? 'Owner';
      _userEmail = email;

      // 1. Instant Cache Load (Stale-While-Revalidate)
      final cachedBookingsStr = prefs.getString('owner_cached_bookings_$email');
      final cachedCourtsStr = prefs.getString('owner_cached_courts_$email');
      final cachedUnreadNotifs = prefs.getInt('owner_cached_unread_notifs_$email') ?? 0;
      final cachedUnreadMsgs = prefs.getInt('owner_cached_unread_msgs_$email') ?? 0;

      List<dynamic> cachedBookings = [];
      List<dynamic> cachedCourts = [];

      if (cachedBookingsStr != null) {
        try {
          cachedBookings = (json.decode(cachedBookingsStr) as List)
              .where((b) => !_isTemporaryHoldBooking(b))
              .toList();
        } catch (_) {}
      }
      if (cachedCourtsStr != null) {
        try {
          cachedCourts = json.decode(cachedCourtsStr);
        } catch (_) {}
      }

      final hasCache = cachedBookings.isNotEmpty || cachedCourts.isNotEmpty;

      setState(() {
        if (hasCache) {
          _allBookings = cachedBookings;
          _myCourts = cachedCourts;
          _unreadCount = cachedUnreadNotifs;
          _unreadMessageCount = cachedUnreadMsgs;
          _isLoading = false;
        }
      });

      // 2. Fetch Fresh Data in Parallel
      _refreshDashboardData(showLoadingIfNoCache: !hasCache);
      _startNotificationListener();
    } else {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _refreshDashboardData({bool showLoadingIfNoCache = false}) async {
    if (_userEmail.isEmpty) return;

    if (_allBookings.isEmpty && _myCourts.isEmpty && showLoadingIfNoCache) {
      setState(() => _isLoading = true);
    }

    try {
      final results = await Future.wait([
        _apiService.fetchOwnerBookingsAPI(_userEmail),
        _apiService.fetchOwnerCourts(_userEmail),
        _apiService.fetchNotifications(_userEmail),
        _apiService.fetchUnreadMessagesCount(_userEmail),
      ]);

      if (!mounted) return;

      final freshBookings = (results[0] as List<dynamic>)
          .where((b) => !_isTemporaryHoldBooking(b))
          .toList();
      final freshCourts = results[1] as List<dynamic>;
      final notifications = results[2] as List<dynamic>;
      final unreadMsgs = results[3] as int;

      final unreadNotifs = notifications.where((n) => n['is_read'] != true).length;
      if (notifications.isNotEmpty && _lastNotificationId == 0) {
        _lastNotificationId = notifications.first['id'] ?? 0;
      }

      setState(() {
        if (freshBookings.isNotEmpty || _allBookings.isEmpty) {
          _allBookings = freshBookings;
        }
        if (freshCourts.isNotEmpty || _myCourts.isEmpty) {
          _myCourts = freshCourts;
        }
        _unreadCount = unreadNotifs;
        _unreadMessageCount = unreadMsgs;
        _isLoading = false;
      });

      // Save to SharedPreferences for next fast launch (safe against web localStorage quota limits)
      try {
        final prefs = await SharedPreferences.getInstance();
        if (freshCourts.isNotEmpty) {
          await prefs.setString('owner_cached_courts_$_userEmail', json.encode(freshCourts));
        }
        await prefs.setInt('owner_cached_unread_notifs_$_userEmail', unreadNotifs);
        await prefs.setInt('owner_cached_unread_msgs_$_userEmail', unreadMsgs);
        if (freshBookings.isNotEmpty) {
          final encodedBookings = json.encode(freshBookings);
          if (encodedBookings.length < 1500000) {
            await prefs.setString('owner_cached_bookings_$_userEmail', encodedBookings);
          }
        }
      } catch (cacheErr) {
        debugPrint('Owner dashboard cache write skipped: $cacheErr');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _startNotificationListener() {
    _notificationTimer?.cancel();
    _notificationTimer = Timer.periodic(const Duration(minutes: 10), (_) {
      _checkNewOwnerNotifications();
    });
  }


  Future<void> _checkNewOwnerNotifications() async {
    if (_userEmail.isEmpty) return;
    final notifications = await _apiService.fetchNotifications(_userEmail);
    if (!mounted) return;

    int unread = notifications.where((n) => n['is_read'] != true).length;
    
    if (notifications.isNotEmpty) {
      final latest = notifications.first;
      int latestId = latest['id'] ?? 0;

      if (_lastNotificationId != 0 && latestId > _lastNotificationId && latest['is_read'] != true) {
        _showNewBookingBanner(
          title: latest['title'] ?? '🎾 New Court Booking!',
          message: latest['message'] ?? 'A new court booking has been completed.',
        );
        _fetchOwnerBookings(_userEmail);
      }
      _lastNotificationId = latestId;
    }

    setState(() {
      _unreadCount = unread;
    });
  }

  void _showNewBookingBanner({required String title, required String message}) {
    if (!mounted) return;

    final overlay = Overlay.of(context);
    late OverlayEntry entry;

    entry = OverlayEntry(
      builder: (context) => Positioned(
        top: MediaQuery.of(context).padding.top + 10,
        left: 16,
        right: 16,
        child: Material(
          color: Colors.transparent,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: -100, end: 0),
            duration: const Duration(milliseconds: 400),
            curve: Curves.easeOutBack,
            builder: (context, value, child) {
              return Transform.translate(
                offset: Offset(0, value),
                child: child,
              );
            },
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.primaryGreen,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.richBlack.withOpacity(0.3),
                    blurRadius: 16,
                    offset: const Offset(0, 8),
                  ),
                ],
                border: Border.all(color: AppColors.accentLime, width: 1.5),
              ),
              child: InkWell(
                onTap: () {
                  entry.remove();
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => NotificationsScreen()),
                  ).then((_) => _loadUserData());
                },
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.primaryGreen,
                        shape: BoxShape.circle,
                      ),
                      child: const PickleballIcon(size: 24, color: AppColors.softWhite, holeColor: AppColors.primaryGreen),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(color: AppColors.softWhite, fontWeight: FontWeight.bold, fontSize: 15),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            message,
                            style: TextStyle(color: AppColors.softWhite.withOpacity(0.70), fontSize: 13),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.arrow_forward_ios, color: AppColors.softWhite.withOpacity(0.54), size: 14),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    overlay.insert(entry);

    Future.delayed(const Duration(seconds: 5), () {
      if (entry.mounted) {
        entry.remove();
      }
    });
  }

  Future<void> _fetchUnreadNotifications(String email) async {
    final notifications = await _apiService.fetchNotifications(email);
    int unread = notifications.where((n) => n['is_read'] != true).length;
    if (notifications.isNotEmpty && _lastNotificationId == 0) {
      _lastNotificationId = notifications.first['id'] ?? 0;
    }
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

  Future<void> _fetchOwnerBookings(String email) async {
    final bookings = (await _apiService.fetchOwnerBookingsAPI(email))
        .where((b) => !_isTemporaryHoldBooking(b))
        .toList();
    setState(() {
      _allBookings = bookings;
      _isLoading = false;
    });
  }

  Future<void> _fetchCourts(String email) async {
    final courts = await _apiService.fetchOwnerCourts(email);
    setState(() {
      _myCourts = courts;
    });
  }

  List<dynamic> _getBookingsForDay(DateTime day) {
    return _allBookings.where((b) {
      final rawDate = b['appointment_date'] ?? b['preferred_date'] ?? b['date'];
      if (rawDate == null) return false;
      try {
        DateTime localDate = _parseDateStandard(rawDate);
        return isSameDay(localDate, day);
      } catch (_) {
        return false;
      }
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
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
            offset: Offset(-8, 8),
            backgroundColor: Colors.redAccent,
            child: IconButton(
              icon: Icon(Icons.chat_bubble_outline, color: AppColors.richBlack, size: 24),
              onPressed: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => InboxScreen()));
                _fetchUnreadMessages(_userEmail);
              },
            ),
          ),
          Badge(
            isLabelVisible: _unreadCount > 0,
            label: Text(_unreadCount.toString()),
            offset: Offset(-8, 8),
            child: IconButton(
              icon: Icon(Icons.notifications_outlined, color: AppColors.richBlack),
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => NotificationsScreen()),
                );
                _fetchUnreadNotifications(_userEmail);
              },
            ),
          ),
          IconButton(
            icon: Icon(Icons.person_outline, color: AppColors.richBlack),
            onPressed: () async {
              final updated = await Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => ProfileScreen()),
              );
              if (updated == true) {
                _loadUserData();
              }
            },
          ),
          SizedBox(width: 8),
        ],
      ),
      body: _isLoading 
        ? Center(child: CircularProgressIndicator(color: AppColors.richBlack))
        : RefreshIndicator(
            color: AppColors.primaryGreen,
            onRefresh: () => _refreshDashboardData(),
            child: Column(
              children: [
                Padding(
                  padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top + kToolbarHeight + 16.0, bottom: 12.0),
                  child: GestureDetector(
                    onTap: () {
                      String venueName = '';
                      if (_myCourts.isNotEmpty) {
                        final first = _myCourts.first;
                        if (first is Map) {
                          venueName = (first['venue_name'] ?? first['name'] ?? '').toString();
                        }
                      }
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => EarningsScreen(
                            ownerEmail: _userEmail.isNotEmpty ? _userEmail : null,
                            venueName: venueName.isNotEmpty ? venueName : null,
                          ),
                        ),
                      );
                    },
                    child: Container(
                      margin: EdgeInsets.symmetric(horizontal: 24),
                      padding: EdgeInsets.symmetric(vertical: 20, horizontal: 24),
                      decoration: BoxDecoration(
                        color: AppColors.primaryGreen.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Hi, ${_toTitleCase(_userName)}',
                                  style: TextStyle(
                                    fontFamily: 'Poppins',
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.richBlack,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                SizedBox(height: 5),
                                Container(
                                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                                  decoration: BoxDecoration(
                                    color: AppColors.primaryGreen.withOpacity(0.12),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: AppColors.primaryGreen, width: 1),
                                  ),
                                  child: DropdownButtonHideUnderline(
                                    child: DropdownButton<String>(
                                      value: 'court_owner',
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
                                        } else if (val == 'player') {
                                          if (Navigator.canPop(context)) {
                                            Navigator.pop(context);
                                          } else {
                                            Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => DashboardScreen()));
                                          }
                                        } else if (val == 'admin') {
                                          Navigator.push(context, MaterialPageRoute(builder: (_) => SuperDashboardScreen()));
                                        }
                                      },
                                      items: [
                                        DropdownMenuItem(
                                          value: 'player',
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.person, size: 12, color: AppColors.primaryGreen),
                                              SizedBox(width: 3),
                                              Text('Player', style: TextStyle(color: AppColors.richBlack, fontSize: 10, fontWeight: FontWeight.bold)),
                                            ],
                                          ),
                                        ),
                                        DropdownMenuItem(
                                          value: 'court_owner',
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.storefront_rounded, size: 12, color: AppColors.primaryGreen),
                                              SizedBox(width: 3),
                                              Text('Court Owner', style: TextStyle(color: AppColors.primaryGreen, fontSize: 10, fontWeight: FontWeight.bold)),
                                            ],
                                          ),
                                        ),
                                        DropdownMenuItem(
                                          value: 'admin',
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.admin_panel_settings_rounded, size: 12, color: AppColors.primaryGreen),
                                              SizedBox(width: 3),
                                              Text('Admin', style: TextStyle(color: AppColors.richBlack, fontSize: 10, fontWeight: FontWeight.bold)),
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
                          ),
                          InkWell(
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => EarningsScreen(ownerEmail: _userEmail),
                                ),
                              );
                            },
                            borderRadius: BorderRadius.circular(8),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      Text(
                                        'Earnings this Month',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: AppColors.richBlack,
                                        ),
                                      ),
                                      SizedBox(width: 4),
                                      Icon(Icons.arrow_forward_ios, size: 10, color: AppColors.richBlack),
                                    ],
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    '₱${_calculateMonthlyEarnings()}',
                                    style: TextStyle(
                                      fontFamily: 'Poppins',
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.primaryGreen,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    physics: AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.only(bottom: 32),
                    child: Column(
                      children: [

                        const SizedBox(height: 8),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16.0),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: _buildNavButton(
                                      icon: Icons.calendar_month,
                                      label: 'Calendar',
                                      isSelected: _currentTab == 'calendar',
                                      onTap: () => setState(() => _currentTab = 'calendar'),
                                    ),
                                  ),
                                  Expanded(
                                    child: _buildNavButton(
                                      icon: Icons.list_alt,
                                      label: 'Upcoming (${_allBookings.length})',
                                      isSelected: _currentTab == 'upcoming',
                                      onTap: () => setState(() => _currentTab = 'upcoming'),
                                    ),
                                  ),
                                  Expanded(
                                    child: _buildNavButton(
                                      icon: Icons.sports_tennis,
                                      label: _myCourts.isNotEmpty ? 'Courts (${_myCourts.length})' : 'Courts',
                                      isSelected: _currentTab == 'courts',
                                      onTap: () => setState(() => _currentTab = 'courts'),
                                    ),
                                  ),
                                  Expanded(
                                    child: _buildNavButton(
                                      icon: Icons.account_balance_wallet_rounded,
                                      label: 'Ledger',
                                      isSelected: _currentTab == 'ledger',
                                      onTap: () => setState(() => _currentTab = 'ledger'),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  Expanded(
                                    child: _buildNavButton(
                                      icon: Icons.badge_outlined,
                                      label: 'Loyalty',
                                      onTap: () {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (context) => ManageCustomersScreen(ownerEmail: _userEmail),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                  Expanded(
                                    child: _buildNavButton(
                                      icon: Icons.auto_awesome,
                                      label: 'AI Promo',
                                      onTap: () {
                                        final todayStr = DateTime.now().toString().substring(0, 10);
                                        final todayBookings = _allBookings.where((b) =>
                                          b['appointment_date'] != null &&
                                          b['appointment_date'].toString().startsWith(todayStr)
                                        ).toList();

                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (context) => AiPromoScreen(
                                              venueName: _myCourts.isNotEmpty ? (_myCourts.first['venue_name'] ?? _myCourts.first['name'] ?? 'Aminova Court') : 'Aminova Court',
                                              courts: _myCourts,
                                              todayBookings: todayBookings,
                                              ownerEmail: _userEmail,
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                  Expanded(
                                    child: _buildNavButton(
                                      icon: Icons.receipt_long_rounded,
                                      label: 'Audit Logs',
                                      isSelected: _currentTab == 'audit',
                                      onTap: () => setState(() => _currentTab = 'audit'),
                                    ),
                                  ),
                                  const Expanded(
                                    child: SizedBox(),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        _buildTabContent(),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
    );
  }

  Widget _buildTabContent() {
    if (_currentTab == 'calendar') {
      return _buildCalendarView();
    } else if (_currentTab == 'upcoming') {
      return _buildUpcomingView();
    } else if (_currentTab == 'courts') {
      return _buildCourtsView();
    } else if (_currentTab == 'audit') {
      String venueName = '';
      if (_myCourts.isNotEmpty) {
        final first = _myCourts.first;
        if (first is Map) {
          venueName = (first['venue_name'] ?? first['name'] ?? '').toString();
        }
      }
      return BookingLogsWidget(
        venueFilter: venueName.isNotEmpty ? venueName : null,
        ownerEmailFilter: _userEmail.isNotEmpty ? _userEmail : null,
      );
    } else {
      String venueName = '';
      if (_myCourts.isNotEmpty) {
        final first = _myCourts.first;
        if (first is Map) {
          venueName = (first['venue_name'] ?? first['name'] ?? '').toString();
        }
      }
      return CourtOwnerLedgerScreen(
        isSuperAdmin: false,
        embedded: true,
        initialOwnerEmail: _userEmail,
        initialVenueName: venueName,
      );
    }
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
    } catch (e) {
      return DateTime(2000);
    }
  }

  String _toTitleCase(String text) {
    if (text.isEmpty) return text;
    return text.toLowerCase().split(' ').map((word) {
      if (word.isEmpty) return word;
      return word[0].toUpperCase() + word.substring(1);
    }).join(' ');
  }

  String _calculateMonthlyEarnings() {
    final now = DateTime.now();
    int targetYear = _focusedDay.year;
    int targetMonth = _focusedDay.month;

    Map<String, Map<String, dynamic>> sessionMap = {};

    for (var b in _allBookings) {
      final status = (b['status'] ?? '').toString().toLowerCase().trim();
      if (status == 'cancelled' || status == 'rejected') continue;

      final rawDate = b['appointment_date'] ?? b['preferred_date'] ?? b['date'];
      if (rawDate == null) continue;

      DateTime date;
      try {
        date = _parseDateStandard(rawDate);
      } catch (_) {
        continue;
      }

      if (date.year != targetYear || date.month != targetMonth) continue;

      String player = (b['player_name'] ?? b['full_name'] ?? 'Player').toString().trim();
      String court = (b['court_name'] ?? b['venue_name'] ?? b['service_type'] ?? 'Court').toString().trim();
      String createdAt = (b['created_at'] ?? '').toString().trim();
      String createdMinute = createdAt.length >= 16 ? createdAt.substring(0, 16) : createdAt;
      String sessionKey = '${player}_${court}_${date.year}-${date.month}-${date.day}_$createdMinute';

      if (!sessionMap.containsKey(sessionKey)) {
        sessionMap[sessionKey] = {
          'courtAmount': 0.0,
          'time_list': <String>[],
          'status': b['status'],
          'payment_method': b['payment_method'],
          'booking_type': b['booking_type'],
          'player_name': player,
        };
      }

      double slotAmount = 0.0;
      if (b['total_amount'] != null) {
        slotAmount = (b['total_amount'] is num)
            ? (b['total_amount'] as num).toDouble()
            : (double.tryParse(b['total_amount'].toString()) ?? 0.0);
      } else if (b['amount'] != null) {
        slotAmount = (b['amount'] is num)
            ? (b['amount'] as num).toDouble()
            : (double.tryParse(b['amount'].toString()) ?? 0.0);
      }

      sessionMap[sessionKey]!['courtAmount'] = (sessionMap[sessionKey]!['courtAmount'] as double) + slotAmount;

      String slotTime = (b['preferred_time'] ?? b['appointment_time'] ?? '').toString().trim();
      if (slotTime.isNotEmpty && !(sessionMap[sessionKey]!['time_list'] as List<String>).contains(slotTime)) {
        (sessionMap[sessionKey]!['time_list'] as List<String>).add(slotTime);
      }
    }

    double totalNet = 0.0;
    for (var session in sessionMap.values) {
      final bType = (session['booking_type'] ?? '').toString().toLowerCase().trim();
      final status = (session['status'] ?? '').toString().toLowerCase().trim();
      final pName = (session['player_name'] ?? '').toString().toLowerCase().trim();
      final pMethod = (session['payment_method'] ?? '').toString().toLowerCase().trim();

      bool isOfflineBlock = status == 'blocked' ||
          status.contains('block') ||
          status.contains('maintenance') ||
          bType == 'owner_block' ||
          bType.contains('offline') ||
          bType.contains('block') ||
          bType.contains('maintenance') ||
          bType.contains('walk') ||
          pName.contains('offline') ||
          pName.contains('maintenance') ||
          pName.contains('block') ||
          pMethod == 'cash' ||
          pMethod == 'offline';

      if (isOfflineBlock) continue;

      List<String> times = List<String>.from(session['time_list']);
      int hours = times.isNotEmpty ? times.length : 1;
      double fee = (hours / 5.0).ceil() * 15.0;
      double courtAmount = session['courtAmount'] as double;

      double net = courtAmount > fee ? courtAmount - fee : courtAmount;
      totalNet += net;
    }

    // Fallback: if zero in target month but current month has earnings, show current month
    if (totalNet == 0.0 && targetMonth != now.month) {
      double nowNet = 0.0;
      Map<String, Map<String, dynamic>> nowSessionMap = {};
      for (var b in _allBookings) {
        final status = (b['status'] ?? '').toString().toLowerCase().trim();
        if (status == 'cancelled' || status == 'rejected') continue;
        final rawDate = b['appointment_date'] ?? b['preferred_date'] ?? b['date'];
        if (rawDate == null) continue;
        DateTime date;
        try { date = _parseDateStandard(rawDate); } catch (_) { continue; }
        if (date.year != now.year || date.month != now.month) continue;
        String player = (b['player_name'] ?? b['full_name'] ?? 'Player').toString().trim();
        String court = (b['court_name'] ?? b['venue_name'] ?? b['service_type'] ?? 'Court').toString().trim();
        String createdAt = (b['created_at'] ?? '').toString().trim();
        String createdMinute = createdAt.length >= 16 ? createdAt.substring(0, 16) : createdAt;
        String sessionKey = '${player}_${court}_${date.year}-${date.month}-${date.day}_$createdMinute';
        if (!nowSessionMap.containsKey(sessionKey)) {
          nowSessionMap[sessionKey] = {
            'courtAmount': 0.0,
            'time_list': <String>[],
            'status': b['status'],
            'payment_method': b['payment_method'],
            'booking_type': b['booking_type'],
            'player_name': player,
          };
        }
        double slotAmount = 0.0;
        if (b['total_amount'] != null) {
          slotAmount = (b['total_amount'] is num) ? (b['total_amount'] as num).toDouble() : (double.tryParse(b['total_amount'].toString()) ?? 0.0);
        } else if (b['amount'] != null) {
          slotAmount = (b['amount'] is num) ? (b['amount'] as num).toDouble() : (double.tryParse(b['amount'].toString()) ?? 0.0);
        }
        nowSessionMap[sessionKey]!['courtAmount'] = (nowSessionMap[sessionKey]!['courtAmount'] as double) + slotAmount;
        String slotTime = (b['preferred_time'] ?? b['appointment_time'] ?? '').toString().trim();
        if (slotTime.isNotEmpty && !(nowSessionMap[sessionKey]!['time_list'] as List<String>).contains(slotTime)) {
          nowSessionMap[sessionKey]!['time_list'].add(slotTime);
        }
      }
      for (var s in nowSessionMap.values) {
        final status = (s['status'] ?? '').toString().toLowerCase().trim();
        final pMethod = (s['payment_method'] ?? '').toString().toLowerCase().trim();
        if (status == 'blocked' || pMethod == 'cash' || pMethod == 'offline') continue;
        List<String> times = List<String>.from(s['time_list']);
        int hours = times.isNotEmpty ? times.length : 1;
        double fee = (hours / 5.0).ceil() * 15.0;
        double courtAmount = s['courtAmount'] as double;
        nowNet += (courtAmount > fee ? courtAmount - fee : courtAmount);
      }
      if (nowNet > 0.0) return nowNet.toStringAsFixed(2);
    }

    return totalNet.toStringAsFixed(2);
  }

  Widget _buildCalendarView() {
    final selectedBookings = _selectedDay != null ? _getBookingsForDay(_selectedDay!) : [];
    selectedBookings.sort((a, b) {
      final timeA = _parseTime(a['appointment_time']?.toString() ?? '');
      final timeB = _parseTime(b['appointment_time']?.toString() ?? '');
      return timeA.compareTo(timeB);
    });
    
    return Column(
      children: [
        Container(
          margin: EdgeInsets.symmetric(horizontal: 24),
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
                        color: AppColors.primaryGreen.withOpacity(0.08),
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
              selectedDecoration: BoxDecoration(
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
            headerStyle: HeaderStyle(
              formatButtonVisible: false,
              titleCentered: true,
            ),
          ),
        ),
        SizedBox(height: 16),
        if (selectedBookings.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: Text("No bookings for this date", style: TextStyle(color: Colors.grey))),
          )
        else
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              children: selectedBookings.map((booking) => _buildBookingCard(booking)).toList(),
            ),
          ),
      ],
    );
  }

  Widget _buildUpcomingView() {
    final now = DateTime.now();
    final upcomingBookings = _allBookings.where((b) {
      if (b['appointment_date'] == null || b['appointment_time'] == null) return false;
      if (b['status'] == 'cancelled') return false;
      
      try {
        String dateString = b['appointment_date'].toString().substring(0, 10);
        
        String timeString = b['appointment_time'].toString().trim();
        int hour = int.parse(timeString.split(':')[0]);
        int minute = int.parse(timeString.split(':')[1].substring(0, 2));
        bool isPM = timeString.toUpperCase().contains('PM');
        
        if (isPM && hour < 12) hour += 12;
        if (!isPM && hour == 12) hour = 0;
        
        String hourStr = hour.toString().padLeft(2, '0');
        String minStr = minute.toString().padLeft(2, '0');
        
        final dt = DateTime.parse('$dateString $hourStr:$minStr:00');
        b['parsed_dt'] = dt;
        
        return dt.isAfter(now);
      } catch (e) {
        print('Error parsing date for upcoming view: $e');
        return false;
      }
    }).toList();
    
    upcomingBookings.sort((a, b) {
      DateTime dtA = a['parsed_dt'] ?? DateTime(2000);
      DateTime dtB = b['parsed_dt'] ?? DateTime(2000);
      int dateCmp = dtA.compareTo(dtB);
      if (dateCmp != 0) return dateCmp;
      
      String courtA = (a['service_type'] ?? '').toString();
      String courtB = (b['service_type'] ?? '').toString();
      return courtA.compareTo(courtB);
    });
    
    if (upcomingBookings.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: Text("No upcoming bookings", style: TextStyle(color: Colors.grey))),
      );
    }
    
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: upcomingBookings.map((booking) => _buildBookingCard(booking)).toList(),
      ),
    );
  }

  Widget _buildCourtsView() {
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.sports_tennis, color: AppColors.primaryGreen, size: 20),
                  SizedBox(width: 8),
                  Text('Total Registered Courts', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.richBlack)),
                ],
              ),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primaryGreen,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${_myCourts.length} ${_myCourts.length == 1 ? 'Court' : 'Courts'}',
                  style: TextStyle(color: AppColors.softWhite, fontWeight: FontWeight.bold, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          child: ElevatedButton.icon(
            onPressed: () async {
              final result = await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => AddCourtScreen(userEmail: _userEmail)),
              );
              if (result == true) {
                _fetchCourts(_userEmail);
              }
            },
            icon: Icon(Icons.add, color: AppColors.softWhite),
            label: Text('Add New Court', style: TextStyle(color: AppColors.softWhite, fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryGreen,
              padding: EdgeInsets.symmetric(vertical: 16),
              minimumSize: Size(double.infinity, 50),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
          ),
        ),
        _myCourts.isEmpty 
          ? Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: Text("You haven't added any courts yet.", style: TextStyle(color: Colors.grey))),
            )
          : GridView.builder(
              shrinkWrap: true,
              physics: NeverScrollableScrollPhysics(),
              padding: EdgeInsets.symmetric(horizontal: 24),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 0.70,
              ),
                itemCount: _myCourts.length,
                itemBuilder: (context, index) {
                  final court = _myCourts[index];
                  final String surface = court['description'] ?? 'Standard Surface';
                  final bool isCourtActive = court['active'] != false &&
                      court['active'] != 'false' &&
                      court['active'] != 0;
                  return Card(
                    margin: EdgeInsets.zero,
                    elevation: isCourtActive ? 1.5 : 0.5,
                    color: isCourtActive ? AppColors.softWhite : Colors.grey.shade100,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: isCourtActive
                          ? BorderSide.none
                          : BorderSide(color: Colors.orange.shade300, width: 1.2),
                    ),
                    child: InkWell(
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => ManageCourtScheduleScreen(
                              court: court,
                              ownerEmail: _userEmail,
                            ),
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(16),
                      child: Padding(
                        padding: const EdgeInsets.all(10.0),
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
                                      Text(
                                        court['name'] ?? 'Unnamed', 
                                        style: TextStyle(
                                          fontFamily: 'Poppins',
                                          fontWeight: FontWeight.w700,
                                          fontSize: 15,
                                          color: isCourtActive ? AppColors.richBlack : Colors.grey.shade600,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      SizedBox(height: 2),
                                      Text(
                                        surface, 
                                        style: TextStyle(color: Colors.grey.shade600, fontSize: 10), 
                                        maxLines: 1, 
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                PopupMenuButton<String>(
                                  padding: EdgeInsets.zero,
                                  constraints: BoxConstraints(),
                                  icon: Icon(Icons.more_vert, size: 18, color: Colors.grey.shade700),
                                  onSelected: (value) async {
                                    if (value == 'edit') {
                                      final result = await Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => AddCourtScreen(
                                            userEmail: _userEmail,
                                            court: court,
                                          ),
                                        ),
                                      );
                                      if (result == true) {
                                        _fetchCourts(_userEmail);
                                      }
                                    } else if (value == 'toggle_active') {
                                      _confirmToggleCourtActive(court, !isCourtActive);
                                    } else if (value == 'delete') {
                                      _confirmDeleteCourt(court);
                                    }
                                  },
                                  itemBuilder: (context) => [
                                    PopupMenuItem(
                                      value: 'edit',
                                      child: Row(
                                        children: [
                                          Icon(Icons.edit, size: 16, color: Colors.blue),
                                          SizedBox(width: 8),
                                          Text('Edit', style: TextStyle(fontSize: 13)),
                                        ],
                                      ),
                                    ),
                                    PopupMenuItem(
                                      value: 'toggle_active',
                                      child: Row(
                                        children: [
                                          Icon(
                                            isCourtActive
                                                ? Icons.pause_circle_outline
                                                : Icons.play_circle_outline,
                                            size: 16,
                                            color: isCourtActive ? Colors.orange.shade800 : Colors.green.shade700,
                                          ),
                                          SizedBox(width: 8),
                                          Text(
                                            isCourtActive ? 'Deactivate' : 'Reactivate',
                                            style: TextStyle(
                                              fontSize: 13,
                                              color: isCourtActive ? Colors.orange.shade800 : Colors.green.shade700,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    PopupMenuItem(
                                      value: 'delete',
                                      child: Row(
                                        children: [
                                          Icon(Icons.delete, size: 16, color: Colors.red),
                                          SizedBox(width: 8),
                                          Text('Delete', style: TextStyle(fontSize: 13, color: Colors.red)),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            SizedBox(height: 6),
                            Expanded(
                              child: Center(
                                child: Opacity(
                                  opacity: isCourtActive ? 1.0 : 0.4,
                                  child: AspectRatio(
                                    aspectRatio: 0.75,
                                    child: CustomPaint(
                                      painter: PickleballCourtTopViewPainter(
                                        courtColor: surface.toLowerCase().contains('sand')
                                            ? Color(0xFF0D9488)
                                            : Color(0xFF1D4ED8),
                                        kitchenColor: Color(0xFF38BDF8),
                                        apronColor: surface.toLowerCase().contains('sand')
                                            ? Color(0xFF134E4A)
                                            : Color(0xFF1E3A8A),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(height: 6),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: Text(
                                    '₱${court['base_price']}/hr',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: isCourtActive ? Colors.green.shade700 : Colors.grey.shade600,
                                      fontSize: 12,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (!isCourtActive)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                    decoration: BoxDecoration(
                                      color: Colors.orange.shade700,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      'INACTIVE',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 8,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
      ],
    );
  }

  Future<void> _confirmToggleCourtActive(Map<String, dynamic> court, bool activate) async {
    final courtName = court['name'] ?? 'Court';
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(activate ? 'Reactivate Court' : 'Deactivate Court'),
        content: Text(
          activate
              ? 'Reactivate "$courtName"? Players will be able to see and book this court again.'
              : 'Temporarily deactivate "$courtName"? Players will not be able to see or book this court until you reactivate it. Your court details and existing bookings will be preserved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel', style: TextStyle(color: Colors.grey.shade700)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: activate ? AppColors.primaryGreen : Colors.orange.shade800,
              foregroundColor: Colors.white,
            ),
            child: Text(activate ? 'Reactivate' : 'Deactivate'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final success = await _apiService.toggleCourtActiveStatus(court['id'], activate);
    if (!mounted) return;

    if (success) {
      setState(() {
        court['active'] = activate;
      });
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('owner_cached_courts_$_userEmail', json.encode(_myCourts));
      } catch (_) {}
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            activate
                ? '"$courtName" is now active and visible to players.'
                : '"$courtName" has been deactivated and hidden from players.',
          ),
          backgroundColor: activate ? AppColors.primaryGreen : Colors.orange.shade800,
        ),
      );
      _fetchCourts(_userEmail);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to ${activate ? 'reactivate' : 'deactivate'} "$courtName". Please try again.'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  Future<void> _confirmDeleteCourt(Map<String, dynamic> court) async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete Court'),
        content: Text('Are you sure you want to delete "${court['name']}"? This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel', style: TextStyle(color: Colors.grey.shade700)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: Text('Delete', style: TextStyle(color: AppColors.softWhite, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final success = await _apiService.deleteCourt(court['id']);
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Court "${court['name']}" deleted successfully.')),
        );
        _fetchCourts(_userEmail);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to delete court.')),
        );
      }
    }
  }

  Future<void> _showMessageDialog(String renterEmail) async {
    final TextEditingController _messageController = TextEditingController();
    bool _isSending = false;

    await showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: Text('Message Renter'),
              content: TextField(
                controller: _messageController,
                maxLines: 4,
                decoration: InputDecoration(
                  hintText: 'Type your message here...',
                  border: OutlineInputBorder(),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: _isSending
                      ? null
                      : () async {
                          if (_messageController.text.trim().isEmpty) return;
                          setState(() => _isSending = true);
                          final success = await _apiService.sendNotification(
                            renterEmail,
                            _userEmail,
                            'Message from Court Owner',
                            _messageController.text.trim(),
                          );
                          setState(() => _isSending = false);
                          if (success) {
                            Navigator.pop(context);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Message sent successfully!')),
                            );
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Failed to send message.')),
                            );
                          }
                        },
                  child: _isSending ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : Text('Send'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _handleVerifyBooking(dynamic booking) async {
    final String renter = booking['full_name'] ?? 'Renter';
    final String court = booking['service_type'] ?? 'Court';
    final String date = booking['appointment_date']?.toString().substring(0, 10) ?? '';
    final String time = booking['appointment_time'] ?? '';
    final dynamic bId = booking['id'];

    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: const [
            Icon(Icons.verified_rounded, color: AppColors.primaryGreen, size: 24),
            SizedBox(width: 8),
            Text('Verify & Confirm', style: TextStyle(fontFamily: 'Poppins', fontSize: 17, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          'Confirm payment verification for $renter at $court on $date ($time)?\n\nThis will mark the reservation as Confirmed & Active.',
          style: const TextStyle(fontFamily: 'Poppins', fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel', style: TextStyle(color: Colors.grey.shade700)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryGreen,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Confirm Booking', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Verifying booking...'), duration: Duration(seconds: 1)),
      );

      final success = await _apiService.confirmCourtReservation(
        bookingId: bId,
        courtName: court,
        date: date,
        time: time,
      );

      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: const [
                Icon(Icons.check_circle, color: AppColors.accentLime, size: 18),
                SizedBox(width: 8),
                Text('Reservation verified & confirmed!'),
              ],
            ),
            backgroundColor: AppColors.richBlack,
          ),
        );
        _refreshDashboardData();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to confirm reservation. Please try again.'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  Future<void> _handleCancelBooking(dynamic booking) async {
    final String renter = booking['full_name'] ?? 'Renter';
    final String court = booking['service_type'] ?? 'Court';
    final String date = booking['appointment_date']?.toString().substring(0, 10) ?? '';
    final String time = booking['appointment_time'] ?? '';
    final dynamic bId = booking['id'];

    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: const [
            Icon(Icons.warning_amber_rounded, color: Colors.red, size: 24),
            SizedBox(width: 8),
            Text('Cancel Reservation', style: TextStyle(fontFamily: 'Poppins', fontSize: 17, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          'Are you sure you want to cancel the reservation for $renter at $court on $date ($time)?\n\nThis will release the timeslot back to available courts.',
          style: const TextStyle(fontFamily: 'Poppins', fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Keep', style: TextStyle(color: Colors.grey.shade700)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade600,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Cancel Reservation', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cancelling reservation...'), duration: Duration(seconds: 1)),
      );

      final success = await _apiService.cancelCourtReservation(
        court,
        date,
        time,
        bookingId: bId,
      );

      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: const [
                Icon(Icons.check_circle, color: AppColors.accentLime, size: 18),
                SizedBox(width: 8),
                Text('Reservation cancelled and slot released.'),
              ],
            ),
            backgroundColor: AppColors.richBlack,
          ),
        );
        _refreshDashboardData();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to cancel reservation. Please try again.'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  Widget _buildBookingCard(dynamic booking) {
    final rawStatus = (booking['status'] ?? 'pending').toString().toLowerCase().trim();
    final isCancelled = rawStatus == 'cancelled';
    final isBlocked = rawStatus == 'blocked';
    final isCompleted = rawStatus == 'completed';
    final isConfirmed = rawStatus == 'confirmed';
    final isPending = !isCancelled && !isBlocked && !isCompleted && !isConfirmed;

    Color badgeColor = AppColors.primaryGreen;
    String statusText = 'Confirmed';

    if (isPending) {
      badgeColor = Colors.amber.shade800;
      statusText = 'Pending Verification';
    } else if (isCancelled) {
      badgeColor = Colors.red.shade600;
      statusText = 'Cancelled';
    } else if (isBlocked) {
      badgeColor = Colors.orange.shade700;
      statusText = 'Blocked';
    } else if (isCompleted) {
      badgeColor = Colors.blue.shade700;
      statusText = 'Completed';
    }

    return Container(
      margin: EdgeInsets.only(bottom: 12),
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isCancelled ? Colors.grey.shade50 : AppColors.softWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isCancelled ? Colors.red.shade300 : Colors.grey.shade200),
        boxShadow: [
          BoxShadow(color: AppColors.richBlack.withOpacity(0.05), blurRadius: 10, offset: Offset(0, 4))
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
                  booking['service_type'] ?? 'Court Booking',
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                    letterSpacing: -0.5,
                    decoration: isCancelled ? TextDecoration.lineThrough : null,
                    color: isCancelled ? Colors.grey.shade600 : null,
                  ),
                ),
              ),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: badgeColor,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  statusText,
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.softWhite),
                ),
              ),
            ],
          ),
          SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.access_time, size: 16, color: Colors.grey),
              SizedBox(width: 8),
              Text(
                '${booking['appointment_date']?.toString().substring(0, 10)} at ${booking['appointment_time']}',
                style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
              ),
            ],
          ),
          SizedBox(height: 8),
          if (booking['id'] != null) ...[
            Row(
              children: [
                Icon(Icons.receipt, size: 16, color: Colors.grey),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Ref #: ${booking['id']}',
                    style: TextStyle(color: Colors.grey.shade800, fontSize: 13),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                InkWell(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CourtPassScreen(bookingId: booking['id'].toString()),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.primaryGreen.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(Icons.confirmation_number_outlined, size: 12, color: AppColors.primaryGreen),
                        SizedBox(width: 3),
                        Text(
                          'Pass',
                          style: TextStyle(fontFamily: 'Poppins', fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.primaryGreen),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 8),
          ],
          if (booking['created_at'] != null && booking['created_at'].toString().trim().isNotEmpty) ...[
            Row(
              children: [
                Icon(Icons.calendar_today_outlined, size: 16, color: Colors.grey),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Date Created: ${_formatDateCreated(booking['created_at'])}',
                    style: TextStyle(color: Colors.grey.shade800, fontSize: 13),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            SizedBox(height: 8),
          ],
          Builder(
            builder: (context) {
              bool isOfflineBooking = (booking['status'] == 'blocked') ||
                                       (booking['full_name'] ?? '').toString().toLowerCase().contains('offline');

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
              if (!isOfflineBooking) {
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
              }

              if (payRef.isEmpty && receiptUrl.isEmpty) return const SizedBox.shrink();

              return Padding(
                padding: const EdgeInsets.only(bottom: 8.0),
                child: Row(
                  children: [
                    const Icon(Icons.payment, size: 16, color: Colors.grey),
                    const SizedBox(width: 8),
                    if (payRef.isNotEmpty)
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
              );
            }
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(Icons.person, size: 16, color: Colors.grey),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Renter: ${booking['full_name'] ?? 'Unknown'}',
                        style: TextStyle(color: Colors.grey.shade800, fontSize: 13),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              Row(
                children: [
                  if (booking['email'] != null && booking['status'] != 'blocked')
                    IconButton(
                      icon: Container(
                        padding: EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: AppColors.primaryGreen.withOpacity(0.08),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(Icons.chat_bubble_outline_rounded, size: 16, color: AppColors.primaryGreen),
                      ),
                      padding: EdgeInsets.zero,
                      constraints: BoxConstraints(),
                      onPressed: () {
                        _showMessageDialog(booking['email']);
                      },
                    ),
                  SizedBox(width: 8),
                  Text(
                    'Amount: P${booking['total_amount'] ?? '0.00'}',
                    style: TextStyle(fontWeight: FontWeight.bold, color: Colors.green.shade700, fontSize: 13),
                  ),
                ],
              ),
            ],
          ),

          // Action Buttons: Verify & Confirm or Cancel
          if (!isBlocked && !isCompleted && !isCancelled) ...[
            const SizedBox(height: 12),
            Divider(height: 1, color: Colors.grey.shade200),
            const SizedBox(height: 10),
            Row(
              children: [
                // Cancel button
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _handleCancelBooking(booking),
                    icon: Icon(Icons.close_rounded, size: 15, color: Colors.red.shade700),
                    label: Text(
                      'Cancel',
                      style: TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.red.shade700,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      side: BorderSide(color: Colors.red.shade300),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),
                if (isPending) ...[
                  const SizedBox(width: 10),
                  // Verify & Confirm button
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: () => _handleVerifyBooking(booking),
                      icon: const Icon(Icons.check_circle_rounded, size: 15, color: Colors.white),
                      label: const Text(
                        'Verify & Confirm',
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryGreen,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildNavButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool isSelected = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: isSelected ? AppColors.accentLime : AppColors.richBlack,
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected ? AppColors.primaryGreen : AppColors.richBlack,
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: isSelected
                        ? AppColors.accentLime.withOpacity(0.35)
                        : AppColors.richBlack.withOpacity(0.15),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Icon(
                icon,
                color: isSelected ? AppColors.richBlack : AppColors.accentLime,
                size: 24,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                color: isSelected ? AppColors.richBlack : Colors.grey.shade800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PickleballCourtTopViewPainter extends CustomPainter {
  final Color courtColor;
  final Color kitchenColor;
  final Color apronColor;
  final Color lineColor;

  PickleballCourtTopViewPainter({
    this.courtColor = const Color(0xFF1D4ED8),
    this.kitchenColor = const Color(0xFF38BDF8),
    this.apronColor = const Color(0xFF1E3A8A),
    this.lineColor = AppColors.softWhite,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final double strokeWidth = 1.8;

    // 1. Apron (Background Outer Frame)
    final RRect outerRRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, size.width, size.height),
      Radius.circular(6),
    );
    final Paint apronPaint = Paint()
      ..color = apronColor
      ..style = PaintingStyle.fill;
    canvas.drawRRect(outerRRect, apronPaint);

    // 2. Inbounds Court Rect
    final double marginX = size.width * 0.08;
    final double marginY = size.height * 0.06;
    final Rect courtRect = Rect.fromLTRB(
      marginX,
      marginY,
      size.width - marginX,
      size.height - marginY,
    );

    final Paint courtPaint = Paint()
      ..color = courtColor
      ..style = PaintingStyle.fill;
    canvas.drawRect(courtRect, courtPaint);

    // 3. Non-Volley Zone (Kitchen - 7ft each side of 44ft total court length)
    final double netY = courtRect.top + courtRect.height / 2;
    final double kitchenHalfHeight = (7.0 / 44.0) * courtRect.height;
    final double kitchenTopY = netY - kitchenHalfHeight;
    final double kitchenBottomY = netY + kitchenHalfHeight;

    final Rect kitchenRect = Rect.fromLTRB(
      courtRect.left,
      kitchenTopY,
      courtRect.right,
      kitchenBottomY,
    );
    final Paint kitchenPaint = Paint()
      ..color = kitchenColor
      ..style = PaintingStyle.fill;
    canvas.drawRect(kitchenRect, kitchenPaint);

    // 4. White Boundary & Court Marking Lines
    final Paint linePaint = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    // Outer Boundary
    canvas.drawRect(courtRect, linePaint);

    // Kitchen Lines
    canvas.drawLine(
      Offset(courtRect.left, kitchenTopY),
      Offset(courtRect.right, kitchenTopY),
      linePaint,
    );
    canvas.drawLine(
      Offset(courtRect.left, kitchenBottomY),
      Offset(courtRect.right, kitchenBottomY),
      linePaint,
    );

    // Center Lines
    final double centerColumnX = courtRect.left + courtRect.width / 2;
    // Top center line
    canvas.drawLine(
      Offset(centerColumnX, courtRect.top),
      Offset(centerColumnX, kitchenTopY),
      linePaint,
    );
    // Bottom center line
    canvas.drawLine(
      Offset(centerColumnX, kitchenBottomY),
      Offset(centerColumnX, courtRect.bottom),
      linePaint,
    );

    // 5. Net Line across center with Posts
    final Paint netPaint = Paint()
      ..color = AppColors.softWhite.withOpacity(0.95)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;

    final double netExtend = marginX * 0.5;
    canvas.drawLine(
      Offset(courtRect.left - netExtend, netY),
      Offset(courtRect.right + netExtend, netY),
      netPaint,
    );

    // Net Posts
    final Paint postPaint = Paint()
      ..color = const Color(0xFF0F172A)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(courtRect.left - netExtend, netY), 2.5, postPaint);
    canvas.drawCircle(Offset(courtRect.right + netExtend, netY), 2.5, postPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
