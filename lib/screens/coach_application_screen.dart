import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/coach_model.dart';
import '../services/api_service.dart';
import '../theme/app_colors.dart';
import 'coaches_directory_screen.dart';

class CoachApplicationScreen extends StatefulWidget {
  final String userEmail;
  final CoachModel? existingCoach;
  final bool isDirectLink;

  const CoachApplicationScreen({
    super.key,
    this.userEmail = '',
    this.existingCoach,
    this.isDirectLink = false,
  });

  @override
  State<CoachApplicationScreen> createState() => _CoachApplicationScreenState();
}

class _CoachApplicationScreenState extends State<CoachApplicationScreen> {
  static const Set<String> _reservedSlugs = {
    'register',
    'apply',
    'signup',
    'dashboard',
    'admin',
    'login',
    'coaches',
    'coach',
  };

  final _formKey = GlobalKey<FormState>();
  final ApiService _apiService = ApiService();

  final _emailCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _slugCtrl = TextEditingController();
  final _headlineCtrl = TextEditingController(text: 'Certified Pickleball Coach');
  final _bioCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  final _venuesCtrl = TextEditingController();
  final _duprCtrl = TextEditingController();
  final _certsCtrl = TextEditingController();
  final _openTimeCtrl = TextEditingController(text: '06:00');
  final _closeTimeCtrl = TextEditingController(text: '21:00');
  final _gcashCtrl = TextEditingController();
  final _mayaCtrl = TextEditingController();
  final _bankCtrl = TextEditingController();
  final _bankNameCtrl = TextEditingController();
  final _payInstCtrl = TextEditingController();

  String _photoUrl = '';
  String _qrUrl = '';
  bool _isUploadingPhoto = false;
  bool _isUploadingQr = false;
  bool _isSaving = false;
  bool _submittedSuccess = false;
  String _submittedSlug = '';
  CoachModel? _activeCoach;

  final List<String> _allWeekDays = const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  List<String> _selectedDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  List<CoachSessionOption> _sessions = [];

  @override
  void initState() {
    super.initState();
    _activeCoach = widget.existingCoach;
    _initFields();
  }

  void _populateFromCoach(CoachModel c) {
    _emailCtrl.text = c.ownerEmail;
    _nameCtrl.text = c.fullName;
    _slugCtrl.text = c.slug;
    _headlineCtrl.text = c.headline;
    _bioCtrl.text = c.bio;
    _locationCtrl.text = c.location;
    _venuesCtrl.text = c.preferredVenues;
    _duprCtrl.text = c.duprRating;
    _certsCtrl.text = c.certifications;
    _openTimeCtrl.text = c.openTime;
    _closeTimeCtrl.text = c.closeTime;
    _gcashCtrl.text = c.gcashNumber;
    _mayaCtrl.text = c.paymayaNumber;
    _bankCtrl.text = c.bankAccount;
    _bankNameCtrl.text = c.bankAccountName;
    _payInstCtrl.text = c.paymentInstructions;
    _photoUrl = c.photoUrl;
    _qrUrl = c.qrCodeUrl;
    _selectedDays = List<String>.from(c.availableDays);
    _sessions = List<CoachSessionOption>.from(c.sessionOptions);
  }

  Future<void> _initFields() async {
    final c = _activeCoach;
    if (c != null) {
      _populateFromCoach(c);
      if (mounted) setState(() {});
    } else {
      String resolvedEmail = widget.userEmail.trim();
      final prefs = await SharedPreferences.getInstance();
      final userStr = prefs.getString('user');
      if (userStr != null) {
        try {
          final u = json.decode(userStr);
          if (resolvedEmail.isEmpty) {
            resolvedEmail = (u['email'] ?? '').toString().trim();
          }
          final name = (u['full_name'] ?? u['name'] ?? '').toString();
          _nameCtrl.text = name;
          _slugCtrl.text = name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
          _gcashCtrl.text = (u['gcash_number'] ?? '').toString();
          _mayaCtrl.text = (u['paymaya_number'] ?? '').toString();
          _qrUrl = (u['qr_code_url'] ?? '').toString();
        } catch (_) {}
      }
      _emailCtrl.text = resolvedEmail;
      _sessions = [
        CoachSessionOption(name: '1-on-1 Coaching', price: 500, maxPlayers: 1, description: 'Private personalized coaching'),
        CoachSessionOption(name: '2 Players (Semi-Private)', price: 700, maxPlayers: 2, description: 'Shared session for 2 players'),
        CoachSessionOption(name: 'Group Clinic (3-4 Players)', price: 1000, maxPlayers: 4, description: 'Group drills & match strategy'),
      ];
      if (mounted) setState(() {});

      // If arriving via direct link while logged in, load existing application automatically
      if (resolvedEmail.isNotEmpty) {
        final existing = await _apiService.fetchCoachByEmail(resolvedEmail);
        if (existing != null && mounted) {
          _activeCoach = existing;
          _populateFromCoach(existing);
          setState(() {});
        }
      }
    }
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _nameCtrl.dispose();
    _slugCtrl.dispose();
    _headlineCtrl.dispose();
    _bioCtrl.dispose();
    _locationCtrl.dispose();
    _venuesCtrl.dispose();
    _duprCtrl.dispose();
    _certsCtrl.dispose();
    _openTimeCtrl.dispose();
    _closeTimeCtrl.dispose();
    _gcashCtrl.dispose();
    _mayaCtrl.dispose();
    _bankCtrl.dispose();
    _bankNameCtrl.dispose();
    _payInstCtrl.dispose();
    super.dispose();
  }

  Future<void> _uploadImage({required bool isQr}) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery, imageQuality: 78);
    if (picked == null) return;
    setState(() {
      if (isQr) {
        _isUploadingQr = true;
      } else {
        _isUploadingPhoto = true;
      }
    });
    final url = await _apiService.uploadImageToCloudinary(picked);
    if (!mounted) return;
    setState(() {
      if (isQr) {
        if (url != null) _qrUrl = url;
        _isUploadingQr = false;
      } else {
        if (url != null) _photoUrl = url;
        _isUploadingPhoto = false;
      }
    });
  }

  Future<void> _showSessionEditor({int? editIndex}) async {
    final existing = editIndex != null ? _sessions[editIndex] : null;
    final nameC = TextEditingController(text: existing?.name ?? '');
    final priceC = TextEditingController(text: existing != null ? existing.price.toStringAsFixed(0) : '');
    final maxC = TextEditingController(text: existing != null ? existing.maxPlayers.toString() : '1');
    final descC = TextEditingController(text: existing?.description ?? '');

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(editIndex == null ? 'Add Session Option' : 'Edit Session Option'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameC,
                decoration: const InputDecoration(labelText: 'Session Name (e.g. 1-on-1 Drills)', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: priceC,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Rate per Hour (₱)', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: maxC,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Max Players', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: descC,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Short Description (Optional)', border: OutlineInputBorder()),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryGreen, foregroundColor: Colors.white),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (saved == true && nameC.text.trim().isNotEmpty) {
      final opt = CoachSessionOption(
        name: nameC.text.trim(),
        price: double.tryParse(priceC.text.trim()) ?? 500.0,
        maxPlayers: int.tryParse(maxC.text.trim()) ?? 1,
        description: descC.text.trim(),
      );
      setState(() {
        if (editIndex != null) {
          _sessions[editIndex] = opt;
        } else {
          _sessions.add(opt);
        }
      });
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_sessions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please add at least one session option.')),
      );
      return;
    }

    final ownerEmail = _emailCtrl.text.trim();
    if (ownerEmail.isEmpty || !ownerEmail.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid email address.')),
      );
      return;
    }

    final cleanSlug = _slugCtrl.text.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final finalSlug = cleanSlug.isNotEmpty
        ? cleanSlug
        : _nameCtrl.text.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (_reservedSlugs.contains(finalSlug)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('"/coaches/$finalSlug" is reserved. Please choose another custom URL slug.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    final payload = {
      'ownerEmail': ownerEmail,
      'fullName': _nameCtrl.text.trim(),
      'slug': finalSlug,
      'headline': _headlineCtrl.text.trim(),
      'bio': _bioCtrl.text.trim(),
      'photoUrl': _photoUrl,
      'location': _locationCtrl.text.trim(),
      'preferredVenues': _venuesCtrl.text.trim(),
      'duprRating': _duprCtrl.text.trim(),
      'certifications': _certsCtrl.text.trim(),
      'sessionOptions': _sessions.map((s) => s.toJson()).toList(),
      'openTime': _openTimeCtrl.text.trim(),
      'closeTime': _closeTimeCtrl.text.trim(),
      'availableDays': _selectedDays,
      'gcashNumber': _gcashCtrl.text.trim(),
      'paymayaNumber': _mayaCtrl.text.trim(),
      'bankAccount': _bankCtrl.text.trim(),
      'bankAccountName': _bankNameCtrl.text.trim(),
      'qrCodeUrl': _qrUrl,
      'paymentInstructions': _payInstCtrl.text.trim(),
    };

    final Map<String, dynamic> res;
    if (_activeCoach != null && _activeCoach!.approvalStatus == 'approved') {
      res = await _apiService.updateCoachProfile(_activeCoach!.id, payload);
    } else {
      res = await _apiService.applyAsCoach(payload);
    }

    if (!mounted) return;
    setState(() => _isSaving = false);

    if (res['success'] == true) {
      final savedSlug = (res['coach'] is Map && res['coach']['slug'] != null)
          ? res['coach']['slug'].toString()
          : finalSlug;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _activeCoach?.approvalStatus == 'approved'
                ? 'Coach profile updated!'
                : 'Coach application submitted! Waiting for Super Admin approval.',
          ),
          backgroundColor: AppColors.primaryGreen,
        ),
      );
      if (Navigator.canPop(context) && !widget.isDirectLink) {
        Navigator.pop(context, true);
      } else {
        setState(() {
          _submittedSuccess = true;
          _submittedSlug = savedSlug;
        });
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res['message'] ?? 'Failed to save profile'), backgroundColor: Colors.redAccent),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isApproved = _activeCoach?.approvalStatus == 'approved';
    final isPending = _activeCoach?.approvalStatus == 'pending';
    final isRejected = _activeCoach?.approvalStatus == 'rejected';
    final previewSlug = _slugCtrl.text.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

    if (_submittedSuccess) {
      final shareUrl = 'https://picklebook-ph.com/coaches/$_submittedSlug';
      return Scaffold(
        backgroundColor: AppColors.creamWhite,
        appBar: AppBar(
          backgroundColor: AppColors.softWhite,
          elevation: 0,
          automaticallyImplyLeading: Navigator.canPop(context),
          iconTheme: const IconThemeData(color: AppColors.richBlack),
          title: Text(
            'Coach Registration',
            style: GoogleFonts.poppins(color: AppColors.richBlack, fontWeight: FontWeight.w700, fontSize: 17),
          ),
        ),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 460),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 34,
                    backgroundColor: AppColors.primaryGreen.withValues(alpha: 0.12),
                    child: const Icon(Icons.check_circle_rounded, size: 42, color: AppColors.primaryGreen),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    isApproved ? 'Coach Profile Updated!' : 'Application Submitted!',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.richBlack),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    isApproved
                        ? 'Your coach profile changes are now live.'
                        : 'Thank you for registering on PickleBook! Our admin team will review and approve your coach profile shortly.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.outfit(fontSize: 13, color: Colors.grey.shade700, height: 1.45),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primaryGreen.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.link, size: 18, color: AppColors.primaryGreen),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            shareUrl,
                            style: GoogleFonts.outfit(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primaryGreen,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.copy, size: 16, color: AppColors.primaryGreen),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: shareUrl));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Coach link copied!')),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(builder: (_) => const CoachesDirectoryScreen()),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryGreen,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const Text('Browse Coaches Directory', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.creamWhite,
      appBar: AppBar(
        backgroundColor: AppColors.softWhite,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.richBlack),
        title: Text(
          isApproved ? 'Edit Coach Profile' : 'Apply as PickleBook Coach',
          style: GoogleFonts.poppins(color: AppColors.richBlack, fontWeight: FontWeight.w700, fontSize: 17),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (isPending || isRejected || isApproved)
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isApproved
                      ? Colors.green.shade50
                      : (isRejected ? Colors.red.shade50 : Colors.amber.shade50),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isApproved
                        ? Colors.green.shade300
                        : (isRejected ? Colors.red.shade300 : Colors.amber.shade300),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      isApproved
                          ? Icons.verified_rounded
                          : (isRejected ? Icons.error_outline : Icons.hourglass_top_rounded),
                      color: isApproved
                          ? Colors.green.shade700
                          : (isRejected ? Colors.red.shade700 : Colors.amber.shade800),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        isApproved
                            ? 'Approved & Live! Platform fee: ₱${_activeCoach!.serviceFee.toStringAsFixed(0)} per booking.'
                            : (isRejected
                                ? 'Application was not approved yet. Update your details and resubmit.'
                                : 'Your coach application is pending Super Admin review.'),
                        style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),

            // Photo Picker
            Center(
              child: GestureDetector(
                onTap: _isUploadingPhoto ? null : () => _uploadImage(isQr: false),
                child: Stack(
                  children: [
                    CircleAvatar(
                      radius: 46,
                      backgroundColor: AppColors.primaryGreen.withValues(alpha: 0.12),
                      backgroundImage: _photoUrl.startsWith('http') ? NetworkImage(_photoUrl) : null,
                      child: _isUploadingPhoto
                          ? const CircularProgressIndicator(color: AppColors.primaryGreen)
                          : (!_photoUrl.startsWith('http')
                              ? const Icon(Icons.person_add_alt_1_rounded, size: 36, color: AppColors.primaryGreen)
                              : null),
                    ),
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: CircleAvatar(
                        radius: 15,
                        backgroundColor: AppColors.primaryGreen,
                        child: const Icon(Icons.camera_alt, size: 15, color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            _sectionTitle('Coach Profile & Shareable URL'),
            TextFormField(
              controller: _emailCtrl,
              readOnly: _activeCoach != null,
              keyboardType: TextInputType.emailAddress,
              validator: (v) {
                final val = (v ?? '').trim();
                if (val.isEmpty || !val.contains('@')) return 'Valid email address is required';
                return null;
              },
              decoration: InputDecoration(
                labelText: 'Account Email Address *',
                hintText: 'you@example.com',
                filled: true,
                fillColor: _activeCoach != null ? Colors.grey.shade100 : Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              ),
            ),
            const SizedBox(height: 10),
            _field('Full Name *', _nameCtrl, required: true, onChanged: (val) {
              if (_activeCoach == null) {
                setState(() {
                  _slugCtrl.text = val.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
                });
              }
            }),
            const SizedBox(height: 10),
            _field('Custom Page URL Slug *', _slugCtrl, required: true, onChanged: (_) => setState(() {})),
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 4, bottom: 10),
              child: Text(
                'Your public page: https://picklebook-ph.com/coaches/${previewSlug.isEmpty ? 'yourname' : previewSlug}',
                style: GoogleFonts.outfit(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.primaryGreen),
              ),
            ),
            _field('Headline (e.g. Certified Pickleball Coach)', _headlineCtrl),
            const SizedBox(height: 10),
            _field('Bio / Coaching Experience', _bioCtrl, maxLines: 3),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: _field('City / Location', _locationCtrl)),
                const SizedBox(width: 10),
                Expanded(child: _field('DUPR Rating', _duprCtrl)),
              ],
            ),
            const SizedBox(height: 10),
            _field('Preferred Venues (comma-separated)', _venuesCtrl),
            const SizedBox(height: 10),
            _field('Certifications / Credentials', _certsCtrl),

            const SizedBox(height: 22),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _sectionTitle('Session Options & Rates'),
                TextButton.icon(
                  onPressed: () => _showSessionEditor(),
                  icon: const Icon(Icons.add_circle_outline, size: 18, color: AppColors.primaryGreen),
                  label: Text('Add Session', style: GoogleFonts.outfit(color: AppColors.primaryGreen, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            ..._sessions.asMap().entries.map((entry) {
              final i = entry.key;
              final s = entry.value;
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.softWhite,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.name, style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 13)),
                          Text(
                            '₱${s.price.toStringAsFixed(0)}/hr • Max ${s.maxPlayers} player${s.maxPlayers > 1 ? 's' : ''}',
                            style: GoogleFonts.outfit(fontSize: 12, color: AppColors.primaryGreen, fontWeight: FontWeight.w600),
                          ),
                          if (s.description.isNotEmpty)
                            Text(s.description, style: GoogleFonts.outfit(fontSize: 11, color: Colors.grey.shade600)),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.edit_outlined, size: 18, color: Colors.blue),
                      onPressed: () => _showSessionEditor(editIndex: i),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, size: 18, color: Colors.redAccent),
                      onPressed: () => setState(() => _sessions.removeAt(i)),
                    ),
                  ],
                ),
              );
            }),

            const SizedBox(height: 18),
            _sectionTitle('Availability Schedule'),
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                'All timeslots start as Unavailable by default. Once approved, open your exact bookable hours anytime in Coach Portal → Schedule.',
                style: GoogleFonts.outfit(fontSize: 12, color: Colors.grey.shade700),
              ),
            ),
            Row(
              children: [
                Expanded(child: _field('Open Time (e.g. 06:00)', _openTimeCtrl, required: true)),
                const SizedBox(width: 10),
                Expanded(child: _field('Close Time (e.g. 21:00)', _closeTimeCtrl, required: true)),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _allWeekDays.map((day) {
                final selected = _selectedDays.contains(day);
                return FilterChip(
                  label: Text(day, style: TextStyle(color: selected ? Colors.white : AppColors.richBlack, fontWeight: FontWeight.w600)),
                  selected: selected,
                  selectedColor: AppColors.primaryGreen,
                  checkmarkColor: Colors.white,
                  onSelected: (val) {
                    setState(() {
                      if (val) {
                        _selectedDays.add(day);
                      } else if (_selectedDays.length > 1) {
                        _selectedDays.remove(day);
                      }
                    });
                  },
                );
              }).toList(),
            ),

            const SizedBox(height: 22),
            _sectionTitle('Payout / Payment Details'),
            _field('GCash Number', _gcashCtrl),
            const SizedBox(height: 10),
            _field('Maya Number', _mayaCtrl),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: _field('Bank Name', _bankNameCtrl)),
                const SizedBox(width: 10),
                Expanded(child: _field('Bank Account #', _bankCtrl)),
              ],
            ),
            const SizedBox(height: 10),
            _field('Payment Instructions (Optional)', _payInstCtrl, maxLines: 2),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _isUploadingQr ? null : () => _uploadImage(isQr: true),
              icon: _isUploadingQr
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.qr_code_2_rounded),
              label: Text(_qrUrl.startsWith('http') ? 'Payment QR Uploaded ✓ (Change)' : 'Upload Payment QR Code'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primaryGreen,
                side: const BorderSide(color: AppColors.primaryGreen),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),

            const SizedBox(height: 24),
            SizedBox(
              height: 52,
              child: ElevatedButton(
                onPressed: _isSaving ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryGreen,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: _isSaving
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : Text(
                        isApproved ? 'Save Coach Profile' : 'Submit Coach Application',
                        style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 15),
                      ),
              ),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        text,
        style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 15, color: AppColors.richBlack),
      ),
    );
  }

  Widget _field(
    String label,
    TextEditingController ctrl, {
    bool required = false,
    int maxLines = 1,
    ValueChanged<String>? onChanged,
  }) {
    return TextFormField(
      controller: ctrl,
      maxLines: maxLines,
      onChanged: onChanged,
      validator: required
          ? (v) => (v == null || v.trim().isEmpty) ? 'Required' : null
          : null,
      decoration: InputDecoration(
        labelText: label,
        filled: true,
        fillColor: AppColors.softWhite,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      ),
    );
  }
}

