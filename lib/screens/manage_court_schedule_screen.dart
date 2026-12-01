import 'package:flutter_project/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:table_calendar/table_calendar.dart';
import '../services/api_service.dart';

class ManageCourtScheduleScreen extends StatefulWidget {
  final Map<String, dynamic> court;
  final String ownerEmail;

  const ManageCourtScheduleScreen({
    Key? key,
    required this.court,
    required this.ownerEmail,
  }) : super(key: key);

  @override
  _ManageCourtScheduleScreenState createState() => _ManageCourtScheduleScreenState();
}

class _ManageCourtScheduleScreenState extends State<ManageCourtScheduleScreen> {
  final ApiService _apiService = ApiService();

  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay = DateTime.now();

  List<String> _availableSlots = [];
  List<String> _bookedSlots = [];
  List<String> _heldSlots = [];
  List<String> _blockedSlots = [];
  List<String> _offlineSlots = [];
  List<String> _maintenanceSlots = [];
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
    _fetchSlotsForDate(_selectedDay!);
  }

  String _formatDateString(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  bool _isPastSlot(int hourIndex) {
    final now = DateTime.now();
    if (!isSameDay(_selectedDay, now)) return false;
    if (hourIndex < now.hour) return true;
    if (hourIndex == now.hour && now.minute > 0) return true;
    return false;
  }

  String _getSlotStatus(String time) {
    if (_heldSlots.contains(time)) return 'held';
    if (_bookedSlots.contains(time)) return 'booked';
    if (_offlineSlots.contains(time)) return 'offline';
    if (_maintenanceSlots.contains(time) || _blockedSlots.contains(time)) return 'out_of_order';
    return 'available';
  }

  List<String> _getOrderedSelectedTimes() {
    return _allSlots.where((t) => _selectedTimes.contains(t)).toList();
  }

  Future<void> _fetchSlotsForDate(DateTime date) async {
    setState(() {
      _isLoadingSlots = true;
      _selectedTimes.clear();
    });
    final dateString = _formatDateString(date);
    final slots = await _apiService.fetchAvailableSlots(dateString, widget.court['name'] ?? '');

    if (mounted) {
      setState(() {
        _availableSlots = slots['availableSlots'] ?? [];
        _bookedSlots = slots['bookedSlots'] ?? [];
        _heldSlots = slots['heldSlots'] ?? [];
        _blockedSlots = slots['blockedSlots'] ?? [];
        _offlineSlots = slots['offlineSlots'] ?? [];
        _maintenanceSlots = slots['maintenanceSlots'] ?? [];
        _isLoadingSlots = false;
      });
    }
  }

  void _toggleSelectAllAvailable() {
    final List<String> selectableAvailable = [];
    for (int i = 0; i < _allSlots.length; i++) {
      final t = _allSlots[i];
      if (!_isPastSlot(i) && _getSlotStatus(t) == 'available') {
        selectableAvailable.add(t);
      }
    }
    setState(() {
      final allSelected = selectableAvailable.isNotEmpty &&
          selectableAvailable.every((t) => _selectedTimes.contains(t));
      if (allSelected) {
        _selectedTimes.removeAll(selectableAvailable);
      } else {
        _selectedTimes.addAll(selectableAvailable);
      }
    });
  }

  Future<void> _handleBatchOfflineBooking(List<String> targetTimes) async {
    final TextEditingController nameController = TextEditingController();
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          targetTimes.length == 1
              ? 'Add Offline Booking (${targetTimes.first})'
              : 'Add Offline Booking (${targetTimes.length} slots)',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Selected: ${targetTimes.join(', ')}',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: 'Player Name',
                border: OutlineInputBorder(),
              ),
              textCapitalization: TextCapitalization.words,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue.shade700,
              foregroundColor: AppColors.softWhite,
            ),
            child: const Text('Save Offline Booking'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final playerName = nameController.text.trim().isNotEmpty ? nameController.text.trim() : 'Walk-in Player';
    final dateString = _formatDateString(_selectedDay!);
    final courtName = widget.court['name'] ?? '';

    setState(() => _isSubmitting = true);
    final results = await Future.wait(
      targetTimes.map((time) => _apiService.blockCourtSlot(
        widget.ownerEmail,
        courtName,
        dateString,
        time,
        playerName: playerName,
      )),
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);

    final okCount = results.where((r) => r).length;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          okCount == targetTimes.length
              ? 'Offline booking added for $okCount slot${okCount > 1 ? 's' : ''}'
              : 'Updated $okCount of ${targetTimes.length} slots',
        ),
      ),
    );
    _fetchSlotsForDate(_selectedDay!);
  }

  Future<void> _handleBatchOutOfOrder(List<String> targetTimes) async {
    final TextEditingController reasonController = TextEditingController(text: 'Out of Order');
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          targetTimes.length == 1
              ? 'Mark Out of Order (${targetTimes.first})'
              : 'Mark Out of Order (${targetTimes.length} slots)',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Selected: ${targetTimes.join(', ')}',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              decoration: const InputDecoration(
                labelText: 'Reason (e.g. Out of Order, Maintenance)',
                border: OutlineInputBorder(),
              ),
              textCapitalization: TextCapitalization.words,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange.shade800,
              foregroundColor: AppColors.softWhite,
            ),
            child: const Text('Mark Out of Order'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final reason = reasonController.text.trim().isNotEmpty ? reasonController.text.trim() : 'Out of Order';
    final dateString = _formatDateString(_selectedDay!);
    final courtName = widget.court['name'] ?? '';

    setState(() => _isSubmitting = true);
    final results = await Future.wait(
      targetTimes.map((time) => _apiService.blockCourtSlot(
        widget.ownerEmail,
        courtName,
        dateString,
        time,
        playerName: '',
        blockReason: reason,
      )),
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);

    final okCount = results.where((r) => r).length;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          okCount == targetTimes.length
              ? '$okCount slot${okCount > 1 ? 's' : ''} marked as Out of Order'
              : 'Updated $okCount of ${targetTimes.length} slots',
        ),
      ),
    );
    _fetchSlotsForDate(_selectedDay!);
  }

  Future<void> _handleBatchUnblock(List<String> targetTimes) async {
    final dateString = _formatDateString(_selectedDay!);
    final courtName = widget.court['name'] ?? '';

    setState(() => _isSubmitting = true);
    final results = await Future.wait(
      targetTimes.map((time) => _apiService.unblockCourtSlot(courtName, dateString, time)),
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);

    final okCount = results.where((r) => r).length;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          okCount == targetTimes.length
              ? '$okCount slot${okCount > 1 ? 's' : ''} made available'
              : 'Updated $okCount of ${targetTimes.length} slots',
        ),
      ),
    );
    _fetchSlotsForDate(_selectedDay!);
  }

  Future<void> _handleBatchCancelReservations(List<String> targetTimes) async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          targetTimes.length == 1
              ? 'Cancel Reservation (${targetTimes.first})?'
              : 'Cancel ${targetTimes.length} Reservations?',
        ),
        content: Text('Selected slots: ${targetTimes.join(', ')}\n\nThis will cancel the booked reservation(s) and reopen the slot(s).'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade600,
              foregroundColor: AppColors.softWhite,
            ),
            child: const Text('Cancel Booking'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final dateString = _formatDateString(_selectedDay!);
    final courtName = widget.court['name'] ?? '';

    setState(() => _isSubmitting = true);
    final results = await Future.wait(
      targetTimes.map((time) => _apiService.cancelCourtReservation(courtName, dateString, time)),
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);

    final okCount = results.where((r) => r).length;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          okCount == targetTimes.length
              ? 'Cancelled $okCount reservation${okCount > 1 ? 's' : ''}'
              : 'Cancelled $okCount of ${targetTimes.length} reservations',
        ),
      ),
    );
    _fetchSlotsForDate(_selectedDay!);
  }

  @override
  Widget build(BuildContext context) {
    final orderedSelected = _getOrderedSelectedTimes();
    final selectedAvailable = orderedSelected.where((t) => _getSlotStatus(t) == 'available').toList();
    final selectedBlocked = orderedSelected.where((t) {
      final st = _getSlotStatus(t);
      return st == 'out_of_order' || st == 'offline';
    }).toList();
    final selectedBooked = orderedSelected.where((t) {
      final st = _getSlotStatus(t);
      return st == 'booked' || st == 'held';
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.creamWhite,
      appBar: AppBar(
        title: Text(
          'Manage ${widget.court['name'] ?? 'Court'}',
          style: TextStyle(color: AppColors.richBlack, fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppColors.softWhite,
        elevation: 0,
        iconTheme: IconThemeData(color: AppColors.richBlack),
        actions: [
          if (_selectedTimes.isNotEmpty)
            TextButton(
              onPressed: _isSubmitting ? null : () => setState(() => _selectedTimes.clear()),
              child: Text(
                'Clear (${_selectedTimes.length})',
                style: TextStyle(color: AppColors.primaryGreen, fontWeight: FontWeight.bold),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: AppColors.softWhite,
            child: TableCalendar(
              firstDay: DateTime.now(),
              lastDay: DateTime.now().add(const Duration(days: 90)),
              focusedDay: _focusedDay,
              selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
              onDaySelected: (selectedDay, focusedDay) {
                if (!isSameDay(_selectedDay, selectedDay)) {
                  setState(() {
                    _selectedDay = selectedDay;
                    _focusedDay = focusedDay;
                  });
                  _fetchSlotsForDate(selectedDay);
                }
              },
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
              ),
              headerStyle: const HeaderStyle(
                formatButtonVisible: false,
                titleCentered: true,
              ),
            ),
          ),
          const SizedBox(height: 10),
          // Status Legend + Quick Multi-Select Hint
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Column(
              children: [
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 14,
                  runSpacing: 6,
                  children: [
                    _buildLegendItem('Available', AppColors.softWhite, Colors.grey.shade400),
                    _buildLegendItem('Booked', Colors.red.shade50, Colors.red.shade400),
                    _buildLegendItem('Offline', Colors.blue.shade50, Colors.blue.shade400),
                    _buildLegendItem('Out of Order', Colors.orange.shade50, Colors.orange.shade400),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Tap one or multiple slots to update',
                      style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                    ),
                    InkWell(
                      onTap: _isLoadingSlots || _isSubmitting ? null : _toggleSelectAllAvailable,
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        child: Text(
                          'Select All Available',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryGreen,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: _isLoadingSlots
                ? const Center(child: CircularProgressIndicator())
                : _buildTimeSlots(),
          ),
        ],
      ),
      bottomNavigationBar: orderedSelected.isEmpty
          ? null
          : SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                decoration: BoxDecoration(
                  color: AppColors.softWhite,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.08),
                      blurRadius: 12,
                      offset: const Offset(0, -3),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            '${orderedSelected.length} slot${orderedSelected.length > 1 ? 's' : ''} selected: ${orderedSelected.join(', ')}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.richBlack,
                            ),
                          ),
                        ),
                        if (_isSubmitting)
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (selectedAvailable.isNotEmpty)
                          ElevatedButton.icon(
                            onPressed: _isSubmitting
                                ? null
                                : () => _handleBatchOfflineBooking(selectedAvailable),
                            icon: const Icon(Icons.person_add_alt_1_outlined, size: 16),
                            label: Text(
                              'Offline Booking (${selectedAvailable.length})',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.blue.shade700,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        if (selectedAvailable.isNotEmpty)
                          ElevatedButton.icon(
                            onPressed: _isSubmitting
                                ? null
                                : () => _handleBatchOutOfOrder(selectedAvailable),
                            icon: const Icon(Icons.build_circle_outlined, size: 16),
                            label: Text(
                              'Out of Order (${selectedAvailable.length})',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.orange.shade800,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        if (selectedBlocked.isNotEmpty)
                          ElevatedButton.icon(
                            onPressed: _isSubmitting
                                ? null
                                : () => _handleBatchUnblock(selectedBlocked),
                            icon: const Icon(Icons.check_circle_outline, size: 16),
                            label: Text(
                              'Make Available (${selectedBlocked.length})',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.green.shade700,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        if (selectedBooked.isNotEmpty)
                          ElevatedButton.icon(
                            onPressed: _isSubmitting
                                ? null
                                : () => _handleBatchCancelReservations(selectedBooked),
                            icon: const Icon(Icons.cancel_outlined, size: 16),
                            label: Text(
                              'Cancel Booking (${selectedBooked.length})',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.red.shade600,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildLegendItem(String label, Color bgColor, Color borderColor) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: bgColor,
            border: Border.all(color: borderColor, width: 1.5),
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Colors.grey.shade700,
          ),
        ),
      ],
    );
  }

  Widget _buildTimeSlots() {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        childAspectRatio: 1.85,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: _allSlots.length,
      itemBuilder: (context, index) {
        final time = _allSlots[index];
        final isPast = _isPastSlot(index);
        final status = _getSlotStatus(time);
        final isSelected = _selectedTimes.contains(time);

        Color bgColor = AppColors.softWhite;
        Color textColor = AppColors.richBlack;
        Color borderColor = Colors.grey.shade300;
        String badgeText = 'Available';
        Color? badgeBg;
        Color badgeTextColor = AppColors.primaryGreen;

        if (status == 'booked') {
          bgColor = isPast ? Colors.red.shade50.withOpacity(0.5) : Colors.red.shade50;
          textColor = isPast ? Colors.red.shade300 : Colors.red.shade700;
          borderColor = isPast ? Colors.red.shade100 : Colors.red.shade300;
          badgeText = 'Booked';
          badgeBg = isPast ? Colors.red.shade100 : Colors.red.shade600;
          badgeTextColor = isPast ? Colors.red.shade400 : Colors.white;
        } else if (status == 'held') {
          bgColor = Colors.amber.shade50;
          textColor = Colors.amber.shade900;
          borderColor = Colors.amber.shade300;
          badgeText = 'On Hold';
          badgeBg = Colors.amber.shade700;
          badgeTextColor = Colors.white;
        } else if (status == 'offline') {
          bgColor = isPast ? Colors.blue.shade50.withOpacity(0.5) : Colors.blue.shade50;
          textColor = isPast ? Colors.blue.shade300 : Colors.blue.shade800;
          borderColor = isPast ? Colors.blue.shade100 : Colors.blue.shade300;
          badgeText = 'Offline';
          badgeBg = isPast ? Colors.blue.shade100 : Colors.blue.shade700;
          badgeTextColor = isPast ? Colors.blue.shade400 : Colors.white;
        } else if (status == 'out_of_order') {
          bgColor = isPast ? Colors.orange.shade50.withOpacity(0.5) : Colors.orange.shade50;
          textColor = isPast ? Colors.orange.shade300 : Colors.orange.shade800;
          borderColor = isPast ? Colors.orange.shade100 : Colors.orange.shade300;
          badgeText = 'Out of Order';
          badgeBg = isPast ? Colors.orange.shade100 : Colors.orange.shade700;
          badgeTextColor = isPast ? Colors.orange.shade400 : Colors.white;
        } else if (isPast) {
          bgColor = Colors.grey.shade100;
          textColor = Colors.grey.shade400;
          borderColor = Colors.grey.shade200;
          badgeText = 'Passed';
          badgeBg = null;
          badgeTextColor = Colors.grey.shade400;
        } else {
          bgColor = AppColors.softWhite;
          textColor = AppColors.richBlack;
          borderColor = Colors.grey.shade300;
          badgeText = 'Available';
          badgeBg = null;
          badgeTextColor = AppColors.primaryGreen;
        }

        if (isSelected) {
          borderColor = AppColors.primaryGreen;
          if (status == 'available') {
            bgColor = AppColors.primaryGreen.withOpacity(0.10);
          }
        }

        return InkWell(
          onTap: isPast || _isSubmitting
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
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: double.infinity,
                height: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                decoration: BoxDecoration(
                  color: bgColor,
                  border: Border.all(
                    color: borderColor,
                    width: isSelected ? 2.2 : (status != 'available' ? 1.5 : 1.0),
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      time,
                      style: TextStyle(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 3),
                    badgeBg != null
                        ? Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: badgeBg,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              badgeText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: badgeTextColor,
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.2,
                              ),
                            ),
                          )
                        : Text(
                            badgeText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: badgeTextColor,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ],
                ),
              ),
              if (isSelected)
                Positioned(
                  top: -5,
                  right: -5,
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: AppColors.primaryGreen,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                    child: const Icon(Icons.check, size: 11, color: Colors.white),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
