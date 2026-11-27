import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/detection.dart';

/// Talks to our own self-hosted server (visitor_server/) instead of
/// Firebase Firestore/Storage. The ESP32 POSTs photos there directly;
/// this just reads the JSON list back over plain HTTP.
///
/// Set your deployed server's URL and API key once in Settings (or hardcode
/// them below) — both must match what you put in firebase_config.h / the
/// server's .env on Render.
class ApiService {
  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;
  ApiService._internal();

  static const _serverUrlKey = 'server_url';
  static const _apiKeyKey = 'server_api_key';

  Future<String?> getServerUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_serverUrlKey);
  }

  Future<void> setServerUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    // Strip any trailing slash so endpoint URLs join cleanly.
    await prefs.setString(_serverUrlKey, url.replaceAll(RegExp(r'/+$'), ''));
  }

  Future<String?> getApiKey() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_apiKeyKey);
  }

  Future<void> setApiKey(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_apiKeyKey, key);
  }

  Future<List<Detection>> fetchDetections({int limit = 50}) async {
    final base = await getServerUrl();
    if (base == null || base.isEmpty) return [];
    try {
      final res = await http
          .get(Uri.parse('$base/detections?limit=$limit'))
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return [];
      final List data = jsonDecode(res.body);
      return data.map((e) => Detection.fromJson(e)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<bool> deleteDetection(String id) async {
    final base = await getServerUrl();
    final key = await getApiKey();
    if (base == null || base.isEmpty) return false;
    try {
      final res = await http
          .delete(Uri.parse('$base/detections/$id'), headers: {'x-api-key': key ?? ''})
          .timeout(const Duration(seconds: 15));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }


  // ---- Camera status and control, all routed through the server so they
  // work from anywhere (not just on the camera's home WiFi). ----

  /// Returns {online, monitoring}, or null if the server can't be reached.
  Future<Map<String, dynamic>?> getDeviceStatus() async {
    final base = await getServerUrl();
    if (base == null || base.isEmpty) return null;
    try {
      final res = await http
          .get(Uri.parse('$base/device/status'))
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return null;
      return jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<bool> setMonitoring(bool on) async {
    final base = await getServerUrl();
    final key = await getApiKey();
    if (base == null || base.isEmpty) return false;
    try {
      final res = await http
          .post(
            Uri.parse('$base/device/monitoring'),
            headers: {'x-api-key': key ?? '', 'Content-Type': 'application/json'},
            body: jsonEncode({'on': on}),
          )
          .timeout(const Duration(seconds: 15));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Asks the camera (via the server) to take a photo on its next check-in.
  Future<bool> requestCapture() async {
    final base = await getServerUrl();
    final key = await getApiKey();
    if (base == null || base.isEmpty) return false;
    try {
      final res = await http
          .post(Uri.parse('$base/device/capture'), headers: {'x-api-key': key ?? ''})
          .timeout(const Duration(seconds: 15));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Simple reachability check for the Settings screen.
  Future<bool> testConnection() async {
    final base = await getServerUrl();
    if (base == null || base.isEmpty) return false;
    try {
      final res = await http.get(Uri.parse('$base/health')).timeout(const Duration(seconds: 10));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Polls fetchDetections() on an interval — used by Home/History screens
  /// in place of Firestore's live snapshots, since this is plain HTTP.
  Stream<List<Detection>> watchDetections({
    int limit = 50,
    Duration interval = const Duration(seconds: 10),
  }) async* {
    while (true) {
      yield await fetchDetections(limit: limit);
      await Future.delayed(interval);
    }
  }
}
