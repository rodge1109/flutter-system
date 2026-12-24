import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/service_model.dart';
import '../models/customer_model.dart';
import '../models/loyalty_settings_model.dart';
import '../models/ledger_entry_model.dart';
import '../models/coach_model.dart';

class ApiService {
  static String get baseUrl {
    // Force production URL everywhere to prevent local disconnects during testing
    return 'https://pickle-system.onrender.com/api'; 
  }

  bool _isFutureEvent(String? dateStr, String? timeStr) {
    if (dateStr == null || timeStr == null) return true;
    try {
      String cleanDate = dateStr.split('T')[0];
      String timeString = timeStr.trim();
      int hour = 0;
      int minute = 0;
      if (timeString.contains(':')) {
         hour = int.parse(timeString.split(':')[0]);
         String rest = timeString.split(':')[1];
         minute = int.parse(rest.replaceAll(RegExp(r'[^0-9]'), ''));
      } else {
         hour = int.parse(timeString.replaceAll(RegExp(r'[^0-9]'), ''));
      }
      bool isPM = timeString.toUpperCase().contains('PM');
      if (isPM && hour < 12) hour += 12;
      if (!isPM && hour == 12) hour = 0;
      
      final dt = DateTime.parse('$cleanDate ${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}:00');
      return dt.isAfter(DateTime.now());
    } catch (e) {
      return true;
    }
  }

  Future<bool> isVenueActive(String venueName, String ownerEmail) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final disabledVenues = (prefs.getStringList('deactivated_venues') ?? []).map((e) => e.toLowerCase()).toSet();
      final disabledOwners = (prefs.getStringList('deactivated_owners') ?? []).map((e) => e.toLowerCase()).toSet();

      String venueKey = venueName.trim().toLowerCase();
      String ownerKey = ownerEmail.trim().toLowerCase();

      if (disabledVenues.contains(venueKey) || (ownerKey.isNotEmpty && disabledOwners.contains(ownerKey))) {
        return false;
      }
      return true;
    } catch (_) {
      return true;
    }
  }

  Future<bool> toggleCourtActivation(dynamic courtId, String venueName, String ownerEmail, bool activate) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      List<String> disabledVenues = prefs.getStringList('deactivated_venues') ?? [];
      List<String> disabledOwners = prefs.getStringList('deactivated_owners') ?? [];

      String venueKey = venueName.trim().toLowerCase();
      String ownerKey = ownerEmail.trim().toLowerCase();

      if (activate) {
        disabledVenues.removeWhere((v) => v.toLowerCase() == venueKey);
        if (ownerKey.isNotEmpty) disabledOwners.removeWhere((o) => o.toLowerCase() == ownerKey);
      } else {
        if (venueKey.isNotEmpty && !disabledVenues.any((v) => v.toLowerCase() == venueKey)) {
          disabledVenues.add(venueKey);
        }
        if (ownerKey.isNotEmpty && !disabledOwners.any((o) => o.toLowerCase() == ownerKey)) {
          disabledOwners.add(ownerKey);
        }
      }

      await prefs.setStringList('deactivated_venues', disabledVenues);
      await prefs.setStringList('deactivated_owners', disabledOwners);

      try {
        await http.post(
          Uri.parse('$baseUrl/admin/courts/toggle-active'),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({
            'courtId': courtId,
            'venueName': venueName,
            'ownerEmail': ownerEmail,
            'isActive': activate,
          }),
        ).timeout(const Duration(seconds: 4));
      } catch (_) {}

      return true;
    } catch (e) {
      print('Error toggling court activation: $e');
      return false;
    }
  }

  Future<bool> isVenueVerified(String venueName, String ownerEmail, [dynamic courtId]) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final verifiedVenues = (prefs.getStringList('verified_venues') ?? []).map((e) => e.toLowerCase()).toSet();
      final verifiedOwners = (prefs.getStringList('verified_owners') ?? []).map((e) => e.toLowerCase()).toSet();
      final verifiedCourtIds = (prefs.getStringList('verified_court_ids') ?? []).toSet();

      String venueKey = venueName.trim().toLowerCase();
      String ownerKey = ownerEmail.trim().toLowerCase();
      String idKey = courtId != null ? courtId.toString() : '';

      if (idKey.isNotEmpty && verifiedCourtIds.contains(idKey)) return true;
      if (venueKey.isNotEmpty && verifiedVenues.contains(venueKey)) return true;
      if (ownerKey.isNotEmpty && verifiedOwners.contains(ownerKey)) return true;
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> toggleCourtVerification(dynamic courtId, String venueName, String ownerEmail, bool verify, {String? courtName}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      List<String> verifiedVenues = prefs.getStringList('verified_venues') ?? [];
      List<String> verifiedOwners = prefs.getStringList('verified_owners') ?? [];
      List<String> verifiedCourtIds = prefs.getStringList('verified_court_ids') ?? [];

      String venueKey = venueName.trim().toLowerCase();
      String courtKey = (courtName ?? '').trim().toLowerCase();
      String ownerKey = ownerEmail.trim().toLowerCase();
      String idKey = courtId != null ? courtId.toString() : '';

      if (verify) {
        if (venueKey.isNotEmpty && !verifiedVenues.any((v) => v.toLowerCase() == venueKey)) {
          verifiedVenues.add(venueKey);
        }
        if (courtKey.isNotEmpty && !verifiedVenues.any((v) => v.toLowerCase() == courtKey)) {
          verifiedVenues.add(courtKey);
        }
        if (ownerKey.isNotEmpty && !verifiedOwners.any((o) => o.toLowerCase() == ownerKey)) {
          verifiedOwners.add(ownerKey);
        }
        if (idKey.isNotEmpty && !verifiedCourtIds.contains(idKey)) {
          verifiedCourtIds.add(idKey);
        }
      } else {
        if (venueKey.isNotEmpty) verifiedVenues.removeWhere((v) => v.toLowerCase() == venueKey);
        if (courtKey.isNotEmpty) verifiedVenues.removeWhere((v) => v.toLowerCase() == courtKey);
        if (ownerKey.isNotEmpty) verifiedOwners.removeWhere((o) => o.toLowerCase() == ownerKey);
        if (idKey.isNotEmpty) verifiedCourtIds.removeWhere((id) => id == idKey);
      }

      await prefs.setStringList('verified_venues', verifiedVenues);
      await prefs.setStringList('verified_owners', verifiedOwners);
      await prefs.setStringList('verified_court_ids', verifiedCourtIds);

      try {
        await http.post(
          Uri.parse('$baseUrl/courts/toggle-verified'),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({
            'courtId': courtId,
            'venueName': venueName,
            'ownerEmail': ownerEmail,
            'isVerified': verify,
          }),
        ).timeout(const Duration(seconds: 4));
      } catch (_) {}

      return true;
    } catch (e) {
      print('Error toggling court verification: $e');
      return false;
    }
  }

  Future<List<ServiceModel>> fetchServices() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/booking-services?t=${DateTime.now().millisecondsSinceEpoch}'));

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = json.decode(response.body);
        if (data['success'] == true && data['services'] != null) {
          final List<dynamic> servicesJson = data['services'];
          final allServices = servicesJson.map((json) => ServiceModel.fromJson(json)).toList();

          final prefs = await SharedPreferences.getInstance();
          final disabledVenues = (prefs.getStringList('deactivated_venues') ?? []).map((e) => e.toLowerCase()).toSet();
          final disabledOwners = (prefs.getStringList('deactivated_owners') ?? []).map((e) => e.toLowerCase()).toSet();

          return allServices.where((s) {
            if (!s.isActive) return false;
            String vName = (s.venueName ?? s.name).toLowerCase().trim();
            String sName = s.name.toLowerCase().trim();
            String oEmail = s.ownerEmail.toLowerCase().trim();
            if (disabledVenues.contains(vName) || disabledVenues.contains(sName) || (oEmail.isNotEmpty && disabledOwners.contains(oEmail))) {
              return false;
            }
            return true;
          }).toList();
        }
      }
      throw Exception('Failed to load services');
    } catch (e) {
      print('Error fetching services: $e');
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> fetchRawServices() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/booking-services?t=${DateTime.now().millisecondsSinceEpoch}'));

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = json.decode(response.body);
        if (data['success'] == true && data['services'] != null) {
          final List<dynamic> servicesJson = data['services'];
          return servicesJson.map((e) => Map<String, dynamic>.from(e)).toList();
        }
      }
      throw Exception('Failed to load raw services');
    } catch (e) {
      print('Error fetching raw services: $e');
      return [];
    }
  }

  // Future method for submitting an appointment
  Future<bool> submitAppointment(Map<String, dynamic> appointmentData) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/appointments'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(appointmentData),
      );
      
      if (response.statusCode == 200 || response.statusCode == 201) {
        return true;
      }
      return false;
    } catch (e) {
      print('Error submitting appointment: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> submitAppointmentWithResult(Map<String, dynamic> appointmentData) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/appointments'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(appointmentData),
      );
      
      try {
        final data = json.decode(response.body);
        if (data is Map<String, dynamic>) {
          if (response.statusCode == 200 || response.statusCode == 201) {
            return data;
          }
          return {
            'success': false,
            'message': data['message'] ?? data['error'] ?? 'Server error (${response.statusCode})',
          };
        }
      } catch (_) {}

      if (response.statusCode == 200 || response.statusCode == 201) {
        return {'success': true};
      }
      return {
        'success': false,
        'message': 'Server error (${response.statusCode}): ${response.reasonPhrase ?? "Please try again"}',
      };
    } catch (e) {
      print('Error submitting appointment with result: $e');
      return {
        'success': false,
        'message': e.toString(),
      };
    }
  }

  Future<Map<String, dynamic>?> getAppointmentById(String id) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/appointments/$id'),
        headers: {'Content-Type': 'application/json'},
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data is Map<String, dynamic>) {
          if (data['appointment'] != null && data['appointment'] is Map) {
            return Map<String, dynamic>.from(data['appointment']);
          } else if (data['success'] == true && data['data'] != null && data['data'] is Map) {
            return Map<String, dynamic>.from(data['data']);
          } else if (data.containsKey('id')) {
            return data;
          }
        }
      }
      return null;
    } catch (e) {
      print('Error fetching appointment $id: $e');
      return null;
    }
  }


  String? lastHoldError;

  Future<Map<String, dynamic>> fetchFreeHoursUsed({
    required String serviceType,
    required String dateStr,
    String email = '',
    String phone = '',
  }) async {
    try {
      final qp = <String, String>{
        'serviceType': serviceType,
        'date': dateStr,
        if (email.trim().isNotEmpty) 'email': email.trim(),
        if (phone.trim().isNotEmpty) 'phone': phone.trim(),
        't': DateTime.now().millisecondsSinceEpoch.toString(),
      };
      final uri = Uri.parse('$baseUrl/courts/free-hours-used').replace(queryParameters: qp);
      final response = await http.get(uri).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          return {
            'existingFreeCount': int.tryParse((data['existingFreeCount'] ?? '0').toString()) ?? 0,
            'maxFreeHours': int.tryParse((data['maxFreeHours'] ?? '2').toString()) ?? 2,
            'freeExcessRate': double.tryParse((data['freeExcessRate'] ?? '0').toString()) ?? 0.0,
            'remainingFreeHours': int.tryParse((data['remainingFreeHours'] ?? '2').toString()) ?? 2,
          };
        }
      }
    } catch (e) {
      print('Error fetching free hours used: $e');
    }
    return {'existingFreeCount': 0, 'maxFreeHours': 2, 'freeExcessRate': 0.0, 'remainingFreeHours': 2};
  }

  Future<String?> holdSlots({
    required String dateStr,
    required List<String> times,
    required String serviceType,
    required String email,
    String? previousHoldToken,
  }) async {
    lastHoldError = null;
    try {
      String userEmail = email.trim();
      final prefs = await SharedPreferences.getInstance();
      final userStr = prefs.getString('user');
      
      if (userEmail.isEmpty && userStr != null && userStr.isNotEmpty && userStr != 'null') {
        try {
          final uObj = json.decode(userStr);
          userEmail = (uObj['email'] ?? '').toString().trim();
        } catch (_) {}
      }

      if (userEmail.isEmpty) {
        userEmail = 'guest_${DateTime.now().millisecondsSinceEpoch}@picklebook-ph.com';
      }

      var response = await http.post(
        Uri.parse('$baseUrl/appointments/hold-v2-secure'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'preferredDate': dateStr,
          'preferredTimes': times,
          'serviceType': serviceType,
          'email': userEmail,
          'appSecret': 'pickle_v2_app_secret_key_88',
          if (previousHoldToken != null && previousHoldToken.trim().isNotEmpty)
            'previousHoldToken': previousHoldToken.trim(),
        }),
      );

      if (response.statusCode == 404) {
        response = await http.post(
          Uri.parse('$baseUrl/appointments/hold'),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({
            'preferredDate': dateStr,
            'preferredTimes': times,
            'serviceType': serviceType,
            'email': userEmail,
          }),
        );
      }

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          return data['holdToken'];
        }
        lastHoldError = data['message']?.toString();
      } else {
        try {
          final errData = json.decode(response.body);
          lastHoldError = errData['message']?.toString();
        } catch (_) {}
      }
      return null;
    } catch (e) {
      print('Error holding slots: $e');
      return null;
    }
  }

  Future<bool> releaseHold(String holdToken) async {
    final cleanToken = holdToken.trim();
    if (cleanToken.isEmpty) return false;
    bool released = false;

    // 1. Direct Supabase RPC for instant (<50ms) deletion of held slot rows
    try {
      final rpcRes = await http.post(
        Uri.parse('$_supabaseUrl/rest/v1/rpc/release_hold_slots'),
        headers: {
          'apikey': _supabaseAnonKey,
          'Authorization': 'Bearer $_supabaseAnonKey',
          'Content-Type': 'application/json',
        },
        body: json.encode({'p_hold_token': cleanToken}),
      ).timeout(const Duration(seconds: 5));
      if (rpcRes.statusCode >= 200 && rpcRes.statusCode < 300) {
        released = true;
      }
    } catch (e) {
      debugPrint('Supabase RPC release_hold_slots error: $e');
    }

    // 2. Also notify backend release-hold endpoint
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/appointments/release-hold'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'holdToken': cleanToken}),
      ).timeout(const Duration(seconds: 5));
      if (res.statusCode == 200) {
        released = true;
      }
    } catch (_) {}

    return released;
  }

  Future<Map<String, dynamic>> fetchOwnerEarnings(String email, {String? startDate, String? endDate}) async {
    String cleanEmail = email.trim();
    String url = '$baseUrl/owner-earnings/${Uri.encodeComponent(cleanEmail)}';
    if (startDate != null && endDate != null) {
      url += '?startDate=$startDate&endDate=$endDate';
    }

    http.Response? response;
    for (int attempt = 1; attempt <= 2; attempt++) {
      try {
        response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 30));
        if (response.statusCode == 200) break;
      } catch (e) {
        if (attempt == 2) {
          print('Fetch owner earnings exception: $e');
        }
      }
    }
    
    List<dynamic> allTransactions = [];
    
    if (response != null && response.statusCode == 200) {
      try {
        final data = json.decode(response.body);
        if (data['success'] == true && data['transactions'] != null) {
          allTransactions = List.from(data['transactions']);
        }
      } catch (e) {
        print('Error decoding owner earnings response: $e');
      }
    }

    // Merge from owner bookings to ensure offline blocks and proof_of_payment references are included
    try {
      final bookingsUrl = '$baseUrl/owner/bookings/${Uri.encodeComponent(cleanEmail)}';
      final bResponse = await http.get(Uri.parse(bookingsUrl)).timeout(const Duration(seconds: 25));
      if (bResponse.statusCode == 200) {
        final bData = json.decode(bResponse.body);
        if (bData['success'] == true && bData['bookings'] != null) {
          final List bList = bData['bookings'];
          for (var b in bList) {
            if (b['id'] != null) {
              final status = (b['status'] ?? '').toString().toLowerCase().trim();
              if (status == 'cancelled') continue;
              var idx = allTransactions.indexWhere((t) => t['id']?.toString() == b['id']?.toString());
              if (idx != -1) {
                if (b['proof_of_payment'] != null) allTransactions[idx]['proof_of_payment'] = b['proof_of_payment'];
                if (b['agent_code'] != null) allTransactions[idx]['agent_code'] = b['agent_code'];
                if (b['payment_reference'] != null) allTransactions[idx]['payment_reference'] = b['payment_reference'];
                if (b['venue_name'] != null) allTransactions[idx]['venue_name'] = b['venue_name'];
                if (b['court_name'] != null) allTransactions[idx]['court_name'] = b['court_name'];
                if (b['owner_email'] != null) allTransactions[idx]['owner_email'] = b['owner_email'];
              } else {
                allTransactions.add(b);
              }
            }
          }
        }
      }
    } catch (_) {}

    return {
      'success': true,
      'transactions': allTransactions,
    };
  }

  // ==================== PASALO ENDPOINTS ====================
  
  Future<bool> postForPasalo(String appointmentId, String assumePrice, String assumeNotes) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/appointments/$appointmentId/pasalo'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'assumePrice': assumePrice,
          'assumeNotes': assumeNotes,
        }),
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data['success'] == true;
      }
      return false;
    } catch (e) {
      print('postForPasalo error: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchPasaloCourts() async {
    try {
      final t = DateTime.now().millisecondsSinceEpoch;
      final response = await http.get(Uri.parse('$baseUrl/pasalo-courts?t=$t'));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && data['pasaloCourts'] != null) {
          final list = List<Map<String, dynamic>>.from(data['pasaloCourts']);
          return list.where((item) => _isFutureEvent(item['preferred_date'], item['preferred_time'])).toList();
        }
      }
      return [];
    } catch (e) {
      print('fetchPasaloCourts error: $e');
      return [];
    }
  }

  Future<Map<String, dynamic>> requestPasalo(String appointmentId, String email, String name, String phone, {String? proofOfPayment}) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/appointments/$appointmentId/accept-pasalo'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'requesterEmail': email,
          'requesterName': name,
          'requesterPhone': phone,
          if (proofOfPayment != null) 'proofOfPayment': proofOfPayment,
        }),
      );
      if (response.statusCode == 200) {
        return json.decode(response.body);
      }
      return {'success': false, 'message': 'Failed to request pasalo'};
    } catch (e) {
      print('requestPasalo error: $e');
      return {'success': false, 'message': e.toString()};
    }
  }

  Future<List<Map<String, dynamic>>> fetchPasaloRequests(String appointmentId) async {
    try {
      final t = DateTime.now().millisecondsSinceEpoch;
      final response = await http.get(Uri.parse('$baseUrl/appointments/$appointmentId/pasalo-requests?t=$t'));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && data['requests'] != null) {
          return List<Map<String, dynamic>>.from(data['requests']);
        }
      }
      return [];
    } catch (e) {
      print('fetchPasaloRequests error: $e');
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> fetchOutgoingPasaloRequests(String email) async {
    try {
      final t = DateTime.now().millisecondsSinceEpoch;
      final response = await http.get(Uri.parse('$baseUrl/user/pasalo-requests/$email?t=$t'));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && data['requests'] != null) {
          return List<Map<String, dynamic>>.from(data['requests']);
        }
      }
      return [];
    } catch (e) {
      print('fetchOutgoingPasaloRequests error: $e');
      return [];
    }
  }

  Future<bool> acceptPasaloRequest(String requestId) async {
    try {
      final response = await http.post(Uri.parse('$baseUrl/pasalo-requests/$requestId/accept'));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data['success'] == true;
      }
      return false;
    } catch (e) {
      print('acceptPasaloRequest error: $e');
      return false;
    }
  }

  Future<bool> uploadPasaloPayment(String requestId, String proofOfPayment) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/pasalo-requests/$requestId/upload-payment'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'proofOfPayment': proofOfPayment}),
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data['success'] == true;
      }
      return false;
    } catch (e) {
      print('uploadPasaloPayment error: $e');
      return false;
    }
  }

  Future<bool> cancelPasaloAcceptance(String requestId) async {
    try {
      final response = await http.post(Uri.parse('$baseUrl/pasalo-requests/$requestId/cancel-acceptance'));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data['success'] == true;
      }
      return false;
    } catch (e) {
      print('cancelPasaloAcceptance error: $e');
      return false;
    }
  }

  Future<bool> approvePasaloRequest(String requestId) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/pasalo-requests/$requestId/approve'),
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data['success'] == true;
      }
      return false;
    } catch (e) {
      print('approvePasaloRequest error: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchOpenPlays(String email) async {
    try {
      final t = DateTime.now().millisecondsSinceEpoch;
      final response = await http.get(Uri.parse('$baseUrl/open-plays?email=${Uri.encodeComponent(email)}&t=$t'));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && data['openPlays'] != null) {
          final list = List<Map<String, dynamic>>.from(data['openPlays']);
          return list.where((item) => _isFutureEvent(item['preferred_date'], item['preferred_time'])).toList();
        }
      }
      return [];
    } catch (e) {
      print('Error fetching open plays: $e');
      return [];
    }
  }

  Future<Map<String, dynamic>> joinOpenPlay(dynamic appointmentId, String userEmail, String? proofOfPayment, [int guestCount = 0]) async {
    try {
      var request = http.MultipartRequest('POST', Uri.parse('$baseUrl/open-plays/join'));
      request.fields['appointmentId'] = appointmentId.toString();
      request.fields['userEmail'] = userEmail;
      request.fields['guestCount'] = guestCount.toString();
      
      if (proofOfPayment != null) {
        // If proof of payment is base64 string
        request.fields['proofOfPayment'] = proofOfPayment;
      }

      var streamedResponse = await request.send();
      var response = await http.Response.fromStream(streamedResponse);
      
      if (response.statusCode == 200 || response.statusCode == 201) {
        return json.decode(response.body);
      }
      
      try {
        return json.decode(response.body);
      } catch (_) {
        return {'success': false, 'message': 'Server error.'};
      }
    } catch (e) {
      print('Error joining open play: $e');
      return {'success': false, 'message': 'Network error.'};
    }
  }

  Future<bool> updateOpenPlay(int id, Map<String, dynamic> updateData) async {
    try {
      final response = await http.patch(
        Uri.parse('$baseUrl/open-plays/$id'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(updateData),
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data['success'] == true;
      }
      return false;
    } catch (e) {
      print('Error updating open play: $e');
      return false;
    }
  }
  Future<List<Map<String, dynamic>>> fetchHostedOpenPlays(String email) async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/open-plays/hosted/${Uri.encodeComponent(email)}'));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && data['openPlays'] != null) {
          return List<Map<String, dynamic>>.from(data['openPlays']);
        }
      }
      return [];
    } catch (e) {
      print('Error fetching hosted open plays: $e');
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> fetchOpenPlayParticipants(dynamic appointmentId) async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/open-plays/$appointmentId/participants'));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && data['participants'] != null) {
          return List<Map<String, dynamic>>.from(data['participants']);
        }
      }
      return [];
    } catch (e) {
      print('Error fetching open play participants: $e');
      return [];
    }
  }

  Future<bool> updateOpenPlayParticipantStatus(String userEmail, String appointmentIds, String status) async {
    try {
      final response = await http.put(
        Uri.parse('$baseUrl/open-plays/participants/status'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'userEmail': userEmail,
          'appointmentIds': appointmentIds,
          'status': status,
        }),
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data['success'] == true;
      }
      return false;
    } catch (e) {
      print('Error updating participant status: $e');
      return false;
    }
  }

  Future<Map<String, List<String>>> fetchAvailableSlots(String date, String serviceType) async {
    try {
      final t = DateTime.now().millisecondsSinceEpoch;
      final url = Uri.parse('$baseUrl/available-slots?date=$date&serviceType=${Uri.encodeComponent(serviceType)}&t=$t');
      final response = await http.get(url);

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = json.decode(response.body);
        if (data['success'] == true) {
          final List<dynamic> available = data['availableSlots'] ?? [];
          final List<dynamic> booked = data['bookedSlots'] ?? [];
          final List<dynamic> blocked = data['blockedSlots'] ?? [];
          final List<dynamic> offline = data['offlineSlots'] ?? [];
          final List<dynamic> maintenance = data['maintenanceSlots'] ?? [];
          List<String> held = (data['heldSlots'] as List<dynamic>?)?.map((s) => s.toString()).toList() ?? [];

          // Fallback to Supabase RPC get_held_slots if server response did not include heldSlots yet
          if (data['heldSlots'] == null && booked.isNotEmpty) {
            try {
              final rpcRes = await http.post(
                Uri.parse('$_supabaseUrl/rest/v1/rpc/get_held_slots'),
                headers: {
                  'apikey': _supabaseAnonKey,
                  'Authorization': 'Bearer $_supabaseAnonKey',
                  'Content-Type': 'application/json',
                },
                body: json.encode({'p_date': date, 'p_service_type': serviceType}),
              ).timeout(const Duration(seconds: 4));
              if (rpcRes.statusCode >= 200 && rpcRes.statusCode < 300) {
                final rpcData = json.decode(rpcRes.body);
                if (rpcData is List) {
                  held = rpcData
                      .map((row) => (row is Map ? row['preferred_time'] : row)?.toString() ?? '')
                      .where((s) => s.isNotEmpty)
                      .toList();
                }
              }
            } catch (_) {}
          }

          return {
            'availableSlots': available.map((s) => s.toString()).toList(),
            'bookedSlots': booked.map((s) => s.toString()).toList(),
            'heldSlots': held,
            'blockedSlots': blocked.map((s) => s.toString()).toList(),
            'offlineSlots': offline.map((s) => s.toString()).toList(),
            'maintenanceSlots': maintenance.map((s) => s.toString()).toList(),
          };
        }
      }
      return {'availableSlots': [], 'bookedSlots': [], 'heldSlots': [], 'blockedSlots': [], 'offlineSlots': [], 'maintenanceSlots': []};
    } catch (e) {
      print('Error fetching slots: $e');
      return {'availableSlots': [], 'bookedSlots': [], 'heldSlots': [], 'blockedSlots': [], 'offlineSlots': [], 'maintenanceSlots': []};
    }
  }

  // --- Authentication Methods ---

  Future<Map<String, dynamic>> loginUser(String email, String password) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/user/login'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'email': email, 'password': password}),
      );

      final data = json.decode(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('user', json.encode(data['user']));
        return {'success': true, 'user': data['user']};
      }
      return {'success': false, 'message': data['message'] ?? 'Login failed'};
    } catch (e) {
      print('Login error: $e');
      return {'success': false, 'message': 'Network error'};
    }
  }

  Future<Map<String, dynamic>> requestPasswordReset(String email) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/user/forgot-password'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'email': email}),
      );
      final data = json.decode(response.body);
      return data;
    } catch (e) {
      print('Forgot password error: $e');
      return {'success': false, 'message': 'Network error'};
    }
  }

  Future<Map<String, dynamic>> resetPassword(String email, String otp, String newPassword) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/user/reset-password'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'email': email, 'otp': otp, 'newPassword': newPassword}),
      );
      final data = json.decode(response.body);
      return data;
    } catch (e) {
      print('Reset password error: $e');
      return {'success': false, 'message': 'Network error'};
    }
  }

  Future<Map<String, dynamic>> registerUser(Map<String, dynamic> userData) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/user/register'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(userData),
      );

      final data = json.decode(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('user', json.encode(data['user']));
        return {'success': true, 'user': data['user']};
      }
      return {'success': false, 'message': data['message'] ?? 'Registration failed'};
    } catch (e) {
      print('Registration error: $e');
      return {'success': false, 'message': 'Network error'};
    }
  }

  Future<Map<String, dynamic>> googleSignIn(String token, {String role = 'user'}) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/auth/google'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'token': token, 'role': role}),
      );

      final data = json.decode(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('user', json.encode(data['user']));
        return {'success': true, 'user': data['user']};
      }
      return {'success': false, 'message': data['message'] ?? 'Google sign in failed'};
    } catch (e) {
      print('Google sign in error: $e');
      return {'success': false, 'message': 'Network error'};
    }
  }

  Future<Map<String, dynamic>> facebookSignIn(String token, {String role = 'user'}) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/auth/facebook'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'token': token, 'role': role}),
      );

      final data = json.decode(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('user', json.encode(data['user']));
        return {'success': true, 'user': data['user']};
      }
      return {'success': false, 'message': data['message'] ?? 'Facebook sign in failed'};
    } catch (e) {
      print('Facebook sign in error: $e');
      return {'success': false, 'message': 'Network error'};
    }
  }

  Future<List<dynamic>?> fetchUserBookings(String email) async {
    try {
      final t = DateTime.now().millisecondsSinceEpoch;
      final response = await http.get(Uri.parse('$baseUrl/user/bookings/${Uri.encodeComponent(email)}?t=$t'));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          return data['bookings'] ?? [];
        }
      }
      return null; // server error — caller keeps existing data
    } catch (e) {
      print('Fetch bookings error: $e');
      return null; // network error — caller keeps existing data
    }
  }


  Future<bool> cancelUserBooking(int bookingId, String email) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/user/bookings/cancel'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'bookingId': bookingId,
          'email': email,
        }),
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data['success'] == true;
      }
      return false;
    } catch (e) {
      print('Error cancelling user booking: $e');
      return false;
    }
  }
  Future<Map<String, dynamic>> activateBookingAssistant(Map<String, dynamic> data) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/user/booking-assistant'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(data),
      );
      return json.decode(response.body);
    } catch (e) {
      print('Activate booking assistant error: $e');
      return {'success': false, 'message': 'Network error'};
    }
  }


  Future<List<dynamic>> fetchOwnerBookingsAPI(String email) async {
    try {
      final cleanEmail = email.trim();
      final t = DateTime.now().millisecondsSinceEpoch;
      final response = await http
          .get(Uri.parse('$baseUrl/owner/bookings/${Uri.encodeComponent(cleanEmail)}?t=$t'))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          return data['bookings'] ?? [];
        }
      }
      return [];
    } catch (e) {
      print('Fetch owner bookings error: $e');
      return [];
    }
  }

  Future<bool> blockCourtSlot(String ownerEmail, String courtName, String date, String time, {String? playerName, String? blockReason}) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/owner/slots/block'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'ownerEmail': ownerEmail,
          'courtName': courtName,
          'date': date,
          'time': time,
          'playerName': playerName ?? '',
          'blockReason': blockReason ?? '',
        }),
      );
      final data = json.decode(response.body);
      return response.statusCode == 200 && data['success'] == true;
    } catch (e) {
      print('Error blocking slot: $e');
      return false;
    }
  }

  Future<bool> unblockCourtSlot(String courtName, String date, String time) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/owner/slots/unblock'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'courtName': courtName,
          'date': date,
          'time': time,
        }),
      );
      final data = json.decode(response.body);
      return response.statusCode == 200 && data['success'] == true;
    } catch (e) {
      print('Error unblocking slot: $e');
      return false;
    }
  }

  Future<bool> confirmCourtReservation({
    dynamic bookingId,
    String? courtName,
    String? date,
    String? time,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/owner/appointments/confirm'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          if (bookingId != null) 'bookingId': bookingId,
          if (courtName != null) 'courtName': courtName,
          if (date != null) 'date': date,
          if (time != null) 'time': time,
        }),
      );
      final data = json.decode(response.body);
      return response.statusCode == 200 && data['success'] == true;
    } catch (e) {
      print('Error confirming reservation: $e');
      return false;
    }
  }

  Future<bool> cancelCourtReservation(String courtName, String date, String time, {dynamic bookingId}) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/owner/appointments/cancel'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          if (bookingId != null) 'bookingId': bookingId,
          'courtName': courtName,
          'date': date,
          'time': time,
        }),
      );
      final data = json.decode(response.body);
      return response.statusCode == 200 && data['success'] == true;
    } catch (e) {
      print('Error cancelling reservation: $e');
      return false;
    }
  }

  Future<String> fetchRainChance(String dateString) async {
    try {
      final url = Uri.parse('https://api.open-meteo.com/v1/forecast?latitude=14.5995&longitude=120.9842&daily=precipitation_probability_max&timezone=auto&start_date=$dateString&end_date=$dateString');
      final response = await http.get(url);
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['daily'] != null && data['daily']['precipitation_probability_max'] != null && data['daily']['precipitation_probability_max'].isNotEmpty) {
          final prob = data['daily']['precipitation_probability_max'][0];
          return prob != null ? '$prob%' : 'N/A';
        }
      }
      return 'N/A';
    } catch (e) {
      print('Weather fetch error: $e');
      return 'N/A';
    }
  }
  Future<Map<String, dynamic>> addCourt(Map<String, dynamic> courtData) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/courts'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(courtData),
      );
      if (response.statusCode == 201) {
        return {'success': true};
      }
      return {'success': false, 'message': 'Failed to add court'};
    } catch (e) {
      print('Add court error: $e');
      return {'success': false, 'message': 'Network error'};
    }
  }

  Future<Map<String, dynamic>> updateCourt(dynamic id, Map<String, dynamic> courtData) async {
    try {
      final response = await http.put(
        Uri.parse('$baseUrl/courts/$id'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(courtData),
      );
      if (response.statusCode == 200) {
        return json.decode(response.body);
      }
      return {'success': false, 'message': 'Failed to update court'};
    } catch (e) {
      print('Update court error: $e');
      return {'success': false, 'message': 'Network error'};
    }
  }

  Future<bool> deleteCourt(dynamic id) async {
    try {
      final response = await http.delete(
        Uri.parse('$baseUrl/courts/$id'),
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data['success'] == true;
      }
      return false;
    } catch (e) {
      print('Delete court error: $e');
      return false;
    }
  }

  Future<bool> toggleCourtActiveStatus(dynamic courtId, bool isActive) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/courts/$courtId/toggle-active'),
            headers: {'Content-Type': 'application/json'},
            body: json.encode({'active': isActive, 'isActive': isActive}),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data['success'] == true;
      }
      return false;
    } catch (e) {
      print('Toggle court active status error: $e');
      return false;
    }
  }

  Future<List<dynamic>> fetchOwnerCourts(String email) async {
    try {
      final cleanEmail = email.trim();
      final response = await http
          .get(Uri.parse('$baseUrl/courts/${Uri.encodeComponent(cleanEmail)}?t=${DateTime.now().millisecondsSinceEpoch}'))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          return data['courts'] ?? [];
        }
      }
      return [];
    } catch (e) {
      print('Fetch courts error: $e');
      return [];
    }
  }

  Future<Map<String, dynamic>> updateUserProfile(int id, Map<String, dynamic> profileData) async {
    try {
      final response = await http.put(
        Uri.parse('$baseUrl/user/profile/$id'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(profileData),
      );
      final data = json.decode(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        final prefs = await SharedPreferences.getInstance();
        final userStr = prefs.getString('user');
        Map<String, dynamic> mergedUser = {};
        if (userStr != null) {
          try {
            mergedUser = json.decode(userStr);
          } catch (_) {}
        }
        if (data['user'] is Map) {
          mergedUser.addAll(Map<String, dynamic>.from(data['user']));
        }
        final phone = profileData['phone_number'] ?? profileData['phone'] ?? mergedUser['phone'] ?? mergedUser['phone_number'];
        if (phone != null) {
          mergedUser['phone'] = phone;
          mergedUser['phone_number'] = phone;
          mergedUser['phoneNumber'] = phone;
          mergedUser['telephone'] = phone;
          mergedUser['mobile'] = phone;
        }
        await prefs.setString('user', json.encode(mergedUser));
        return {'success': true, 'user': mergedUser};
      }
      return {'success': false, 'message': data['message'] ?? 'Profile update failed'};
    } catch (e) {
      print('Profile update error: $e');
      return {'success': false, 'message': 'Network error'};
    }
  }
  
  // ==================== NOTIFICATIONS ====================

  Future<List<dynamic>> fetchNotifications(String email) async {
    try {
      final t = DateTime.now().millisecondsSinceEpoch;
      final response = await http
          .get(Uri.parse('$baseUrl/notifications/${Uri.encodeComponent(email)}?t=$t'))
          .timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          return data['notifications'] ?? [];
        }
      }
      return [];
    } catch (e) {
      print('Fetch notifications error: $e');
      return [];
    }
  }

  Future<bool> clearNotifications(String email) async {
    try {
      final response = await http.delete(Uri.parse('$baseUrl/notifications/${Uri.encodeComponent(email)}'));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data['success'] == true;
      }
      return false;
    } catch (e) {
      print('Clear notifications error: $e');
      return false;
    }
  }

  Future<bool> triggerBookingSummary(String email) async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/user/booking-assistant/trigger/${Uri.encodeComponent(email)}'));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data['success'] == true;
      }
      return false;
    } catch (e) {
      print('Trigger booking summary error: $e');
      return false;
    }
  }

  Future<bool> sendNotification(String userEmail, String senderEmail, String title, String message) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/notifications'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'user_email': userEmail,
          'sender_email': senderEmail,
          'title': title,
          'message': message,
        }),
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data['success'] == true;
      }
      return false;
    } catch (e) {
      print('Send notification error: $e');
      return false;
    }
  }

  Future<bool> markNotificationAsRead(int id) async {
    try {
      final response = await http.put(Uri.parse('$baseUrl/notifications/$id/read'));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data['success'] == true;
      }
      return false;
    } catch (e) {
      print('Mark notification read error: $e');
      return false;
    }
  }
  Future<String> fetchOwnerEmailByCourtName(String courtName) async {
    return getOwnerEmailByCourt(courtName);
  }

  Future<String> getOwnerEmailByCourt(String courtName) async {
    const String fallbackOwner = 'rodge1109@yahoo.com';
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/courts/owner-by-name?name=${Uri.encodeComponent(courtName)}'),
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && data['owner_email'] != null && (data['owner_email'] as String).isNotEmpty) {
          return data['owner_email'] as String;
        }
      }
      return fallbackOwner;
    } catch (e) {
      print('Get owner email error: $e');
      return fallbackOwner;
    }
  }

  // ==================== MESSAGING ====================

  Future<bool> sendMessage(String senderEmail, String receiverEmail, String courtName, String message) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/messages'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'senderEmail': senderEmail,
          'receiverEmail': receiverEmail,
          'courtName': courtName,
          'message': message,
        }),
      );
      if (response.statusCode == 201) {
        final data = json.decode(response.body);
        return data['success'] == true;
      }
      return false;
    } catch (e) {
      print('Send message error: $e');
      return false;
    }
  }

  Future<List<dynamic>> fetchInbox(String email) async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/messages/inbox/${Uri.encodeComponent(email)}'));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          return data['inbox'] ?? [];
        }
      }
      return [];
    } catch (e) {
      print('Fetch inbox error: $e');
      return [];
    }
  }

  Future<List<dynamic>> fetchChatHistory(String email1, String email2) async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/messages/chat/${Uri.encodeComponent(email1)}/${Uri.encodeComponent(email2)}'));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          return data['messages'] ?? [];
        }
      }
      return [];
    } catch (e) {
      print('Fetch chat history error: $e');
      return [];
    }
  }

  Future<int> fetchUnreadMessagesCount(String email) async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/messages/unread/${Uri.encodeComponent(email)}'))
          .timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          return data['count'] ?? 0;
        }
      }
      return 0;
    } catch (e) {
      print('Fetch unread messages count error: $e');
      return 0;
    }
  }

  Future<List<Map<String, dynamic>>> fetchOpenChallenges(String email) async {
    try {
      final t = DateTime.now().millisecondsSinceEpoch;
      final response = await http.get(Uri.parse('$baseUrl/open-challenges?email=${Uri.encodeComponent(email)}&t=$t'));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && data['challenges'] != null) {
          final list = List<Map<String, dynamic>>.from(data['challenges']);
          return list.where((item) => _isFutureEvent(item['preferred_date'], item['preferred_time'])).toList();
        }
      }
      return [];
    } catch (e) {
      print('Error fetching open challenges: $e');
      return [];
    }
  }

  Future<Map<String, dynamic>> applyToChallenge(int appointmentId, String email, String name) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/challenges/apply'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'appointmentId': appointmentId,
          'challengerEmail': email,
          'challengerName': name,
        }),
      );
      return json.decode(response.body);
    } catch (e) {
      return {'success': false, 'message': 'Failed to apply: $e'};
    }
  }

  Future<List<Map<String, dynamic>>> fetchChallengeRequests(int appointmentId) async {
    try {
      final t = DateTime.now().millisecondsSinceEpoch;
      final response = await http.get(Uri.parse('$baseUrl/challenges/$appointmentId/requests?t=$t'));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && data['requests'] != null) {
          return List<Map<String, dynamic>>.from(data['requests']);
        }
      }
      return [];
    } catch (e) {
      print('Error fetching challenge requests: $e');
      return [];
    }
  }

  Future<Map<String, dynamic>> acceptChallenger(int requestId, int appointmentId) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/challenges/accept'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'requestId': requestId,
          'appointmentId': appointmentId,
        }),
      );
      return json.decode(response.body);
    } catch (e) {
      return {'success': false, 'message': 'Failed to accept: $e'};
    }
  }

  Future<Map<String, dynamic>> redoChallenge(int appointmentId) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/challenges/redo'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'appointmentId': appointmentId,
        }),
      );
      return json.decode(response.body);
    } catch (e) {
      return {'success': false, 'message': 'Failed to redo challenge: $e'};
    }
  }

  Future<String?> getAgoraToken(String channelName) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/agora/token?channelName=$channelName'),
        headers: {'Content-Type': 'application/json'},
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          return data['token'];
        }
      }
      return null;
    } catch (e) {
      print('Error fetching Agora token: $e');
      return null;
    }
  }

  // Upload image (XFile or File) to Cloudinary via backend endpoint
  Future<String?> uploadImageToCloudinary(dynamic imageFile) async {
    try {
      final request = http.MultipartRequest('POST', Uri.parse('$baseUrl/staff/upload'));
      if (kIsWeb) {
        final bytes = await imageFile.readAsBytes();
        final fileName = imageFile.name ?? 'upload_${DateTime.now().millisecondsSinceEpoch}.jpg';
        request.files.add(http.MultipartFile.fromBytes('file', bytes, filename: fileName));
      } else {
        request.files.add(await http.MultipartFile.fromPath('file', imageFile.path));
      }
      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && data['url'] != null) {
          return data['url'].toString();
        }
      }
      return null;
    } catch (e) {
      print('Cloudinary upload error: $e');
      return null;
    }
  }

  // --- MEMBER LOYALTY & CUSTOMER MANAGEMENT ---

  Future<List<CustomerModel>> fetchOwnerCustomers(String ownerEmail) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/owner/customers?owner_email=${Uri.encodeComponent(ownerEmail)}'),
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && data['customers'] != null) {
          final List list = data['customers'];
          return list.map((item) => CustomerModel.fromJson(item)).toList();
        }
      }
      return [];
    } catch (e) {
      print('Error fetching customers: $e');
      return [];
    }
  }

  Future<bool> addOrUpdateCustomer({
    required String ownerEmail,
    required String fullName,
    required String email,
    String? phone,
    bool isMember = false,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/owner/customers'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'owner_email': ownerEmail,
          'full_name': fullName,
          'email': email,
          'phone': phone,
          'is_member': isMember,
        }),
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = json.decode(response.body);
        return data['success'] == true;
      }
      return false;
    } catch (e) {
      print('Error saving customer: $e');
      return false;
    }
  }

  Future<bool> deleteCustomer(dynamic customerId) async {
    try {
      final response = await http.delete(
        Uri.parse('$baseUrl/owner/customers/$customerId'),
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data['success'] == true;
      }
      return false;
    } catch (e) {
      print('Error deleting customer: $e');
      return false;
    }
  }

  Future<LoyaltySettingsModel> fetchLoyaltySettings(String ownerEmail) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/owner/loyalty-settings?owner_email=${Uri.encodeComponent(ownerEmail)}'),
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && data['settings'] != null) {
          return LoyaltySettingsModel.fromJson(data['settings']);
        }
      }
      return LoyaltySettingsModel(ownerEmail: ownerEmail);
    } catch (e) {
      print('Error fetching loyalty settings: $e');
      return LoyaltySettingsModel(ownerEmail: ownerEmail);
    }
  }

  Future<bool> saveLoyaltySettings(LoyaltySettingsModel settings) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/owner/loyalty-settings'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(settings.toJson()),
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = json.decode(response.body);
        return data['success'] == true;
      }
      return false;
    } catch (e) {
      print('Error saving loyalty settings: $e');
      return false;
    }
  }

  Future<CustomerModel?> fetchCustomerLoyaltyStatus(String customerEmail, String ownerEmail) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/customer/loyalty-status?email=${Uri.encodeComponent(customerEmail)}&owner_email=${Uri.encodeComponent(ownerEmail)}'),
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && data['customer'] != null) {
          return CustomerModel.fromJson(data['customer']);
        }
      }
      return null;
    } catch (e) {
      print('Error fetching customer loyalty status: $e');
      return null;
    }
  }

  Future<List<CustomerModel>> fetchAllCustomerLoyalty(String customerEmail) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/customer/all-loyalty?email=${Uri.encodeComponent(customerEmail)}'),
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && data['loyalty_records'] != null) {
          return (data['loyalty_records'] as List)
              .map((item) => CustomerModel.fromJson(item))
              .toList();
        }
      }
      return [];
    } catch (e) {
      print('Error fetching all customer loyalty: $e');
      return [];
    }
  }

  // ==================== SUPER ADMIN / APP OWNER ENDPOINTS ====================

  Future<List<dynamic>> fetchSuperAdminBookings() async {
    try {
      final t = DateTime.now().millisecondsSinceEpoch;

      List<dynamic> allFetchedBookings = [];
      Set<String> seenIds = {};

      // 1. Fetch raw services to get court metadata and owner emails
      Map<String, String> courtOwnerMap = {};
      Set<String> ownerEmails = {'rodge1109@yahoo.com'};

      try {
        final courtsResponse = await http
            .get(Uri.parse('$baseUrl/booking-services?t=$t'))
            .timeout(const Duration(seconds: 10));
        if (courtsResponse.statusCode == 200) {
          final decoded = json.decode(courtsResponse.body);
          final List rawCourts = decoded is List
              ? decoded
              : (decoded is Map && decoded['services'] is List ? decoded['services'] : []);
          for (var c in rawCourts) {
            final email = (c['owner_email'] ?? c['ownerEmail'] ?? '').toString().toLowerCase().trim();
            if (email.isNotEmpty) {
              ownerEmails.add(email);
              if (c['id'] != null) courtOwnerMap[c['id'].toString()] = email;
              if (c['name'] != null) courtOwnerMap[c['name'].toString().toLowerCase().trim()] = email;
            }
          }
        }
      } catch (_) {}

      // 2. Fetch main all-bookings endpoint
      try {
        final response = await http
            .get(Uri.parse('$baseUrl/admin/all-bookings?t=$t'))
            .timeout(const Duration(seconds: 15));

        if (response.statusCode == 200) {
          final data = json.decode(response.body);
          if (data['success'] == true && data['bookings'] != null) {
            for (var b in (data['bookings'] as List)) {
              final idStr = b['id']?.toString();
              if (idStr != null && !seenIds.contains(idStr)) {
                seenIds.add(idStr);

                String owner = (b['owner_email'] ?? b['court_owner'] ?? '').toString().toLowerCase().trim();
                if (owner.isEmpty && b['specialist_id'] != null && courtOwnerMap.containsKey(b['specialist_id'].toString())) {
                  owner = courtOwnerMap[b['specialist_id'].toString()]!;
                }
                if (owner.isEmpty) {
                  String cName = (b['court_name'] ?? b['service_type'] ?? '').toString().toLowerCase().trim();
                  if (courtOwnerMap.containsKey(cName)) {
                    owner = courtOwnerMap[cName]!;
                  }
                }
                b['owner_email'] = owner;
                allFetchedBookings.add(b);
              }
            }
          }
        }
      } catch (_) {}

      // 3. Fetch owner-specific bookings endpoints to ensure no owner's bookings are missed
      for (var email in ownerEmails) {
        try {
          final bResponse = await http
              .get(Uri.parse('$baseUrl/owner/bookings/${Uri.encodeComponent(email)}?t=$t'))
              .timeout(const Duration(seconds: 5));
          if (bResponse.statusCode == 200) {
            final bData = json.decode(bResponse.body);
            if (bData['success'] == true && bData['bookings'] != null) {
              for (var b in bData['bookings']) {
                final idStr = b['id']?.toString();
                if (idStr != null && !seenIds.contains(idStr)) {
                  seenIds.add(idStr);
                  b['owner_email'] = email;
                  allFetchedBookings.add(b);
                } else if (idStr != null) {
                  final existing = allFetchedBookings.firstWhere(
                    (item) => item['id']?.toString() == idStr,
                    orElse: () => null,
                  );
                  if (existing != null && (existing['owner_email'] == null || existing['owner_email'].toString().isEmpty)) {
                    existing['owner_email'] = email;
                  }
                }
              }
            }
          }
        } catch (_) {}
      }

      return allFetchedBookings;
    } catch (e) {
      print('Super Admin fetch error: $e');
      return [];
    }
  }

  Future<Map<String, dynamic>> fetchSuperAdminEarnings({String? startDate, String? endDate}) async {
    try {
      String url = '$baseUrl/admin/earnings';
      if (startDate != null && endDate != null) {
        url += '?startDate=$startDate&endDate=$endDate';
      }
      final response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          return data;
        }
      }
      
      // Fallback: fetch owner earnings for admin or fallback data
      final fallback = await fetchOwnerEarnings('rodge1109@yahoo.com', startDate: startDate, endDate: endDate);
      if (fallback['success'] == true) {
        final List transactions = fallback['transactions'] ?? [];
        double gross = (fallback['grossEarnings'] ?? 0).toDouble();
        // ₱15.00 flat service fee per booking session
        double totalAppServiceFee = transactions.length * 15.00;
        double totalNetToOwners = gross - totalAppServiceFee;
        if (totalNetToOwners < 0) totalNetToOwners = 0;

        return {
          'success': true,
          'grossEarnings': gross,
          'totalServiceFee': totalAppServiceFee,
          'totalNetEarnings': totalNetToOwners,
          'transactions': transactions,
        };
      }
      return {'success': false, 'message': 'Failed to fetch admin earnings'};
    } catch (e) {
      print('Fetch super admin earnings error: $e');
      return {'success': false, 'message': e.toString()};
    }
  }

  // ==================== COURT OWNER LEDGER ====================
  Future<List<LedgerOwnerSummary>> fetchLedgerOwners() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/ledger/owners')).timeout(const Duration(seconds: 15));
      if (response.statusCode == 200 && !response.body.trim().startsWith('<')) {
        final data = json.decode(response.body);
        if (data['success'] == true && data['owners'] is List) {
          final list = (data['owners'] as List)
              .map((item) => LedgerOwnerSummary.fromJson(item))
              .toList();
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('cached_ledger_owners', response.body);
          return list;
        }
      }
    } catch (e) {
      print('Fetch ledger owners online error: $e');
    }

    // Fallback to cached owners if available
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedStr = prefs.getString('cached_ledger_owners');
      if (cachedStr != null && cachedStr.isNotEmpty && !cachedStr.trim().startsWith('<')) {
        final data = json.decode(cachedStr);
        if (data['success'] == true && data['owners'] is List) {
          return (data['owners'] as List)
              .map((item) => LedgerOwnerSummary.fromJson(item))
              .toList();
        }
      }
    } catch (_) {}

    return [];
  }

  Future<Map<String, dynamic>> fetchOwnerLedger(String ownerEmail, {String? startDate, String? endDate, String? search}) async {
    String cleanEmail = ownerEmail.trim().toLowerCase();
    
    // 1. Try remote API
    try {
      String url = '$baseUrl/ledger/${Uri.encodeComponent(ownerEmail)}';
      List<String> queryParams = [];
      if (startDate != null && startDate.isNotEmpty && endDate != null && endDate.isNotEmpty) {
        queryParams.add('startDate=$startDate');
        queryParams.add('endDate=$endDate');
      }
      if (search != null && search.trim().isNotEmpty) {
        queryParams.add('search=${Uri.encodeComponent(search.trim())}');
      }
      if (queryParams.isNotEmpty) {
        url += '?${queryParams.join('&')}';
      }

      final response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 15));
      if (response.statusCode == 200 && !response.body.trim().startsWith('<')) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          List<LedgerEntryModel> entries = [];
          if (data['entries'] is List) {
            entries = (data['entries'] as List)
                .map((e) => LedgerEntryModel.fromJson(e))
                .toList();
          }
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('local_ledger_$cleanEmail', json.encode(data['entries'] ?? []));
          return {
            'success': true,
            'owner_email': data['owner_email'] ?? ownerEmail,
            'total_charges': (data['total_charges'] ?? 0.0).toDouble(),
            'total_payments': (data['total_payments'] ?? 0.0).toDouble(),
            'current_balance': (data['current_balance'] ?? 0.0).toDouble(),
            'entries': entries,
          };
        }
      }
    } catch (e) {
      print('Fetch owner ledger online error: $e');
    }

    // 2. Fallback to local persistence
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedStr = prefs.getString('local_ledger_$cleanEmail');
      List<dynamic> rawList = [];
      if (cachedStr != null && cachedStr.isNotEmpty && !cachedStr.trim().startsWith('<')) {
        rawList = json.decode(cachedStr) as List? ?? [];
      }

      List<LedgerEntryModel> entries = [];
      double runningBal = 0.0;
      double totCharges = 0.0;
      double totPayments = 0.0;

      for (var r in rawList) {
        if (r is Map<String, dynamic>) {
          final e = LedgerEntryModel.fromJson(r);
          if (startDate != null && endDate != null && e.transactionDate.isNotEmpty) {
            if (e.transactionDate.compareTo(startDate) < 0 || e.transactionDate.compareTo(endDate) > 0) {
              continue;
            }
          }
          if (search != null && search.trim().isNotEmpty) {
            final q = search.trim().toLowerCase();
            if (!e.particulars.toLowerCase().contains(q) && !(e.referenceNumber ?? '').toLowerCase().contains(q)) {
              continue;
            }
          }

          totCharges += e.charges;
          totPayments += e.payment;
          runningBal += (e.charges - e.payment);

          entries.add(LedgerEntryModel(
            id: e.id,
            ownerEmail: e.ownerEmail,
            venueName: e.venueName,
            transactionDate: e.transactionDate,
            particulars: e.particulars,
            type: e.type,
            amount: e.amount,
            charges: e.charges,
            payment: e.payment,
            runningBalance: runningBal,
            referenceNumber: e.referenceNumber,
            notes: e.notes,
            createdBy: e.createdBy,
            createdAt: e.createdAt,
            updatedAt: e.updatedAt,
          ));
        }
      }

      return {
        'success': true,
        'owner_email': ownerEmail,
        'total_charges': totCharges,
        'total_payments': totPayments,
        'current_balance': runningBal,
        'entries': entries,
      };
    } catch (e) {
      return {'success': false, 'message': e.toString(), 'entries': <LedgerEntryModel>[]};
    }
  }

  Future<Map<String, dynamic>> createLedgerEntry({
    required String ownerEmail,
    String? venueName,
    required String transactionDate,
    required String particulars,
    required String type,
    required double amount,
    String? referenceNumber,
    String? notes,
    String? createdBy,
  }) async {
    String cleanEmail = ownerEmail.trim().toLowerCase();

    // 1. Try remote API
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/ledger'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'owner_email': ownerEmail,
          'venue_name': venueName,
          'transaction_date': transactionDate,
          'particulars': particulars,
          'type': type,
          'amount': amount,
          'reference_number': referenceNumber,
          'notes': notes,
          'created_by': createdBy,
        }),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 200 || response.statusCode == 201) {
        if (!response.body.trim().startsWith('<')) {
          final data = json.decode(response.body);
          if (data['success'] == true) {
            // Also update local cache
            try {
              final prefs = await SharedPreferences.getInstance();
              final cachedStr = prefs.getString('local_ledger_$cleanEmail');
              List<dynamic> list = cachedStr != null ? (json.decode(cachedStr) as List? ?? []) : [];
              list.add(data['entry'] ?? {
                'id': DateTime.now().millisecondsSinceEpoch,
                'owner_email': ownerEmail,
                'venue_name': venueName,
                'transaction_date': transactionDate,
                'particulars': particulars,
                'type': type,
                'amount': amount,
                'reference_number': referenceNumber,
                'notes': notes,
                'created_by': createdBy,
              });
              await prefs.setString('local_ledger_$cleanEmail', json.encode(list));
            } catch (_) {}

            return data;
          }
        }
      }
    } catch (e) {
      print('Create ledger entry remote error: $e');
    }

    // 2. Fallback to local storage
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedStr = prefs.getString('local_ledger_$cleanEmail');
      List<dynamic> list = cachedStr != null ? (json.decode(cachedStr) as List? ?? []) : [];
      final newEntry = {
        'id': DateTime.now().millisecondsSinceEpoch,
        'owner_email': ownerEmail,
        'venue_name': venueName,
        'transaction_date': transactionDate,
        'particulars': particulars,
        'type': type,
        'amount': amount,
        'charges': type.toLowerCase() == 'charge' ? amount : 0.0,
        'payment': type.toLowerCase() == 'payment' ? amount : 0.0,
        'reference_number': referenceNumber,
        'notes': notes,
        'created_by': createdBy,
        'created_at': DateTime.now().toIso8601String(),
      };
      list.add(newEntry);
      await prefs.setString('local_ledger_$cleanEmail', json.encode(list));

      return {
        'success': true,
        'message': 'Transaction recorded successfully.',
        'entry': newEntry,
      };
    } catch (e) {
      return {'success': false, 'message': 'Failed to save transaction: $e'};
    }
  }

  Future<Map<String, dynamic>> updateLedgerEntry(
    int id, {
    required String ownerEmail,
    String? venueName,
    required String transactionDate,
    required String particulars,
    required String type,
    required double amount,
    String? referenceNumber,
    String? notes,
  }) async {
    String cleanEmail = ownerEmail.trim().toLowerCase();

    // 1. Try remote API
    try {
      final response = await http.put(
        Uri.parse('$baseUrl/ledger/$id'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'owner_email': ownerEmail,
          'venue_name': venueName,
          'transaction_date': transactionDate,
          'particulars': particulars,
          'type': type,
          'amount': amount,
          'reference_number': referenceNumber,
          'notes': notes,
        }),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 200 && !response.body.trim().startsWith('<')) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          return data;
        }
      }
    } catch (e) {
      print('Update ledger entry remote error: $e');
    }

    // 2. Fallback to local storage update
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedStr = prefs.getString('local_ledger_$cleanEmail');
      if (cachedStr != null && cachedStr.isNotEmpty) {
        List<dynamic> list = json.decode(cachedStr) as List? ?? [];
        for (int i = 0; i < list.length; i++) {
          if (list[i] is Map && list[i]['id'] == id) {
            list[i] = {
              ...list[i],
              'transaction_date': transactionDate,
              'particulars': particulars,
              'type': type,
              'amount': amount,
              'charges': type.toLowerCase() == 'charge' ? amount : 0.0,
              'payment': type.toLowerCase() == 'payment' ? amount : 0.0,
              'reference_number': referenceNumber,
              'notes': notes,
              'updated_at': DateTime.now().toIso8601String(),
            };
            break;
          }
        }
        await prefs.setString('local_ledger_$cleanEmail', json.encode(list));
      }
      return {'success': true, 'message': 'Transaction updated successfully.'};
    } catch (e) {
      return {'success': false, 'message': e.toString()};
    }
  }

  Future<Map<String, dynamic>> deleteLedgerEntry(int id) async {
    // 1. Try remote API
    try {
      final response = await http.delete(
        Uri.parse('$baseUrl/ledger/$id'),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 200 && !response.body.trim().startsWith('<')) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          return data;
        }
      }
    } catch (e) {
      print('Delete ledger entry remote error: $e');
    }

    // 2. Fallback to local storage delete across all cached keys
    try {
      final prefs = await SharedPreferences.getInstance();
      final keys = prefs.getKeys().where((k) => k.startsWith('local_ledger_'));
      for (var k in keys) {
        final str = prefs.getString(k);
        if (str != null && str.isNotEmpty) {
          List<dynamic> list = json.decode(str) as List? ?? [];
          final origLen = list.length;
          list.removeWhere((item) => item is Map && item['id'] == id);
          if (list.length != origLen) {
            await prefs.setString(k, json.encode(list));
            break;
          }
        }
      }
      return {'success': true, 'message': 'Transaction deleted successfully.'};
    } catch (e) {
      return {'success': false, 'message': e.toString()};
    }
  }

  static const String _supabaseUrl = 'https://zhtyktlktykotyzhxyps.supabase.co';
  static const String _supabaseAnonKey = 'sb_publishable_KE2xNib4kr-vqqvDRleKAg_NfD07o1a';

  Future<int?> logBookingAttempt({
    int? logId,
    required String customerName,
    required String customerEmail,
    required String customerPhone,
    required String venueName,
    required String courtNames,
    required String bookingDate,
    required String timeSlots,
    required double totalAmount,
    String paymentMethod = 'GCash',
    String? referenceNumber,
    required String stage,
    String? errorMessage,
    Map<String, dynamic>? metadata,
  }) async {
    // 1. Try direct Supabase PostgREST for zero-latency, high reliability
    try {
      final headers = {
        'apikey': _supabaseAnonKey,
        'Authorization': 'Bearer $_supabaseAnonKey',
        'Content-Type': 'application/json',
        'Prefer': 'return=representation',
      };

      final payload = {
        'customer_name': customerName,
        'customer_email': customerEmail,
        'customer_phone': customerPhone,
        'venue_name': venueName,
        'court_names': courtNames,
        if (bookingDate.isNotEmpty) 'booking_date': bookingDate,
        'time_slots': timeSlots,
        'total_amount': totalAmount,
        'payment_method': paymentMethod,
        if (referenceNumber != null && referenceNumber.isNotEmpty) 'reference_number': referenceNumber,
        'stage': stage,
        if (errorMessage != null) 'error_message': errorMessage,
        if (metadata != null) 'metadata': metadata,
      };

      http.Response response;
      if (logId != null) {
        response = await http.patch(
          Uri.parse('$_supabaseUrl/rest/v1/pickle_booking_logs?id=eq.$logId'),
          headers: headers,
          body: json.encode(payload),
        ).timeout(const Duration(seconds: 7));
      } else {
        response = await http.post(
          Uri.parse('$_supabaseUrl/rest/v1/pickle_booking_logs'),
          headers: headers,
          body: json.encode(payload),
        ).timeout(const Duration(seconds: 7));
      }

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = json.decode(response.body);
        if (data is List && data.isNotEmpty && data[0]['id'] != null) {
          return int.tryParse(data[0]['id'].toString());
        }
      }
    } catch (e) {
      debugPrint('Supabase direct log error: $e');
    }

    // 2. Fallback to Render backend server
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/booking-logs'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'logId': logId,
          'customerName': customerName,
          'customerEmail': customerEmail,
          'customerPhone': customerPhone,
          'venueName': venueName,
          'courtNames': courtNames,
          'bookingDate': bookingDate,
          'timeSlots': timeSlots,
          'totalAmount': totalAmount,
          'paymentMethod': paymentMethod,
          'referenceNumber': referenceNumber,
          'stage': stage,
          'errorMessage': errorMessage,
          'metadata': metadata,
        }),
      ).timeout(const Duration(seconds: 7));

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = json.decode(response.body);
        if (data['success'] == true && data['log'] != null) {
          return int.tryParse(data['log']['id'].toString());
        }
      }
    } catch (e) {
      print('Error logging booking attempt: $e');
    }
    return null;
  }

  Future<List<dynamic>> fetchBookingLogs({
    String? email,
    String? phone,
    String? ref,
    String? venue,
    String? date,
    int limit = 100,
  }) async {
    // 1. Try direct Supabase PostgREST
    try {
      final headers = {
        'apikey': _supabaseAnonKey,
        'Authorization': 'Bearer $_supabaseAnonKey',
      };

      String query = '$_supabaseUrl/rest/v1/pickle_booking_logs?select=*&order=created_at.desc&limit=$limit';
      if (venue != null && venue.isNotEmpty) {
        query += '&venue_name=ilike.*${Uri.encodeComponent(venue.trim())}*';
      }
      if (email != null && email.isNotEmpty) {
        query += '&customer_email=ilike.*${Uri.encodeComponent(email.trim())}*';
      }
      if (phone != null && phone.isNotEmpty) {
        query += '&customer_phone=ilike.*${Uri.encodeComponent(phone.trim())}*';
      }
      if (ref != null && ref.isNotEmpty) {
        query += '&reference_number=ilike.*${Uri.encodeComponent(ref.trim())}*';
      }
      if (date != null && date.isNotEmpty) {
        query += '&booking_date=eq.$date';
      }

      final response = await http.get(Uri.parse(query), headers: headers).timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data is List) {
          return data;
        }
      }
    } catch (e) {
      debugPrint('Supabase direct fetch logs error: $e');
    }

    // 2. Fallback to Render backend server
    try {
      final queryParams = <String, String>{
        'limit': limit.toString(),
      };
      if (email != null && email.isNotEmpty) queryParams['email'] = email;
      if (phone != null && phone.isNotEmpty) queryParams['phone'] = phone;
      if (ref != null && ref.isNotEmpty) queryParams['ref'] = ref;
      if (venue != null && venue.isNotEmpty) queryParams['venue'] = venue;
      if (date != null && date.isNotEmpty) queryParams['date'] = date;

      final uri = Uri.parse('$baseUrl/booking-logs').replace(queryParameters: queryParams);
      final response = await http.get(uri).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200 && !response.body.trim().startsWith('<')) {
        final data = json.decode(response.body);
        if (data['success'] == true && data['logs'] is List) {
          return data['logs'];
        }
      }
    } catch (e) {
      print('Error fetching booking logs: $e');
    }
    return [];
  }

  // ==================== COACHES API ====================

  Future<List<CoachModel>> fetchCoaches({String? search}) async {
    try {
      final t = DateTime.now().millisecondsSinceEpoch;
      final params = <String, String>{'t': t.toString()};
      if (search != null && search.trim().isNotEmpty) {
        params['search'] = search.trim();
      }
      final uri = Uri.parse('$baseUrl/coaches').replace(queryParameters: params);
      final response = await http.get(uri).timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && data['coaches'] is List) {
          return (data['coaches'] as List)
              .map((e) => CoachModel.fromJson(Map<String, dynamic>.from(e)))
              .toList();
        }
      }
    } catch (e) {
      print('Error fetching coaches: $e');
    }
    return [];
  }

  Future<CoachModel?> fetchCoachBySlug(String slug) async {
    try {
      final t = DateTime.now().millisecondsSinceEpoch;
      final response = await http
          .get(Uri.parse('$baseUrl/coaches/slug/${Uri.encodeComponent(slug.trim())}?t=$t'))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && data['coach'] != null) {
          return CoachModel.fromJson(Map<String, dynamic>.from(data['coach']));
        }
      }
    } catch (e) {
      print('Error fetching coach by slug: $e');
    }
    return null;
  }

  Future<CoachModel?> fetchCoachByEmail(String email) async {
    try {
      final t = DateTime.now().millisecondsSinceEpoch;
      final response = await http
          .get(Uri.parse('$baseUrl/coaches/by-email/${Uri.encodeComponent(email.trim())}?t=$t'))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && data['coach'] != null) {
          return CoachModel.fromJson(Map<String, dynamic>.from(data['coach']));
        }
      }
    } catch (e) {
      print('Error fetching coach by email: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>> applyAsCoach(Map<String, dynamic> payload) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/coaches/apply'),
            headers: {'Content-Type': 'application/json'},
            body: json.encode(payload),
          )
          .timeout(const Duration(seconds: 20));
      return Map<String, dynamic>.from(json.decode(response.body));
    } catch (e) {
      return {'success': false, 'message': 'Connection error: $e'};
    }
  }

  Future<Map<String, dynamic>> updateCoachProfile(int coachId, Map<String, dynamic> payload) async {
    try {
      final response = await http
          .put(
            Uri.parse('$baseUrl/coaches/$coachId'),
            headers: {'Content-Type': 'application/json'},
            body: json.encode(payload),
          )
          .timeout(const Duration(seconds: 20));
      return Map<String, dynamic>.from(json.decode(response.body));
    } catch (e) {
      return {'success': false, 'message': 'Connection error: $e'};
    }
  }

  Future<Map<String, List<String>>> fetchCoachAvailableSlots(int coachId, String date) async {
    try {
      final t = DateTime.now().millisecondsSinceEpoch;
      final response = await http
          .get(Uri.parse('$baseUrl/coaches/$coachId/available-slots?date=$date&t=$t'))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          return {
            'availableSlots': (data['availableSlots'] as List? ?? []).map((e) => e.toString()).toList(),
            'bookedSlots': (data['bookedSlots'] as List? ?? []).map((e) => e.toString()).toList(),
            'blockedSlots': (data['blockedSlots'] as List? ?? []).map((e) => e.toString()).toList(),
            'offlineSlots': (data['offlineSlots'] as List? ?? []).map((e) => e.toString()).toList(),
            'maintenanceSlots': (data['maintenanceSlots'] as List? ?? []).map((e) => e.toString()).toList(),
          };
        }
      }
    } catch (e) {
      print('Error fetching coach slots: $e');
    }
    return {'availableSlots': [], 'bookedSlots': [], 'blockedSlots': [], 'offlineSlots': [], 'maintenanceSlots': []};
  }

  Future<Map<String, dynamic>> bookCoachSession(int coachId, Map<String, dynamic> payload) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/coaches/$coachId/book'),
            headers: {'Content-Type': 'application/json'},
            body: json.encode(payload),
          )
          .timeout(const Duration(seconds: 20));
      return Map<String, dynamic>.from(json.decode(response.body));
    } catch (e) {
      return {'success': false, 'message': 'Connection error: $e'};
    }
  }

  Future<List<dynamic>> fetchCoachBookings(int coachId) async {
    try {
      final t = DateTime.now().millisecondsSinceEpoch;
      final response = await http
          .get(Uri.parse('$baseUrl/coaches/$coachId/bookings?t=$t'))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && data['bookings'] is List) {
          return data['bookings'];
        }
      }
    } catch (e) {
      print('Error fetching coach bookings: $e');
    }
    return [];
  }

  Future<bool> blockCoachSlot(int coachId, String date, String time, {String? playerName, String? blockReason}) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/coaches/$coachId/slots/block'),
            headers: {'Content-Type': 'application/json'},
            body: json.encode({
              'date': date,
              'time': time,
              'playerName': playerName ?? '',
              'blockReason': blockReason ?? '',
            }),
          )
          .timeout(const Duration(seconds: 15));
      final data = json.decode(response.body);
      return response.statusCode == 200 && data['success'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> unblockCoachSlot(int coachId, String date, String time) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/coaches/$coachId/slots/unblock'),
            headers: {'Content-Type': 'application/json'},
            body: json.encode({'date': date, 'time': time}),
          )
          .timeout(const Duration(seconds: 15));
      final data = json.decode(response.body);
      return response.statusCode == 200 && data['success'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> updateCoachBookingStatus(dynamic bookingId, String status) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/coach-bookings/$bookingId/status'),
            headers: {'Content-Type': 'application/json'},
            body: json.encode({'status': status}),
          )
          .timeout(const Duration(seconds: 15));
      final data = json.decode(response.body);
      return response.statusCode == 200 && data['success'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<List<CoachModel>> fetchAdminCoaches() async {
    try {
      final t = DateTime.now().millisecondsSinceEpoch;
      final response = await http
          .get(Uri.parse('$baseUrl/admin/coaches?t=$t'))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && data['coaches'] is List) {
          return (data['coaches'] as List)
              .map((e) => CoachModel.fromJson(Map<String, dynamic>.from(e)))
              .toList();
        }
      }
    } catch (e) {
      print('Error fetching admin coaches: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>> reviewCoachAdmin(
    int coachId, {
    String? approvalStatus,
    double? serviceFee,
    bool? isVerified,
    bool? active,
  }) async {
    try {
      final body = <String, dynamic>{};
      if (approvalStatus != null) body['approvalStatus'] = approvalStatus;
      if (serviceFee != null) body['serviceFee'] = serviceFee;
      if (isVerified != null) body['isVerified'] = isVerified;
      if (active != null) body['active'] = active;

      final response = await http
          .post(
            Uri.parse('$baseUrl/admin/coaches/$coachId/review'),
            headers: {'Content-Type': 'application/json'},
            body: json.encode(body),
          )
          .timeout(const Duration(seconds: 15));
      return Map<String, dynamic>.from(json.decode(response.body));
    } catch (e) {
      return {'success': false, 'message': 'Connection error: $e'};
    }
  }

  // ==================== COACH REVIEWS & RATINGS ====================

  Future<Map<String, dynamic>> fetchCoachReviews(int coachId) async {
    try {
      final t = DateTime.now().millisecondsSinceEpoch;
      final response = await http
          .get(Uri.parse('$baseUrl/coaches/$coachId/reviews?t=$t'))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          final reviews = (data['reviews'] as List? ?? [])
              .map((e) => CoachReviewModel.fromJson(Map<String, dynamic>.from(e)))
              .toList();
          final rawDist = data['distribution'] is Map ? Map<String, dynamic>.from(data['distribution']) : {};
          final dist = <int, int>{
            5: int.tryParse((rawDist['5'] ?? '0').toString()) ?? 0,
            4: int.tryParse((rawDist['4'] ?? '0').toString()) ?? 0,
            3: int.tryParse((rawDist['3'] ?? '0').toString()) ?? 0,
            2: int.tryParse((rawDist['2'] ?? '0').toString()) ?? 0,
            1: int.tryParse((rawDist['1'] ?? '0').toString()) ?? 0,
          };
          return {
            'avgRating': double.tryParse((data['avgRating'] ?? '0').toString()) ?? 0.0,
            'reviewCount': int.tryParse((data['reviewCount'] ?? reviews.length).toString()) ?? reviews.length,
            'distribution': dist,
            'reviews': reviews,
          };
        }
      }
    } catch (e) {
      print('Error fetching coach reviews: $e');
    }
    return {
      'avgRating': 0.0,
      'reviewCount': 0,
      'distribution': <int, int>{5: 0, 4: 0, 3: 0, 2: 0, 1: 0},
      'reviews': <CoachReviewModel>[],
    };
  }

  Future<Map<String, dynamic>> submitCoachReview(
    int coachId, {
    required String studentName,
    String studentEmail = '',
    required int rating,
    required String comment,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/coaches/$coachId/reviews'),
            headers: {'Content-Type': 'application/json'},
            body: json.encode({
              'studentName': studentName.trim(),
              'studentEmail': studentEmail.trim(),
              'rating': rating,
              'comment': comment.trim(),
            }),
          )
          .timeout(const Duration(seconds: 15));
      return Map<String, dynamic>.from(json.decode(response.body));
    } catch (e) {
      return {'success': false, 'message': 'Connection error: $e'};
    }
  }

  Future<Map<String, dynamic>> fetchCoachReviewsForManage(int coachId) async {
    try {
      final t = DateTime.now().millisecondsSinceEpoch;
      final response = await http
          .get(Uri.parse('$baseUrl/coaches/$coachId/reviews/manage?t=$t'))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          final reviews = (data['reviews'] as List? ?? [])
              .map((e) => CoachReviewModel.fromJson(Map<String, dynamic>.from(e)))
              .toList();
          return {
            'pendingCount': int.tryParse((data['pendingCount'] ?? '0').toString()) ?? 0,
            'approvedCount': int.tryParse((data['approvedCount'] ?? '0').toString()) ?? 0,
            'avgRating': double.tryParse((data['avgRating'] ?? '0').toString()) ?? 0.0,
            'reviews': reviews,
          };
        }
      }
    } catch (e) {
      print('Error fetching coach manage reviews: $e');
    }
    return {'pendingCount': 0, 'approvedCount': 0, 'avgRating': 0.0, 'reviews': <CoachReviewModel>[]};
  }

  Future<Map<String, dynamic>> updateCoachReviewStatus(
    int reviewId, {
    String? status,
    String? coachReply,
  }) async {
    try {
      final body = <String, dynamic>{};
      if (status != null) body['status'] = status;
      if (coachReply != null) body['coachReply'] = coachReply;

      final response = await http
          .post(
            Uri.parse('$baseUrl/coach-reviews/$reviewId/status'),
            headers: {'Content-Type': 'application/json'},
            body: json.encode(body),
          )
          .timeout(const Duration(seconds: 15));
      return Map<String, dynamic>.from(json.decode(response.body));
    } catch (e) {
      return {'success': false, 'message': 'Connection error: $e'};
    }
  }
}

