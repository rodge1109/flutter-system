import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:table_calendar/table_calendar.dart';
import '../models/coach_model.dart';
import '../models/service_model.dart';
import '../services/api_service.dart';
import '../theme/app_colors.dart';

class CoachBookingScreen extends StatefulWidget {
  final CoachModel? coach;
  final String? slug;

  const CoachBookingScreen({super.key, this.coach, this.slug});

  @override
  State<CoachBookingScreen> createState() => _CoachBookingScreenState();
}

class _CoachBookingScreenState extends State<CoachBookingScreen> {
  final ApiService _apiService = ApiService();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _venueCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _refCtrl = TextEditingController();

  CoachModel? _coach;
  bool _isLoadingCoach = true;
  String? _loadError;

  CoachSessionOption? _selectedSession;
  DateTime _focusedDay = DateTime.now();
  DateTime _selectedDay = DateTime.now();

  List<String> _availableSlots = [];
  List<String> _bookedSlots = [];
  List<String> _offlineSlots = [];
  bool _isLoadingSlots = false;

  // Student Reviews & Ratings state
  List<CoachReviewModel> _reviews = [];
  double _avgRating = 0.0;
  int _reviewCount = 0;
  Map<int, int> _ratingDistribution = {5: 0, 4: 0, 3: 0, 2: 0, 1: 0};
  bool _isLoadingReviews = false;
  bool _showAllReviews = false;

  final Set<String> _selectedTimes = {};
  String _paymentMethod = 'GCASH';
  Uint8List? _receiptBytes;
  String? _receiptUrl;
  bool _isUploadingReceipt = false;
  bool _isSubmitting = false;

  final List<String> _allSlots = List.generate(24, (i) {
    final h = i % 12 == 0 ? 12 : i % 12;
    final ampm = i < 12 ? 'AM' : 'PM';
    return '$h:00 $ampm';
  });

  @override
  void initState() {
    super.initState();
    _initScreen();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _venueCtrl.dispose();
    _notesCtrl.dispose();
    _refCtrl.dispose();
    super.dispose();
  }

  Future<void> _initScreen() async {
    final prefs = await SharedPreferences.getInstance();
    final userStr = prefs.getString('user');
    if (userStr != null) {
      try {
        final u = json.decode(userStr);
        _nameCtrl.text = (u['full_name'] ?? u['name'] ?? '').toString();
        _phoneCtrl.text = (u['phone_number'] ?? u['phone'] ?? '').toString();
        _emailCtrl.text = (u['email'] ?? '').toString();
      } catch (_) {}
    }

    CoachModel? resolved = widget.coach;
    if (resolved == null && widget.slug != null && widget.slug!.trim().isNotEmpty) {
      resolved = await _apiService.fetchCoachBySlug(widget.slug!);
    }

    if (!mounted) return;
    if (resolved == null) {
      setState(() {
        _isLoadingCoach = false;
        _loadError = 'Coach profile not found or currently unavailable.';
      });
      return;
    }

    setState(() {
      _coach = resolved;
      _avgRating = resolved!.avgRating;
      _reviewCount = resolved.reviewCount;
      _selectedSession = resolved.sessionOptions.isNotEmpty ? resolved.sessionOptions.first : null;
      if (resolved.preferredVenues.isNotEmpty) {
        _venueCtrl.text = resolved.preferredVenues.split(',').first.trim();
      }
      _isLoadingCoach = false;
    });

    await Future.wait([
      _fetchSlotsForDate(_selectedDay),
      _fetchReviews(),
    ]);
  }

  Future<void> _fetchReviews() async {
    if (_coach == null) return;
    setState(() => _isLoadingReviews = true);
    final res = await _apiService.fetchCoachReviews(_coach!.id);
    if (!mounted) return;
    setState(() {
      _avgRating = (res['avgRating'] as double?) ?? 0.0;
      _reviewCount = (res['reviewCount'] as int?) ?? 0;
      _ratingDistribution = Map<int, int>.from(res['distribution'] as Map? ?? {5: 0, 4: 0, 3: 0, 2: 0, 1: 0});
      _reviews = List<CoachReviewModel>.from(res['reviews'] as List? ?? []);
      _isLoadingReviews = false;
    });
  }

  String _formatDate(DateTime d) {
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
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

  bool _isSlotWithinCoachHours(int hourIndex) {
    if (_coach == null) return true;
    final openH = parseHourValue(_coach!.openTime, 6);
    int closeH = parseHourValue(_coach!.closeTime, 21);
    if (_coach!.closeTime.contains(':')) {
      final parts = _coach!.closeTime.split(':');
      if (parts.length > 1 && (int.tryParse(parts[1]) ?? 0) > 0 && closeH < 24) {
        closeH += 1;
      }
    }
    if (closeH == 0) closeH = 24;
    if (closeH > openH) return hourIndex >= openH && hourIndex < closeH;
    if (closeH < openH) return hourIndex >= openH || hourIndex < closeH;
    return true;
  }

  bool _isDayAvailable(DateTime day) {
    if (_coach == null || _coach!.availableDays.isEmpty) return true;
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final dayName = names[day.weekday - 1].toLowerCase();
    return _coach!.availableDays.any((d) => d.trim().toLowerCase().startsWith(dayName));
  }

  Future<void> _pickReceipt() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery, imageQuality: 75);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    setState(() {
      _receiptBytes = bytes;
      _isUploadingReceipt = true;
    });
    final url = await _apiService.uploadImageToCloudinary(picked);
    if (!mounted) return;
    setState(() {
      _receiptUrl = url;
      _isUploadingReceipt = false;
    });
  }

  double get _sessionSubtotal {
    final price = _selectedSession?.price ?? 500.0;
    return price * _selectedTimes.length;
  }

  double get _serviceFee {
    if (_selectedTimes.isEmpty) return 0.0;
    return _coach?.serviceFee ?? 50.0;
  }

  double get _grandTotal => _sessionSubtotal + _serviceFee;

  Future<void> _submitBooking() async {
    if (_coach == null || _selectedSession == null) return;
    if (_selectedTimes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select at least one time slot.')),
      );
      return;
    }
    if (_nameCtrl.text.trim().isEmpty || _phoneCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter your Full Name and Phone Number.')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    String proof = '';
    if (_refCtrl.text.trim().isNotEmpty && _receiptUrl != null) {
      proof = 'REF: ${_refCtrl.text.trim()} | $_receiptUrl';
    } else if (_receiptUrl != null) {
      proof = _receiptUrl!;
    } else if (_refCtrl.text.trim().isNotEmpty) {
      proof = 'REF: ${_refCtrl.text.trim()}';
    }

    final orderedTimes = _allSlots.where((t) => _selectedTimes.contains(t)).toList();
    final res = await _apiService.bookCoachSession(_coach!.id, {
      'playerName': _nameCtrl.text.trim(),
      'playerEmail': _emailCtrl.text.trim(),
      'playerPhone': _phoneCtrl.text.trim(),
      'sessionName': _selectedSession!.name,
      'sessionPrice': _selectedSession!.price,
      'preferredDate': _formatDate(_selectedDay),
      'preferredTimes': orderedTimes,
      'preferredVenue': _venueCtrl.text.trim(),
      'notes': _notesCtrl.text.trim(),
      'paymentMethod': _paymentMethod,
      'proofOfPayment': proof,
    });

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (res['success'] == true) {
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              const Icon(Icons.check_circle, color: AppColors.primaryGreen),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Coaching Session Requested!',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Coach: ${_coach!.fullName}', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
              Text('Session: ${_selectedSession!.name}', style: GoogleFonts.outfit()),
              Text('Date: ${_formatDate(_selectedDay)}', style: GoogleFonts.outfit()),
              Text('Time: ${orderedTimes.join(', ')}', style: GoogleFonts.outfit()),
              const SizedBox(height: 8),
              Text(
                'Total Paid/Due: ₱${_grandTotal.toStringAsFixed(2)} (incl. ₱${_serviceFee.toStringAsFixed(2)} service fee)',
                style: GoogleFonts.poppins(fontWeight: FontWeight.bold, color: AppColors.primaryGreen, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Text(
                'Your booking is pending confirmation from the coach.',
                style: GoogleFonts.outfit(fontSize: 12, color: Colors.grey.shade600),
              ),
            ],
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryGreen,
                foregroundColor: Colors.white,
              ),
              child: const Text('Done'),
            ),
          ],
        ),
      );
      _refCtrl.clear();
      _notesCtrl.clear();
      setState(() {
        _receiptBytes = null;
        _receiptUrl = null;
      });
      _fetchSlotsForDate(_selectedDay);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message'] ?? 'Booking failed. Please try again.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      _fetchSlotsForDate(_selectedDay);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoadingCoach) {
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
          title: const Text('Coach Profile', style: TextStyle(color: AppColors.richBlack)),
          iconTheme: const IconThemeData(color: AppColors.richBlack),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.person_off_outlined, size: 56, color: Colors.grey.shade400),
                const SizedBox(height: 12),
                Text(
                  _loadError ?? 'Coach not found.',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 16),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      );
    }

    final coach = _coach!;
    final dayAvailable = _isDayAvailable(_selectedDay);

    return Scaffold(
      backgroundColor: AppColors.creamWhite,
      appBar: AppBar(
        backgroundColor: AppColors.softWhite,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.richBlack),
        title: Text(
          coach.fullName,
          style: GoogleFonts.poppins(color: AppColors.richBlack, fontWeight: FontWeight.w700, fontSize: 17),
        ),
        actions: [
          IconButton(
            tooltip: 'Copy Coach Page Link',
            icon: const Icon(Icons.link_rounded, color: AppColors.primaryGreen),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: coach.shareUrl));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Copied: ${coach.shareUrl}')),
              );
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Coach Hero Profile Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.softWhite,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 34,
                      backgroundColor: AppColors.primaryGreen.withOpacity(0.12),
                      backgroundImage: coach.photoUrl.startsWith('http') ? NetworkImage(coach.photoUrl) : null,
                      child: !coach.photoUrl.startsWith('http')
                          ? Text(
                              coach.fullName.isNotEmpty ? coach.fullName[0].toUpperCase() : 'C',
                              style: GoogleFonts.poppins(
                                fontWeight: FontWeight.bold,
                                fontSize: 26,
                                color: AppColors.primaryGreen,
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  coach.fullName,
                                  style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 18),
                                ),
                              ),
                              if (coach.isVerified) ...[
                                const SizedBox(width: 6),
                                Icon(Icons.verified, size: 18, color: Colors.blue.shade600),
                              ],
                            ],
                          ),
                          Text(
                            coach.headline,
                            style: GoogleFonts.outfit(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primaryGreen,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'picklebook-ph.com/coaches/${coach.slug}',
                            style: GoogleFonts.outfit(fontSize: 11, color: Colors.grey.shade600),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (_reviewCount > 0)
                      _infoPill(
                        Icons.star_rounded,
                        '${_avgRating.toStringAsFixed(1)} ($_reviewCount review${_reviewCount == 1 ? '' : 's'})',
                        const Color(0xFFD97706),
                      ),
                    if (coach.duprRating.isNotEmpty)
                      _infoPill(Icons.emoji_events_outlined, 'DUPR ${coach.duprRating}', Colors.amber.shade800),
                    if (coach.location.isNotEmpty)
                      _infoPill(Icons.location_on_outlined, coach.location, AppColors.primaryGreen),
                    if (coach.certifications.isNotEmpty)
                      _infoPill(Icons.workspace_premium_outlined, coach.certifications, Colors.indigo.shade700),
                  ],
                ),
                if (coach.preferredVenues.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Preferred Venues: ${coach.preferredVenues}',
                    style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.richBlack),
                  ),
                ],
                if (coach.bio.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    coach.bio,
                    style: GoogleFonts.outfit(fontSize: 13, color: Colors.grey.shade700, height: 1.4),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 18),
          Text(
            '1. Select Session Option',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 15, color: AppColors.richBlack),
          ),
          const SizedBox(height: 8),
          ...coach.sessionOptions.map((opt) {
            final selected = _selectedSession?.name == opt.name;
            return GestureDetector(
              onTap: () => setState(() => _selectedSession = opt),
              child: Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: selected ? AppColors.primaryGreen.withOpacity(0.08) : AppColors.softWhite,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: selected ? AppColors.primaryGreen : Colors.grey.shade300,
                    width: selected ? 2 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      selected ? Icons.radio_button_checked : Icons.radio_button_off,
                      color: selected ? AppColors.primaryGreen : Colors.grey,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            opt.name,
                            style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 14),
                          ),
                          if (opt.description.isNotEmpty)
                            Text(
                              opt.description,
                              style: GoogleFonts.outfit(fontSize: 12, color: Colors.grey.shade600),
                            ),
                          Text(
                            'Up to ${opt.maxPlayers} player${opt.maxPlayers > 1 ? 's' : ''} • ${opt.durationMins} mins/slot',
                            style: GoogleFonts.outfit(fontSize: 11, color: Colors.grey.shade500),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '₱${opt.price.toStringAsFixed(0)}/hr',
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: AppColors.primaryGreen,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),

          const SizedBox(height: 16),
          Text(
            '2. Select Date & Available Time',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 15, color: AppColors.richBlack),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: AppColors.softWhite,
              borderRadius: BorderRadius.circular(16),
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
              calendarStyle: CalendarStyle(
                selectedDecoration: const BoxDecoration(color: Color(0xFFE2F999), shape: BoxShape.circle),
                selectedTextStyle: const TextStyle(color: AppColors.richBlack, fontWeight: FontWeight.bold),
                todayDecoration: BoxDecoration(color: Colors.grey.shade200, shape: BoxShape.circle),
                todayTextStyle: const TextStyle(color: AppColors.richBlack),
              ),
              headerStyle: const HeaderStyle(formatButtonVisible: false, titleCentered: true),
            ),
          ),
          const SizedBox(height: 12),

          if (_isLoadingSlots)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator(color: AppColors.primaryGreen)),
            )
          else if (!dayAvailable && _availableSlots.isEmpty && _bookedSlots.isEmpty && _offlineSlots.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.orange.shade200),
              ),
              child: Text(
                'No open timeslots on this date yet. Try another date on the calendar.',
                style: GoogleFonts.outfit(fontSize: 13, color: Colors.orange.shade900, fontWeight: FontWeight.w600),
              ),
            )
          else
            _buildSlotsGrid(),

          if (_selectedTimes.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              '3. Your Details & Payment',
              style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 15, color: AppColors.richBlack),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.softWhite,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _inputField('Full Name *', _nameCtrl),
                  const SizedBox(height: 10),
                  _inputField('Phone Number *', _phoneCtrl, keyboardType: TextInputType.phone),
                  const SizedBox(height: 10),
                  _inputField('Email', _emailCtrl, keyboardType: TextInputType.emailAddress),
                  const SizedBox(height: 10),
                  _inputField('Preferred Court / Venue', _venueCtrl),
                  const SizedBox(height: 10),
                  _inputField('Notes / Skill Focus (Optional)', _notesCtrl, maxLines: 2),
                  const SizedBox(height: 14),

                  // Payment Info from Coach
                  if (coach.gcashNumber.isNotEmpty || coach.paymayaNumber.isNotEmpty || coach.qrCodeUrl.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.primaryGreen.withOpacity(0.06),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.primaryGreen.withOpacity(0.25)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Coach Payment Details',
                            style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 13, color: AppColors.primaryGreen),
                          ),
                          const SizedBox(height: 4),
                          if (coach.gcashNumber.isNotEmpty)
                            Text('GCash: ${coach.gcashNumber}', style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w600)),
                          if (coach.paymayaNumber.isNotEmpty)
                            Text('Maya: ${coach.paymayaNumber}', style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w600)),
                          if (coach.bankAccount.isNotEmpty)
                            Text('Bank: ${coach.bankAccountName} - ${coach.bankAccount}', style: GoogleFonts.outfit(fontSize: 13)),
                          if (coach.paymentInstructions.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(coach.paymentInstructions, style: GoogleFonts.outfit(fontSize: 12, color: Colors.grey.shade700)),
                            ),
                          if (coach.qrCodeUrl.startsWith('http')) ...[
                            const SizedBox(height: 8),
                            Center(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.network(coach.qrCodeUrl, height: 180, fit: BoxFit.contain),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  DropdownButtonFormField<String>(
                    value: _paymentMethod,
                    decoration: InputDecoration(
                      labelText: 'Payment Method',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'GCASH', child: Text('GCash')),
                      DropdownMenuItem(value: 'MAYA', child: Text('Maya')),
                      DropdownMenuItem(value: 'BANK', child: Text('Bank Transfer')),
                      DropdownMenuItem(value: 'CASH', child: Text('Pay On-Site (Cash)')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _paymentMethod = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  _inputField('Payment Reference # (Optional)', _refCtrl),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: _isUploadingReceipt ? null : _pickReceipt,
                    icon: _isUploadingReceipt
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.upload_file_rounded),
                    label: Text(_receiptUrl != null ? 'Receipt Uploaded ✓ (Tap to change)' : 'Upload Payment Receipt (Optional)'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primaryGreen,
                      side: const BorderSide(color: AppColors.primaryGreen),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  if (_receiptBytes != null) ...[
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.memory(_receiptBytes!, height: 120, fit: BoxFit.cover),
                    ),
                  ],
                  const Divider(height: 24),
                  _summaryRow('Session (${_selectedTimes.length} hr)', '₱${_sessionSubtotal.toStringAsFixed(2)}'),
                  const SizedBox(height: 4),
                  _summaryRow('PickleBook Service Fee', '₱${_serviceFee.toStringAsFixed(2)}'),
                  const SizedBox(height: 6),
                  _summaryRow('Total Due', '₱${_grandTotal.toStringAsFixed(2)}', bold: true),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: _isSubmitting ? null : _submitBooking,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryGreen,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: _isSubmitting
                          ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                          : Text(
                              'Confirm Coaching Booking • ₱${_grandTotal.toStringAsFixed(2)}',
                              style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 14),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 28),
          _buildReviewsSection(coach),
          const SizedBox(height: 36),
        ],
      ),
    );
  }

  Widget _buildSlotsGrid() {
    final now = DateTime.now();
    final isToday = isSameDay(_selectedDay, now);
    final visibleIndices = <int>[];
    for (int i = 0; i < 24; i++) {
      final t = _allSlots[i];
      if (_isSlotWithinCoachHours(i) || _availableSlots.contains(t) || _bookedSlots.contains(t) || _offlineSlots.contains(t)) {
        visibleIndices.add(i);
      }
    }

    final hasAnyOpenSlot = visibleIndices.any((hourIndex) {
      final time = _allSlots[hourIndex];
      final isPast = isToday && (hourIndex < now.hour || (hourIndex == now.hour && now.minute > 0));
      return !isPast && _availableSlots.contains(time) && !_bookedSlots.contains(time) && !_offlineSlots.contains(time);
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!hasAnyOpenSlot)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.orange.shade200),
            ),
            child: Text(
              'No available timeslots opened by the coach on this date yet. Check another date on the calendar.',
              style: GoogleFonts.outfit(fontSize: 12, color: Colors.orange.shade900, fontWeight: FontWeight.w600),
            ),
          ),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            childAspectRatio: 1.9,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
          ),
          itemCount: visibleIndices.length,
          itemBuilder: (context, idx) {
            final hourIndex = visibleIndices[idx];
            final time = _allSlots[hourIndex];
            final isPast = isToday && (hourIndex < now.hour || (hourIndex == now.hour && now.minute > 0));
            final isBooked = _bookedSlots.contains(time) || _offlineSlots.contains(time);
            final isOpen = _availableSlots.contains(time);
            final isUnavailable = !isOpen && !isBooked;
            final isDisabled = isPast || isBooked || isUnavailable;
            final isSelected = _selectedTimes.contains(time);

            String subLabel = '₱${(_selectedSession?.price ?? 500).toStringAsFixed(0)}';
            Color subColor = AppColors.primaryGreen;
            if (isPast) {
              subLabel = 'PASSED';
              subColor = Colors.grey.shade400;
            } else if (isBooked) {
              subLabel = 'Booked';
              subColor = Colors.red.shade600;
            } else if (isUnavailable) {
              subLabel = 'Unavailable';
              subColor = Colors.grey.shade500;
            }

            return InkWell(
              onTap: isDisabled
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
                  color: isSelected
                      ? AppColors.accentLime
                      : (isDisabled ? Colors.grey.shade100 : AppColors.softWhite),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isSelected
                        ? AppColors.primaryGreen
                        : (isBooked ? Colors.red.shade200 : Colors.grey.shade300),
                    width: isSelected ? 2 : 1,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      time,
                      style: GoogleFonts.outfit(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: isDisabled ? Colors.grey.shade400 : AppColors.richBlack,
                      ),
                    ),
                    Text(
                      subLabel,
                      style: GoogleFonts.outfit(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: isSelected ? AppColors.richBlack : subColor,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _infoPill(IconData icon, String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              style: GoogleFonts.outfit(fontSize: 11, fontWeight: FontWeight.w600, color: color),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _inputField(String label, TextEditingController ctrl, {TextInputType? keyboardType, int maxLines = 1}) {
    return TextField(
      controller: ctrl,
      keyboardType: keyboardType,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: label,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      ),
    );
  }

  Widget _summaryRow(String label, String value, {bool bold = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: GoogleFonts.outfit(
            fontSize: bold ? 15 : 13,
            fontWeight: bold ? FontWeight.bold : FontWeight.w500,
            color: bold ? AppColors.richBlack : Colors.grey.shade700,
          ),
        ),
        Text(
          value,
          style: GoogleFonts.poppins(
            fontSize: bold ? 16 : 13,
            fontWeight: FontWeight.bold,
            color: bold ? AppColors.primaryGreen : AppColors.richBlack,
          ),
        ),
      ],
    );
  }

  // ==================== PROFESSIONAL REVIEWS & RATINGS SECTION ====================

  String _formatReviewDate(DateTime? dt) {
    if (dt == null) return 'Recent';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final local = dt.toLocal();
    return '${months[local.month - 1]} ${local.day}, ${local.year}';
  }

  String _ratingDescriptor(int stars) {
    switch (stars) {
      case 1:
        return 'Needs Improvement';
      case 2:
        return 'Fair';
      case 3:
        return 'Good';
      case 4:
        return 'Great Coach';
      case 5:
      default:
        return 'Outstanding!';
    }
  }

  Widget _buildStarRow(double rating, {double size = 15}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (i) {
        final full = rating >= i + 1;
        final half = !full && rating >= i + 0.5;
        return Icon(
          full ? Icons.star_rounded : (half ? Icons.star_half_rounded : Icons.star_outline_rounded),
          size: size,
          color: (full || half) ? const Color(0xFFF59E0B) : Colors.grey.shade300,
        );
      }),
    );
  }

  Future<void> _showWriteReviewModal(CoachModel coach) async {
    int selectedStars = 5;
    final reviewerNameCtrl = TextEditingController(text: _nameCtrl.text);
    final reviewerEmailCtrl = TextEditingController(text: _emailCtrl.text);
    final commentCtrl = TextEditingController();
    bool isSubmittingReview = false;
    String? formError;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
              child: Container(
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.grey.shade300,
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 20,
                            backgroundColor: AppColors.primaryGreen.withValues(alpha: 0.12),
                            backgroundImage: coach.photoUrl.startsWith('http') ? NetworkImage(coach.photoUrl) : null,
                            child: !coach.photoUrl.startsWith('http')
                                ? Text(
                                    coach.fullName.isNotEmpty ? coach.fullName[0].toUpperCase() : 'C',
                                    style: GoogleFonts.poppins(fontWeight: FontWeight.bold, color: AppColors.primaryGreen),
                                  )
                                : null,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Rate & Review ${coach.fullName}',
                                  style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 16, color: AppColors.richBlack),
                                ),
                                Text(
                                  'Share your coaching experience with other players',
                                  style: GoogleFonts.outfit(fontSize: 12, color: Colors.grey.shade600),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close, size: 20),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFFDE68A)),
                        ),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: List.generate(5, (i) {
                                final starVal = i + 1;
                                final active = starVal <= selectedStars;
                                return GestureDetector(
                                  onTap: () => setModalState(() => selectedStars = starVal),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 4),
                                    child: Icon(
                                      active ? Icons.star_rounded : Icons.star_outline_rounded,
                                      size: 38,
                                      color: active ? const Color(0xFFF59E0B) : Colors.grey.shade400,
                                    ),
                                  ),
                                );
                              }),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '$selectedStars.0 • ${_ratingDescriptor(selectedStars)}',
                              style: GoogleFonts.poppins(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFFB45309),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: reviewerNameCtrl,
                        decoration: InputDecoration(
                          labelText: 'Your Name *',
                          prefixIcon: const Icon(Icons.person_outline, size: 18),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: reviewerEmailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(
                          labelText: 'Your Email (optional — shows Verified Student badge)',
                          prefixIcon: const Icon(Icons.email_outlined, size: 18),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: commentCtrl,
                        maxLines: 4,
                        maxLength: 500,
                        decoration: InputDecoration(
                          labelText: 'Your Review *',
                          hintText: 'How was the coaching style, drills, feedback, and communication?',
                          alignLabelWithHint: true,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          contentPadding: const EdgeInsets.all(12),
                        ),
                      ),
                      if (formError != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          formError!,
                          style: GoogleFonts.outfit(fontSize: 12, color: Colors.redAccent, fontWeight: FontWeight.w600),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        decoration: BoxDecoration(
                          color: Colors.teal.shade50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.teal.shade100),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.verified_user_outlined, size: 16, color: Colors.teal.shade800),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'All reviews are moderated and will appear publicly once approved by the coach.',
                                style: GoogleFonts.outfit(fontSize: 11, color: Colors.teal.shade900, fontWeight: FontWeight.w500),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton(
                          onPressed: isSubmittingReview
                              ? null
                              : () async {
                                  final name = reviewerNameCtrl.text.trim();
                                  final comment = commentCtrl.text.trim();
                                  if (name.length < 2) {
                                    setModalState(() => formError = 'Please enter your name (at least 2 characters).');
                                    return;
                                  }
                                  if (comment.length < 5) {
                                    setModalState(() => formError = 'Please write at least 5 characters in your review.');
                                    return;
                                  }
                                  setModalState(() {
                                    formError = null;
                                    isSubmittingReview = true;
                                  });
                                  final res = await _apiService.submitCoachReview(
                                    coach.id,
                                    studentName: name,
                                    studentEmail: reviewerEmailCtrl.text.trim(),
                                    rating: selectedStars,
                                    comment: comment,
                                  );
                                  if (!ctx.mounted) return;
                                  if (res['success'] == true) {
                                    Navigator.pop(ctx);
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            res['message']?.toString() ?? 'Review submitted! It will appear once approved by the coach.',
                                          ),
                                          backgroundColor: AppColors.primaryGreen,
                                          behavior: SnackBarBehavior.floating,
                                          duration: const Duration(seconds: 4),
                                        ),
                                      );
                                    }
                                  } else {
                                    setModalState(() {
                                      isSubmittingReview = false;
                                      formError = res['message']?.toString() ?? 'Failed to submit review.';
                                    });
                                  }
                                },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryGreen,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          child: isSubmittingReview
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                )
                              : Text(
                                  'Submit Review for Approval',
                                  style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 14),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    reviewerNameCtrl.dispose();
    reviewerEmailCtrl.dispose();
    commentCtrl.dispose();
  }

  Widget _buildReviewsSection(CoachModel coach) {
    final visibleReviews = _showAllReviews ? _reviews : _reviews.take(3).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                const Icon(Icons.reviews_outlined, size: 20, color: AppColors.deepTeal),
                const SizedBox(width: 8),
                Text(
                  'Student Reviews',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 16, color: AppColors.richBlack),
                ),
              ],
            ),
            ElevatedButton.icon(
              onPressed: () => _showWriteReviewModal(coach),
              icon: const Icon(Icons.rate_review_outlined, size: 15),
              label: const Text('Write a Review', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.deepTeal,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Rating Summary Overview Card
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppColors.softWhite,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.grey.shade200),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              // Left Big Score
              SizedBox(
                width: 108,
                child: Column(
                  children: [
                    Text(
                      _reviewCount > 0 ? _avgRating.toStringAsFixed(1) : '—',
                      style: GoogleFonts.poppins(
                        fontSize: 36,
                        fontWeight: FontWeight.w800,
                        height: 1.0,
                        color: AppColors.richBlack,
                      ),
                    ),
                    const SizedBox(height: 6),
                    _buildStarRow(_avgRating, size: 16),
                    const SizedBox(height: 6),
                    Text(
                      _reviewCount > 0
                          ? '$_reviewCount review${_reviewCount == 1 ? '' : 's'}'
                          : 'No reviews yet',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.outfit(fontSize: 11, color: Colors.grey.shade600, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              Container(
                height: 82,
                width: 1,
                color: Colors.grey.shade200,
                margin: const EdgeInsets.symmetric(horizontal: 14),
              ),
              // Right Star Breakdown Bars (5 -> 1)
              Expanded(
                child: Column(
                  children: [5, 4, 3, 2, 1].map((star) {
                    final count = _ratingDistribution[star] ?? 0;
                    final pct = _reviewCount > 0 ? (count / _reviewCount) : 0.0;
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2.5),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 12,
                            child: Text(
                              '$star',
                              style: GoogleFonts.outfit(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.richBlack),
                            ),
                          ),
                          const Icon(Icons.star_rounded, size: 12, color: Color(0xFFF59E0B)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: pct,
                                minHeight: 7,
                                backgroundColor: Colors.grey.shade200,
                                valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFF59E0B)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 22,
                            child: Text(
                              '$count',
                              textAlign: TextAlign.right,
                              style: GoogleFonts.outfit(fontSize: 11, color: Colors.grey.shade600, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Approved Reviews List / Empty State
        if (_isLoadingReviews)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(child: CircularProgressIndicator(color: AppColors.primaryGreen, strokeWidth: 2.5)),
          )
        else if (_reviews.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 18),
            decoration: BoxDecoration(
              color: AppColors.softWhite,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: AppColors.primaryGreen.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.chat_bubble_outline_rounded, color: AppColors.primaryGreen, size: 22),
                ),
                const SizedBox(height: 10),
                Text(
                  'Be the first to review ${coach.fullName}',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 14, color: AppColors.richBlack),
                ),
                const SizedBox(height: 4),
                Text(
                  'Trained with this coach? Share your rating and feedback to help fellow players.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.outfit(fontSize: 12, color: Colors.grey.shade600, height: 1.4),
                ),
              ],
            ),
          )
        else ...[
          ...visibleReviews.map((r) => _buildReviewCard(r, coach.fullName)),
          if (_reviews.length > 3)
            Center(
              child: TextButton.icon(
                onPressed: () => setState(() => _showAllReviews = !_showAllReviews),
                icon: Icon(_showAllReviews ? Icons.expand_less : Icons.expand_more, size: 18),
                label: Text(
                  _showAllReviews ? 'Show fewer reviews' : 'View all ${_reviews.length} reviews',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                style: TextButton.styleFrom(foregroundColor: AppColors.deepTeal),
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildReviewCard(CoachReviewModel review, String coachName) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppColors.softWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.025),
            blurRadius: 6,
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
                radius: 18,
                backgroundColor: AppColors.deepTeal.withValues(alpha: 0.12),
                child: Text(
                  review.studentName.isNotEmpty ? review.studentName[0].toUpperCase() : 'S',
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: AppColors.deepTeal,
                  ),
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
                            review.studentName,
                            style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 13, color: AppColors.richBlack),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (review.isVerifiedStudent) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.green.shade50,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Colors.green.shade200),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.verified_rounded, size: 11, color: Colors.green.shade700),
                                const SizedBox(width: 3),
                                Text(
                                  'Verified',
                                  style: GoogleFonts.outfit(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.green.shade800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        _buildStarRow(review.rating.toDouble(), size: 14),
                        const SizedBox(width: 8),
                        Text(
                          _formatReviewDate(review.createdAt),
                          style: GoogleFonts.outfit(fontSize: 11, color: Colors.grey.shade500),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            review.comment,
            style: GoogleFonts.outfit(
              fontSize: 13,
              color: Colors.grey.shade800,
              height: 1.5,
            ),
          ),
          if (review.coachReply.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: BoxDecoration(
                color: AppColors.primaryGreen.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(12),
                border: Border(
                  left: BorderSide(color: AppColors.primaryGreen, width: 3),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Reply from $coachName',
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primaryGreen,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    review.coachReply,
                    style: GoogleFonts.outfit(fontSize: 12, color: Colors.grey.shade800, height: 1.45),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

