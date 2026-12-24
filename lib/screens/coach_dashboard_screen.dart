import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:table_calendar/table_calendar.dart';
import '../models/coach_model.dart';
import '../services/api_service.dart';
import '../theme/app_colors.dart';
import 'coach_application_screen.dart';
import 'coach_booking_screen.dart';

class CoachDashboardScreen extends StatefulWidget {
  final CoachModel? initialCoach;

  const CoachDashboardScreen({super.key, this.initialCoach});

  @override
  State<CoachDashboardScreen> createState() => _CoachDashboardScreenState();
}

class _CoachDashboardScreenState extends State<CoachDashboardScreen> {
  final ApiService _apiService = ApiService();
  CoachModel? _coach;
  String _userEmail = '';
  bool _isLoading = true;
  int _tabIndex = 0; // 0 = Bookings, 1 = Schedule (Multi-Select), 2 = Reviews Moderation

  List<dynamic> _bookings = [];
  List<CoachReviewModel> _reviews = [];
  int _pendingReviewsCount = 0;
  String _reviewFilter = 'ALL'; // 'ALL', 'pending', 'approved', 'rejected'
  DateTime _focusedDay = DateTime.now();
  DateTime _selectedDay = DateTime.now();
  List<String> _availableSlots = [];
  List<String> _bookedSlots = [];
  List<String> _offlineSlots = [];
  bool _isLoadingSlots = false;
  bool _isSubmitting = false;
  final Set<String> _selectedTimes = {};

  final List<String> _allSlots = List.generate(24, (i) {
    final h = i % 12 == 0 ? 12 : i % 12;
    final ampm = i < 12 ? 'AM' : 'PM';
    return '$h:00 $ampm';
  });

  @override
  void initState() {
    super.initState();
    _coach = widget.initialCoach;
    _loadAll();
  }

  String _formatDate(DateTime d) {
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  Future<void> _loadAll() async {
    setState(() => _isLoading = true);
    final prefs = await SharedPreferences.getInstance();
    final userStr = prefs.getString('user');
    if (userStr != null) {
      try {
        _userEmail = (json.decode(userStr)['email'] ?? '').toString().trim();
      } catch (_) {}
    }

    if (_userEmail.isNotEmpty) {
      final fetched = await _apiService.fetchCoachByEmail(_userEmail);
      if (fetched != null) _coach = fetched;
    }

    if (_coach != null) {
      final results = await Future.wait([
        _apiService.fetchCoachBookings(_coach!.id),
        _apiService.fetchCoachReviewsForManage(_coach!.id),
      ]);
      _bookings = results[0] as List<dynamic>;
      final revData = results[1] as Map<String, dynamic>;
      _reviews = List<CoachReviewModel>.from(revData['reviews'] as List? ?? []);
      _pendingReviewsCount = (revData['pendingCount'] as int?) ?? 0;
      await _fetchSlotsForDate(_selectedDay);
    }

    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _fetchSlotsForDate(DateTime date) async {
    if (_coach == null) return;
    setState(() {
      _isLoadingSlots = true;
      _selectedTimes.clear();
    });
    final res = await _apiService.fetchCoachAvailableSlots(_coach!.id, _formatDate(date));
    if (!mounted) return;
    setState(() {
      _availableSlots = res['availableSlots'] ?? [];
      _bookedSlots = res['bookedSlots'] ?? [];
      _offlineSlots = res['offlineSlots'] ?? [];
      _isLoadingSlots = false;
    });
  }

  // All timeslots default to 'unavailable' until the coach explicitly makes them 'available'
  String _getSlotStatus(String time) {
    if (_bookedSlots.contains(time)) return 'booked';
    if (_offlineSlots.contains(time)) return 'offline';
    if (_availableSlots.contains(time)) return 'available';
    return 'unavailable';
  }

  Future<void> _batchBlock({required bool isOffline}) async {
    if (_coach == null || _selectedTimes.isEmpty) return;
    final targetTimes = _allSlots.where((t) {
      if (!_selectedTimes.contains(t)) return false;
      final s = _getSlotStatus(t);
      return isOffline ? (s == 'available' || s == 'unavailable') : (s == 'available' || s == 'offline');
    }).toList();
    if (targetTimes.isEmpty) return;

    String offlineName = '';
    if (isOffline) {
      final ctrl = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Mark Offline Session (${targetTimes.length})'),
          content: TextField(
            controller: ctrl,
            decoration: const InputDecoration(
              labelText: 'Student / Player Name',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue.shade700,
                foregroundColor: Colors.white,
              ),
              child: const Text('Save'),
            ),
          ],
        ),
      );
      if (ok != true) {
        ctrl.dispose();
        return;
      }
      offlineName = ctrl.text.trim().isNotEmpty ? ctrl.text.trim() : 'Offline Student';
      ctrl.dispose();
    }

    setState(() => _isSubmitting = true);
    final dateStr = _formatDate(_selectedDay);
    await Future.wait(
      targetTimes.map((t) => _apiService.blockCoachSlot(
        _coach!.id,
        dateStr,
        t,
        playerName: isOffline ? offlineName : '',
        blockReason: isOffline ? '' : 'Unavailable',
      )),
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    await _loadAll();
  }

  Future<void> _batchUnblock() async {
    if (_coach == null || _selectedTimes.isEmpty) return;
    final targetTimes = _allSlots.where((t) {
      if (!_selectedTimes.contains(t)) return false;
      final s = _getSlotStatus(t);
      return s == 'offline' || s == 'unavailable';
    }).toList();
    if (targetTimes.isEmpty) return;

    setState(() => _isSubmitting = true);
    final dateStr = _formatDate(_selectedDay);
    await Future.wait(
      targetTimes.map((t) => _apiService.unblockCoachSlot(_coach!.id, dateStr, t)),
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    await _loadAll();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: AppColors.creamWhite,
        appBar: AppBar(backgroundColor: AppColors.softWhite, elevation: 0),
        body: const Center(child: CircularProgressIndicator(color: AppColors.primaryGreen)),
      );
    }

    if (_coach == null) {
      return Scaffold(
        backgroundColor: AppColors.creamWhite,
        appBar: AppBar(
          backgroundColor: AppColors.softWhite,
          elevation: 0,
          title: const Text('Coach Portal', style: TextStyle(color: AppColors.richBlack)),
          iconTheme: const IconThemeData(color: AppColors.richBlack),
        ),
        body: Center(
          child: ElevatedButton(
            onPressed: () async {
              final changed = await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => CoachApplicationScreen(userEmail: _userEmail)),
              );
              if (changed == true) _loadAll();
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryGreen, foregroundColor: Colors.white),
            child: const Text('Apply as a Coach'),
          ),
        ),
      );
    }

    final coach = _coach!;
    final realBookings = _bookings.where((b) => (b['status'] ?? '').toString().toLowerCase() != 'blocked').toList();

    return Scaffold(
      backgroundColor: AppColors.creamWhite,
      appBar: AppBar(
        backgroundColor: AppColors.softWhite,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.richBlack),
        title: Text(
          'Coach Dashboard',
          style: GoogleFonts.poppins(color: AppColors.richBlack, fontWeight: FontWeight.w700, fontSize: 17),
        ),
        actions: [
          IconButton(
            tooltip: 'Edit Profile & Rates',
            icon: const Icon(Icons.edit_outlined, color: AppColors.primaryGreen),
            onPressed: () async {
              final updated = await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => CoachApplicationScreen(userEmail: _userEmail, existingCoach: coach),
                ),
              );
              if (updated == true) _loadAll();
            },
          ),
          IconButton(
            tooltip: 'View Public Page',
            icon: const Icon(Icons.open_in_new_rounded, color: AppColors.primaryGreen),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => CoachBookingScreen(coach: coach)),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Header Card
          Container(
            margin: const EdgeInsets.all(14),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.softWhite,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            coach.fullName,
                            style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 16),
                          ),
                          Text(
                            coach.shareUrl,
                            style: GoogleFonts.outfit(fontSize: 11, color: AppColors.primaryGreen, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: coach.shareUrl));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Copied: ${coach.shareUrl}')),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 14),
                      label: const Text('Copy Link', style: TextStyle(fontSize: 11)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primaryGreen,
                        side: const BorderSide(color: AppColors.primaryGreen),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _tabChip('Bookings (${realBookings.length})', _tabIndex == 0, () => setState(() => _tabIndex = 0)),
                    const SizedBox(width: 6),
                    _tabChip('Schedule', _tabIndex == 1, () => setState(() => _tabIndex = 1)),
                    const SizedBox(width: 6),
                    _tabChip(
                      _pendingReviewsCount > 0 ? 'Reviews ($_pendingReviewsCount new)' : 'Reviews (${_reviews.length})',
                      _tabIndex == 2,
                      () => setState(() => _tabIndex = 2),
                      highlightBadge: _pendingReviewsCount > 0 && _tabIndex != 2,
                    ),
                  ],
                ),
              ],
            ),
          ),

          Expanded(
            child: _tabIndex == 0
                ? _buildBookingsList(realBookings)
                : (_tabIndex == 1 ? _buildScheduleTab() : _buildReviewsModerationTab()),
          ),
        ],
      ),
    );
  }

  Widget _tabChip(String label, bool active, VoidCallback onTap, {bool highlightBadge = false}) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            color: active
                ? AppColors.primaryGreen
                : (highlightBadge ? Colors.amber.shade50 : Colors.grey.shade100),
            borderRadius: BorderRadius.circular(10),
            border: highlightBadge ? Border.all(color: Colors.amber.shade400) : null,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.bold,
              fontSize: 11.5,
              color: active
                  ? Colors.white
                  : (highlightBadge ? Colors.amber.shade900 : AppColors.richBlack),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBookingsList(List<dynamic> list) {
    if (list.isEmpty) {
      return Center(
        child: Text('No coaching bookings yet.', style: GoogleFonts.outfit(color: Colors.grey.shade600)),
      );
    }
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        itemCount: list.length,
        itemBuilder: (context, idx) {
          final b = list[idx];
          final status = (b['status'] ?? 'pending').toString().toLowerCase();
          final dateStr = (b['preferred_date'] ?? '').toString().split('T').first;
          final isPending = status == 'pending';
          final isConfirmed = status == 'confirmed';
          final isCancelled = status == 'cancelled';

          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.softWhite,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        b['player_name'] ?? 'Student',
                        style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: isConfirmed
                            ? Colors.green.shade50
                            : (isCancelled ? Colors.red.shade50 : Colors.orange.shade50),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        status.toUpperCase(),
                        style: GoogleFonts.outfit(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: isConfirmed
                              ? Colors.green.shade700
                              : (isCancelled ? Colors.red.shade700 : Colors.orange.shade800),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${b['session_name'] ?? 'Session'} • $dateStr at ${b['preferred_time'] ?? ''}',
                  style: GoogleFonts.outfit(fontSize: 12, color: Colors.grey.shade700, fontWeight: FontWeight.w600),
                ),
                if ((b['preferred_venue'] ?? '').toString().isNotEmpty)
                  Text('Venue: ${b['preferred_venue']}', style: GoogleFonts.outfit(fontSize: 12, color: Colors.grey.shade600)),
                Text(
                  'Session Rate: ₱${b['session_price'] ?? 0} • Phone: ${b['player_phone'] ?? '-'}',
                  style: GoogleFonts.outfit(fontSize: 12, color: AppColors.primaryGreen, fontWeight: FontWeight.w600),
                ),
                if (!isCancelled) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final ok = await _apiService.updateCoachBookingStatus(b['id'], 'cancelled');
                            if (ok) _loadAll();
                          },
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.redAccent,
                            side: const BorderSide(color: Colors.redAccent),
                          ),
                          child: const Text('Cancel', style: TextStyle(fontSize: 12)),
                        ),
                      ),
                      if (isPending) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: ElevatedButton(
                            onPressed: () async {
                              final ok = await _apiService.updateCoachBookingStatus(b['id'], 'confirmed');
                              if (ok) _loadAll();
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primaryGreen,
                              foregroundColor: Colors.white,
                            ),
                            child: const Text('Verify & Confirm', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildScheduleTab() {
    final orderedSelected = _allSlots.where((t) => _selectedTimes.contains(t)).toList();
    final selAvail = orderedSelected.where((t) => _getSlotStatus(t) == 'available').toList();
    final selBlocked = orderedSelected.where((t) {
      final s = _getSlotStatus(t);
      return s == 'offline' || s == 'unavailable';
    }).toList();

    return Column(
      children: [
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: AppColors.softWhite,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: TableCalendar(
            firstDay: DateTime.now(),
            lastDay: DateTime.now().add(const Duration(days: 90)),
            focusedDay: _focusedDay,
            selectedDayPredicate: (d) => isSameDay(_selectedDay, d),
            onDaySelected: (sel, foc) {
              setState(() {
                _selectedDay = sel;
                _focusedDay = foc;
              });
              _fetchSlotsForDate(sel);
            },
            calendarFormat: CalendarFormat.twoWeeks,
            headerStyle: const HeaderStyle(formatButtonVisible: false, titleCentered: true),
            calendarStyle: CalendarStyle(
              selectedDecoration: const BoxDecoration(color: Color(0xFFE2F999), shape: BoxShape.circle),
              selectedTextStyle: const TextStyle(color: AppColors.richBlack, fontWeight: FontWeight.bold),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'All slots start Unavailable. Tap hours to open them.',
                  style: GoogleFonts.outfit(fontSize: 11, color: Colors.grey.shade700, fontWeight: FontWeight.w500),
                ),
              ),
              TextButton(
                onPressed: _isSubmitting
                    ? null
                    : () {
                        setState(() {
                          if (_selectedTimes.isNotEmpty) {
                            _selectedTimes.clear();
                          } else {
                            for (final t in _allSlots) {
                              if (_getSlotStatus(t) != 'booked') _selectedTimes.add(t);
                            }
                          }
                        });
                      },
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  _selectedTimes.isNotEmpty ? 'Clear (${_selectedTimes.length})' : 'Select All',
                  style: GoogleFonts.outfit(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.primaryGreen),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: _isLoadingSlots
              ? const Center(child: CircularProgressIndicator(color: AppColors.primaryGreen))
              : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 16),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    childAspectRatio: 1.9,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemCount: _allSlots.length,
                  itemBuilder: (context, index) {
                    final time = _allSlots[index];
                    final status = _getSlotStatus(time);
                    final isSelected = _selectedTimes.contains(time);

                    Color bg = Colors.grey.shade100;
                    Color border = Colors.grey.shade300;
                    String label = 'Unavailable';
                    Color labelColor = Colors.grey.shade600;
                    if (status == 'available') {
                      bg = Colors.green.shade50;
                      border = AppColors.primaryGreen;
                      label = 'Available';
                      labelColor = AppColors.primaryGreen;
                    } else if (status == 'booked') {
                      bg = Colors.red.shade50;
                      border = Colors.red.shade300;
                      label = 'Booked';
                      labelColor = Colors.red.shade700;
                    } else if (status == 'offline') {
                      bg = Colors.blue.shade50;
                      border = Colors.blue.shade300;
                      label = 'Offline';
                      labelColor = Colors.blue.shade700;
                    }
                    if (isSelected) {
                      border = AppColors.richBlack;
                    }

                    return InkWell(
                      onTap: status == 'booked' || _isSubmitting
                          ? null
                          : () {
                              setState(() {
                                if (isSelected) {
                                  _selectedTimes.remove(time);
                                } else {
                                  _selectedTimes.add(time);
                                }
                              });
                            },
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        decoration: BoxDecoration(
                          color: isSelected ? AppColors.accentLime.withValues(alpha: 0.45) : bg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: border, width: isSelected ? 2 : 1),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              time,
                              style: GoogleFonts.outfit(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                                color: status == 'unavailable' && !isSelected ? Colors.grey.shade700 : AppColors.richBlack,
                              ),
                            ),
                            Text(label, style: GoogleFonts.outfit(fontSize: 10, fontWeight: FontWeight.bold, color: labelColor)),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        if (orderedSelected.isNotEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            color: AppColors.softWhite,
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                if (selBlocked.isNotEmpty)
                  ElevatedButton.icon(
                    onPressed: _isSubmitting ? null : _batchUnblock,
                    icon: const Icon(Icons.check_circle_outline, size: 15),
                    style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryGreen, foregroundColor: Colors.white),
                    label: Text('Make Available (${selBlocked.length})', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
                if (selAvail.isNotEmpty)
                  ElevatedButton.icon(
                    onPressed: _isSubmitting ? null : () => _batchBlock(isOffline: false),
                    icon: const Icon(Icons.block, size: 15),
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.orange.shade800, foregroundColor: Colors.white),
                    label: Text('Make Unavailable (${selAvail.length})', style: const TextStyle(fontSize: 12)),
                  ),
                if (selAvail.isNotEmpty || selBlocked.isNotEmpty)
                  ElevatedButton.icon(
                    onPressed: _isSubmitting ? null : () => _batchBlock(isOffline: true),
                    icon: const Icon(Icons.event_busy, size: 15),
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.blue.shade700, foregroundColor: Colors.white),
                    label: Text('Offline (${orderedSelected.length})', style: const TextStyle(fontSize: 12)),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  // ==================== COACH REVIEWS MODERATION TAB ====================

  Future<void> _updateReview(CoachReviewModel review, {String? status, String? coachReply, String? feedback}) async {
    final res = await _apiService.updateCoachReviewStatus(
      review.id,
      status: status,
      coachReply: coachReply,
    );
    if (!mounted) return;
    if (res['success'] == true) {
      final revData = await _apiService.fetchCoachReviewsForManage(_coach!.id);
      if (mounted) {
        setState(() {
          _reviews = List<CoachReviewModel>.from(revData['reviews'] as List? ?? []);
          _pendingReviewsCount = (revData['pendingCount'] as int?) ?? 0;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(feedback ?? 'Review updated.'),
            backgroundColor: AppColors.primaryGreen,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message']?.toString() ?? 'Failed to update review.'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _showReplyDialog(CoachReviewModel review) async {
    final replyCtrl = TextEditingController(text: review.coachReply);
    final savedReply = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Reply to ${review.studentName}',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 16),
        ),
        content: TextField(
          controller: replyCtrl,
          maxLines: 4,
          maxLength: 400,
          autofocus: true,
          decoration: InputDecoration(
            hintText: 'Thank your student or add a public note...',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, replyCtrl.text.trim()),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryGreen,
              foregroundColor: Colors.white,
            ),
            child: const Text('Save Reply'),
          ),
        ],
      ),
    );
    replyCtrl.dispose();
    if (savedReply != null) {
      await _updateReview(
        review,
        coachReply: savedReply,
        feedback: savedReply.isEmpty ? 'Coach reply removed.' : 'Coach reply saved!',
      );
    }
  }

  String _formatReviewDate(DateTime? dt) {
    if (dt == null) return 'Recent';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final local = dt.toLocal();
    return '${months[local.month - 1]} ${local.day}, ${local.year}';
  }

  Widget _buildReviewsModerationTab() {
    final filtered = _reviews.where((r) {
      if (_reviewFilter == 'ALL') return true;
      return r.status == _reviewFilter;
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final item in [
                  ('ALL', 'All (${_reviews.length})'),
                  ('pending', 'Pending ($_pendingReviewsCount)'),
                  ('approved', 'Approved (${_reviews.where((r) => r.status == 'approved').length})'),
                  ('rejected', 'Hidden (${_reviews.where((r) => r.status == 'rejected').length})'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(item.$2),
                      selected: _reviewFilter == item.$1,
                      selectedColor: AppColors.primaryGreen,
                      labelStyle: TextStyle(
                        color: _reviewFilter == item.$1 ? Colors.white : AppColors.richBlack,
                        fontWeight: FontWeight.w600,
                        fontSize: 11.5,
                      ),
                      onSelected: (_) => setState(() => _reviewFilter = item.$1),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.reviews_outlined, size: 42, color: Colors.grey.shade400),
                        const SizedBox(height: 8),
                        Text(
                          _reviewFilter == 'pending'
                              ? 'No pending student reviews to approve.'
                              : 'No reviews in this category yet.',
                          style: GoogleFonts.outfit(color: Colors.grey.shade600, fontWeight: FontWeight.w500),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadAll,
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
                    itemCount: filtered.length,
                    itemBuilder: (context, idx) {
                      final r = filtered[idx];
                      final isPending = r.status == 'pending';
                      final isApproved = r.status == 'approved';
                      final statusColor = isApproved
                          ? AppColors.primaryGreen
                          : (isPending ? Colors.amber.shade800 : Colors.redAccent);

                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.softWhite,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isPending ? Colors.amber.shade400 : Colors.grey.shade200,
                            width: isPending ? 1.5 : 1,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 17,
                                  backgroundColor: AppColors.deepTeal.withValues(alpha: 0.12),
                                  child: Text(
                                    r.studentName.isNotEmpty ? r.studentName[0].toUpperCase() : 'S',
                                    style: GoogleFonts.poppins(fontWeight: FontWeight.w700, color: AppColors.deepTeal),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              r.studentName,
                                              style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 13),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          if (r.isVerifiedStudent) ...[
                                            const SizedBox(width: 5),
                                            Icon(Icons.verified_rounded, size: 14, color: Colors.green.shade700),
                                          ],
                                        ],
                                      ),
                                      Row(
                                        children: [
                                          ...List.generate(
                                            5,
                                            (i) => Icon(
                                              i < r.rating ? Icons.star_rounded : Icons.star_outline_rounded,
                                              size: 14,
                                              color: i < r.rating ? const Color(0xFFF59E0B) : Colors.grey.shade300,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            _formatReviewDate(r.createdAt),
                                            style: GoogleFonts.outfit(fontSize: 11, color: Colors.grey.shade500),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: statusColor.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    r.status == 'rejected' ? 'HIDDEN' : r.status.toUpperCase(),
                                    style: GoogleFonts.outfit(fontSize: 10, fontWeight: FontWeight.bold, color: statusColor),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              r.comment,
                              style: GoogleFonts.outfit(fontSize: 13, color: Colors.grey.shade800, height: 1.45),
                            ),
                            if (r.coachReply.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: AppColors.primaryGreen.withValues(alpha: 0.06),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border(left: BorderSide(color: AppColors.primaryGreen, width: 3)),
                                ),
                                child: Text(
                                  'Your reply: ${r.coachReply}',
                                  style: GoogleFonts.outfit(fontSize: 12, color: Colors.grey.shade800),
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                if (!isApproved)
                                  ElevatedButton.icon(
                                    onPressed: () => _updateReview(
                                      r,
                                      status: 'approved',
                                      feedback: 'Review approved and published on your coach page!',
                                    ),
                                    icon: const Icon(Icons.check_circle_outline, size: 15),
                                    label: const Text('Approve & Publish', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.primaryGreen,
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                    ),
                                  ),
                                if (r.status != 'rejected')
                                  OutlinedButton.icon(
                                    onPressed: () => _updateReview(
                                      r,
                                      status: 'rejected',
                                      feedback: 'Review hidden from public page.',
                                    ),
                                    icon: const Icon(Icons.visibility_off_outlined, size: 15),
                                    label: Text(isPending ? 'Decline' : 'Hide', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.redAccent,
                                      side: const BorderSide(color: Colors.redAccent),
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                    ),
                                  ),
                                OutlinedButton.icon(
                                  onPressed: () => _showReplyDialog(r),
                                  icon: const Icon(Icons.reply_rounded, size: 15),
                                  label: Text(r.coachReply.isEmpty ? 'Reply' : 'Edit Reply', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.deepTeal,
                                    side: const BorderSide(color: AppColors.deepTeal),
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}

