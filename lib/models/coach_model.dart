import 'dart:convert';

class CoachSessionOption {
  final String name;
  final double price;
  final int maxPlayers;
  final int durationMins;
  final String description;

  CoachSessionOption({
    required this.name,
    required this.price,
    this.maxPlayers = 1,
    this.durationMins = 60,
    this.description = '',
  });

  factory CoachSessionOption.fromJson(Map<String, dynamic> json) {
    return CoachSessionOption(
      name: (json['name'] ?? '1-on-1 Coaching').toString(),
      price: double.tryParse((json['price'] ?? '500').toString()) ?? 500.0,
      maxPlayers: int.tryParse((json['maxPlayers'] ?? json['max_players'] ?? '1').toString()) ?? 1,
      durationMins: int.tryParse((json['durationMins'] ?? json['duration_mins'] ?? '60').toString()) ?? 60,
      description: (json['description'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'price': price,
        'maxPlayers': maxPlayers,
        'durationMins': durationMins,
        'description': description,
      };
}

class CoachModel {
  final int id;
  final String ownerEmail;
  final String slug;
  final String fullName;
  final String headline;
  final String bio;
  final String photoUrl;
  final String location;
  final String preferredVenues;
  final String duprRating;
  final String certifications;
  final List<String> specialties;
  final List<CoachSessionOption> sessionOptions;
  final String openTime;
  final String closeTime;
  final List<String> availableDays;
  final String gcashNumber;
  final String paymayaNumber;
  final String bankAccount;
  final String bankAccountName;
  final String qrCodeUrl;
  final String paymentInstructions;
  final double serviceFee;
  final String approvalStatus; // 'pending', 'approved', 'rejected'
  final bool isVerified;
  final bool active;
  final int totalBookings;
  final double totalFeeEarned;
  final double avgRating;
  final int reviewCount;

  CoachModel({
    required this.id,
    required this.ownerEmail,
    required this.slug,
    required this.fullName,
    this.headline = 'Pickleball Coach',
    this.bio = '',
    this.photoUrl = '',
    this.location = '',
    this.preferredVenues = '',
    this.duprRating = '',
    this.certifications = '',
    this.specialties = const [],
    this.sessionOptions = const [],
    this.openTime = '06:00',
    this.closeTime = '21:00',
    this.availableDays = const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
    this.gcashNumber = '',
    this.paymayaNumber = '',
    this.bankAccount = '',
    this.bankAccountName = '',
    this.qrCodeUrl = '',
    this.paymentInstructions = '',
    this.serviceFee = 50.0,
    this.approvalStatus = 'pending',
    this.isVerified = false,
    this.active = true,
    this.totalBookings = 0,
    this.totalFeeEarned = 0.0,
    this.avgRating = 0.0,
    this.reviewCount = 0,
  });

  double get lowestRate {
    if (sessionOptions.isEmpty) return 500.0;
    final prices = sessionOptions.map((s) => s.price).where((p) => p > 0).toList();
    if (prices.isEmpty) return 500.0;
    prices.sort();
    return prices.first;
  }

  String get shareUrl => 'https://picklebook-ph.com/coaches/$slug';

  static List<dynamic> _parseList(dynamic raw) {
    if (raw is List) return raw;
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = json.decode(raw);
        if (decoded is List) return decoded;
      } catch (_) {}
    }
    return [];
  }

  factory CoachModel.fromJson(Map<String, dynamic> j) {
    final rawSpecs = _parseList(j['specialties']);
    final rawSessions = _parseList(j['session_options'] ?? j['sessionOptions']);
    final rawDays = _parseList(j['available_days'] ?? j['availableDays']);

    List<CoachSessionOption> sessions = rawSessions
        .whereType<Map>()
        .map((e) => CoachSessionOption.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    if (sessions.isEmpty) {
      sessions = [
        CoachSessionOption(name: '1-on-1 Coaching', price: 500, maxPlayers: 1, description: 'Private 1-on-1 coaching session'),
        CoachSessionOption(name: '2 Players (Semi-Private)', price: 700, maxPlayers: 2, description: 'Shared session for 2 players'),
        CoachSessionOption(name: 'Group Clinic (3-4 Players)', price: 1000, maxPlayers: 4, description: 'Small group drills & match play'),
      ];
    }

    return CoachModel(
      id: int.tryParse((j['id'] ?? '0').toString()) ?? 0,
      ownerEmail: (j['owner_email'] ?? j['ownerEmail'] ?? '').toString(),
      slug: (j['slug'] ?? '').toString(),
      fullName: (j['full_name'] ?? j['fullName'] ?? 'Coach').toString(),
      headline: (j['headline'] ?? 'Pickleball Coach').toString(),
      bio: (j['bio'] ?? '').toString(),
      photoUrl: (j['photo_url'] ?? j['photoUrl'] ?? '').toString(),
      location: (j['location'] ?? '').toString(),
      preferredVenues: (j['preferred_venues'] ?? j['preferredVenues'] ?? '').toString(),
      duprRating: (j['dupr_rating'] ?? j['duprRating'] ?? '').toString(),
      certifications: (j['certifications'] ?? '').toString(),
      specialties: rawSpecs.map((e) => e.toString()).where((s) => s.trim().isNotEmpty).toList(),
      sessionOptions: sessions,
      openTime: (j['open_time'] ?? j['openTime'] ?? '06:00').toString(),
      closeTime: (j['close_time'] ?? j['closeTime'] ?? '21:00').toString(),
      availableDays: rawDays.isNotEmpty
          ? rawDays.map((e) => e.toString()).toList()
          : const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
      gcashNumber: (j['gcash_number'] ?? j['gcashNumber'] ?? '').toString(),
      paymayaNumber: (j['paymaya_number'] ?? j['paymayaNumber'] ?? '').toString(),
      bankAccount: (j['bank_account'] ?? j['bankAccount'] ?? '').toString(),
      bankAccountName: (j['bank_account_name'] ?? j['bankAccountName'] ?? '').toString(),
      qrCodeUrl: (j['qr_code_url'] ?? j['qrCodeUrl'] ?? '').toString(),
      paymentInstructions: (j['payment_instructions'] ?? j['paymentInstructions'] ?? '').toString(),
      serviceFee: double.tryParse((j['service_fee'] ?? j['serviceFee'] ?? '50').toString()) ?? 50.0,
      approvalStatus: (j['approval_status'] ?? j['approvalStatus'] ?? 'pending').toString().toLowerCase(),
      isVerified: j['is_verified'] == true || j['is_verified'] == 1 || j['isVerified'] == true,
      active: j['active'] == null ? true : (j['active'] == true || j['active'] == 1),
      totalBookings: int.tryParse((j['total_bookings'] ?? '0').toString()) ?? 0,
      totalFeeEarned: double.tryParse((j['total_fee_earned'] ?? '0').toString()) ?? 0.0,
      avgRating: double.tryParse((j['avg_rating'] ?? j['avgRating'] ?? '0').toString()) ?? 0.0,
      reviewCount: int.tryParse((j['review_count'] ?? j['reviewCount'] ?? '0').toString()) ?? 0,
    );
  }
}

class CoachReviewModel {
  final int id;
  final int coachId;
  final String studentName;
  final String studentEmail;
  final int rating;
  final String comment;
  final bool isVerifiedStudent;
  final String status; // 'pending', 'approved', 'rejected'
  final String coachReply;
  final DateTime? createdAt;

  CoachReviewModel({
    required this.id,
    required this.coachId,
    required this.studentName,
    this.studentEmail = '',
    required this.rating,
    required this.comment,
    this.isVerifiedStudent = false,
    this.status = 'pending',
    this.coachReply = '',
    this.createdAt,
  });

  factory CoachReviewModel.fromJson(Map<String, dynamic> j) {
    DateTime? parsedDate;
    if (j['created_at'] != null) {
      parsedDate = DateTime.tryParse(j['created_at'].toString());
    }
    return CoachReviewModel(
      id: int.tryParse((j['id'] ?? '0').toString()) ?? 0,
      coachId: int.tryParse((j['coach_id'] ?? j['coachId'] ?? '0').toString()) ?? 0,
      studentName: (j['student_name'] ?? j['studentName'] ?? 'Student').toString(),
      studentEmail: (j['student_email'] ?? j['studentEmail'] ?? '').toString(),
      rating: (int.tryParse((j['rating'] ?? '5').toString()) ?? 5).clamp(1, 5),
      comment: (j['comment'] ?? '').toString(),
      isVerifiedStudent: j['is_verified_student'] == true || j['is_verified_student'] == 1 || j['isVerifiedStudent'] == true,
      status: (j['status'] ?? 'pending').toString().toLowerCase(),
      coachReply: (j['coach_reply'] ?? j['coachReply'] ?? '').toString(),
      createdAt: parsedDate,
    );
  }
}

