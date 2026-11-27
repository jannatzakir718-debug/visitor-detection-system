import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Lets the user tag each visitor photo (Friend, Family, Delivery...).
/// Labels are stored on the device, keyed by the detection id.
class LabelService {
  static final LabelService _instance = LabelService._internal();
  factory LabelService() => _instance;
  LabelService._internal() {
    _load();
  }

  static const options = ['Friend', 'Family', 'Delivery', 'Maintenance', 'Stranger'];
  static const _key = 'visitor_labels';

  final ValueNotifier<Map<String, String>> labels = ValueNotifier({});

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw != null) {
        final decoded = jsonDecode(raw) as Map;
        labels.value =
            decoded.map((k, v) => MapEntry(k.toString(), v.toString()));
      }
    } catch (_) {}
  }

  Future<void> setLabel(String id, String? label) async {
    final updated = Map<String, String>.from(labels.value);
    if (label == null) {
      updated.remove(id);
    } else {
      updated[id] = label;
    }
    labels.value = updated;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(updated));
    } catch (_) {}
  }
}
