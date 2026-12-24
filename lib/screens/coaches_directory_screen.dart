import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/coach_model.dart';
import '../services/api_service.dart';
import '../theme/app_colors.dart';
import 'coach_booking_screen.dart';
import 'coach_application_screen.dart';
import 'coach_dashboard_screen.dart';
import 'login_screen.dart';

class CoachesDirectoryScreen extends StatefulWidget {
  const CoachesDirectoryScreen({super.key});

  @override
  State<CoachesDirectoryScreen> createState() => _CoachesDirectoryScreenState();
}

class _CoachesDirectoryScreenState extends State<CoachesDirectoryScreen> {
  final ApiService _apiService = ApiService();
  final TextEditingController _searchCtrl = TextEditingController();

  List<CoachModel> _allCoaches = [];
  List<CoachModel> _filteredCoaches = [];
  CoachModel? _myCoachProfile;
  String _userEmail = '';
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final prefs = await SharedPreferences.getInstance();
    final userStr = prefs.getString('user');
    if (userStr != null) {
      try {
        final u = json.decode(userStr);
        _userEmail = (u['email'] ?? '').toString().trim();
      } catch (_) {}
    }

    final results = await Future.wait([
      _apiService.fetchCoaches(),
      if (_userEmail.isNotEmpty) _apiService.fetchCoachByEmail(_userEmail) else Future.value(null),
    ]);

    if (!mounted) return;
    setState(() {
      _allCoaches = results[0] as List<CoachModel>;
      _myCoachProfile = results[1] as CoachModel?;
      _applySearch(_searchCtrl.text);
      _isLoading = false;
    });
  }

  void _applySearch(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) {
      _filteredCoaches = List.from(_allCoaches);
    } else {
      _filteredCoaches = _allCoaches.where((c) {
        return c.fullName.toLowerCase().contains(q) ||
            c.slug.toLowerCase().contains(q) ||
            c.location.toLowerCase().contains(q) ||
            c.preferredVenues.toLowerCase().contains(q) ||
            c.headline.toLowerCase().contains(q) ||
            c.bio.toLowerCase().contains(q) ||
            c.specialties.any((s) => s.toLowerCase().contains(q));
      }).toList();
    }
  }

  Future<void> _openCoachAction() async {
    if (_userEmail.isEmpty) {
      final loggedIn = await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => LoginScreen()),
      );
      if (loggedIn == true) {
        await _loadData();
      }
      return;
    }

    if (_myCoachProfile != null && _myCoachProfile!.approvalStatus == 'approved') {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => CoachDashboardScreen(initialCoach: _myCoachProfile)),
      );
      _loadData();
    } else {
      final changed = await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CoachApplicationScreen(
            userEmail: _userEmail,
            existingCoach: _myCoachProfile,
          ),
        ),
      );
      if (changed == true) _loadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.creamWhite,
      appBar: AppBar(
        backgroundColor: AppColors.softWhite,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.richBlack),
        title: Text(
          'PickleBook Coaches',
          style: GoogleFonts.poppins(
            color: AppColors.richBlack,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: _openCoachAction,
            icon: Icon(
              _myCoachProfile != null && _myCoachProfile!.approvalStatus == 'approved'
                  ? Icons.dashboard_rounded
                  : Icons.sports_tennis_rounded,
              size: 16,
              color: AppColors.primaryGreen,
            ),
            label: Text(
              _myCoachProfile != null
                  ? (_myCoachProfile!.approvalStatus == 'approved'
                      ? 'Coach Portal'
                      : 'My Application')
                  : 'Apply as Coach',
              style: GoogleFonts.outfit(
                color: AppColors.primaryGreen,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadData,
        color: AppColors.primaryGreen,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Search Bar
            TextField(
              controller: _searchCtrl,
              onChanged: (val) => setState(() => _applySearch(val)),
              decoration: InputDecoration(
                hintText: 'Search coach name, city, venue, or specialty...',
                hintStyle: GoogleFonts.outfit(fontSize: 13, color: Colors.grey.shade500),
                prefixIcon: const Icon(Icons.search, color: AppColors.primaryGreen),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _applySearch(''));
                        },
                      )
                    : null,
                filled: true,
                fillColor: AppColors.softWhite,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppColors.primaryGreen, width: 1.5),
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
              ),
            ),
            const SizedBox(height: 14),

            // Coach Application Status / Promo Banner
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.primaryGreen, Color(0xFF145A32)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.accentLime.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.school_rounded, color: AppColors.accentLime, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _myCoachProfile != null
                              ? (_myCoachProfile!.approvalStatus == 'approved'
                                  ? 'Your Coach Page is Live!'
                                  : _myCoachProfile!.approvalStatus == 'rejected'
                                      ? 'Coach Application Needs Updates'
                                      : 'Coach Application Pending Review')
                              : 'Teach Pickleball on PickleBook',
                          style: GoogleFonts.poppins(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _myCoachProfile != null
                              ? (_myCoachProfile!.approvalStatus == 'approved'
                                  ? 'picklebook-ph.com/coaches/${_myCoachProfile!.slug}'
                                  : 'Submitted for admin approval — tap to view or edit.')
                              : 'Get your own shareable link like picklebook-ph.com/coaches/yourname',
                          style: GoogleFonts.outfit(
                            color: Colors.white.withOpacity(0.85),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: _openCoachAction,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.accentLime,
                      foregroundColor: AppColors.richBlack,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: Text(
                      _myCoachProfile != null && _myCoachProfile!.approvalStatus == 'approved'
                          ? 'Manage'
                          : (_myCoachProfile != null ? 'Status' : 'Apply'),
                      style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator(color: AppColors.primaryGreen)),
              )
            else if (_filteredCoaches.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 48),
                child: Column(
                  children: [
                    Icon(Icons.sports_tennis_outlined, size: 52, color: Colors.grey.shade400),
                    const SizedBox(height: 12),
                    Text(
                      _searchCtrl.text.trim().isNotEmpty
                          ? 'No coaches matched "${_searchCtrl.text.trim()}"'
                          : 'No approved coaches yet.',
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.shade700,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Be the first to apply and get your own PickleBook coach page!',
                      style: GoogleFonts.outfit(color: Colors.grey.shade500, fontSize: 12),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              )
            else
              ..._filteredCoaches.map(_buildCoachCard),
          ],
        ),
      ),
    );
  }

  Widget _buildCoachCard(CoachModel coach) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: AppColors.softWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => CoachBookingScreen(coach: coach)),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 30,
                    backgroundColor: AppColors.primaryGreen.withOpacity(0.12),
                    backgroundImage: coach.photoUrl.startsWith('http') ? NetworkImage(coach.photoUrl) : null,
                    child: !coach.photoUrl.startsWith('http')
                        ? Text(
                            coach.fullName.isNotEmpty ? coach.fullName[0].toUpperCase() : 'C',
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.bold,
                              fontSize: 22,
                              color: AppColors.primaryGreen,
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
                                style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 16,
                                  color: AppColors.richBlack,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (coach.isVerified) ...[
                              const SizedBox(width: 5),
                              Icon(Icons.verified, size: 16, color: Colors.blue.shade600),
                            ],
                          ],
                        ),
                        Text(
                          coach.headline,
                          style: GoogleFonts.outfit(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primaryGreen,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (coach.reviewCount > 0 || coach.location.isNotEmpty || coach.duprRating.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              if (coach.reviewCount > 0)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.star_rounded, size: 14, color: Color(0xFFF59E0B)),
                                    const SizedBox(width: 2),
                                    Text(
                                      '${coach.avgRating.toStringAsFixed(1)} (${coach.reviewCount})',
                                      style: GoogleFonts.outfit(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.richBlack,
                                      ),
                                    ),
                                  ],
                                ),
                              if (coach.location.isNotEmpty)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.location_on_outlined, size: 13, color: Colors.grey.shade600),
                                    const SizedBox(width: 2),
                                    Text(
                                      coach.location,
                                      style: GoogleFonts.outfit(fontSize: 11, color: Colors.grey.shade700),
                                    ),
                                  ],
                                ),
                              if (coach.duprRating.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: Colors.amber.shade50,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: Colors.amber.shade300),
                                  ),
                                  child: Text(
                                    'DUPR ${coach.duprRating}',
                                    style: GoogleFonts.outfit(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.amber.shade900,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copy Coach Link',
                    icon: const Icon(Icons.share_outlined, size: 18, color: AppColors.primaryGreen),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: coach.shareUrl));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Copied link: ${coach.shareUrl}')),
                      );
                    },
                  ),
                ],
              ),
              if (coach.bio.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  coach.bio,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.outfit(fontSize: 12, color: Colors.grey.shade700, height: 1.35),
                ),
              ],
              if (coach.sessionOptions.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: coach.sessionOptions.take(3).map((s) {
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.primaryGreen.withOpacity(0.07),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${s.name} • ₱${s.price.toStringAsFixed(0)}',
                        style: GoogleFonts.outfit(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primaryGreen,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Starts at',
                        style: GoogleFonts.outfit(fontSize: 10, color: Colors.grey.shade600),
                      ),
                      Text(
                        '₱${coach.lowestRate.toStringAsFixed(0)}/hr',
                        style: GoogleFonts.poppins(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryGreen,
                        ),
                      ),
                    ],
                  ),
                  ElevatedButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => CoachBookingScreen(coach: coach)),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryGreen,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text(
                      'View Schedule & Book',
                      style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 12),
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
}

