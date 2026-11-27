import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Handles the locally-stored ESP32 device IP and the two optional
/// local-network calls (status check, on-demand capture).
///
/// These talk directly to the ESP32 over the local WiFi network and are
/// separate from the Firebase upload path the device uses automatically
/// on detection. They require a small HTTP server on the ESP32 exposing
/// GET /status and GET /capture (see firmware notes).
class DeviceService {
  static const _ipKey = 'esp32_ip';
  static const _monitoringKey = 'monitoring_enabled';

  Future<String?> getDeviceIp() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_ipKey);
  }

  Future<void> setDeviceIp(String ip) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_ipKey, ip);
  }

  Future<bool> getMonitoringEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_monitoringKey) ?? true;
  }

  Future<void> setMonitoringEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_monitoringKey, enabled);
    // If your firmware exposes a toggle endpoint, call it here too, e.g.:
    // final ip = await getDeviceIp();
    // if (ip != null) {
    //   await http.get(Uri.parse('http://$ip/monitoring?on=${enabled ? 1 : 0}'))
    //       .timeout(const Duration(seconds: 3));
    // }
  }

  /// Returns true if the device answered on the local network.
  Future<bool> testConnection(String ip) async {
    try {
      final res = await http
          .get(Uri.parse('http://$ip/status'))
          .timeout(const Duration(seconds: 4));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Asks the device to capture and upload a photo right now.
  Future<bool> requestCaptureNow(String ip) async {
    try {
      final res = await http
          .get(Uri.parse('http://$ip/capture'))
          .timeout(const Duration(seconds: 8));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>?> getDeviceStatus(String ip) async {
    try {
      final res = await http
          .get(Uri.parse('http://$ip/status'))
          .timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) {
        return jsonDecode(res.body) as Map<String, dynamic>;
      }
    } catch (_) {}
    return null;
  }
}
