// Demo settings (sample donor behaviour and wait time), persisted in shared_preferences.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum SimMode { guided, instant, none, manual }

class DemoSettings {
  final SimMode mode;
  final int waitSeconds;
  const DemoSettings({this.mode = SimMode.guided, this.waitSeconds = 20});
}

class SettingsStore {
  static const String _key = 'bloodlink.settings';
  static DemoSettings _current = const DemoSettings();

  static DemoSettings get current => _current;

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      var mode = _current.mode;
      var wait = _current.waitSeconds;
      final m = decoded['mode'];
      if (m is String) {
        for (final v in SimMode.values) {
          if (v.name == m) mode = v;
        }
      }
      final w = decoded['waitSeconds'];
      if (w is num && w > 0) wait = w.round();
      _current = DemoSettings(mode: mode, waitSeconds: wait);
    } catch (e) {
      debugPrint('BloodLink settings load failed: $e');
    }
  }

  static Future<void> update({SimMode? mode, int? waitSeconds}) async {
    var wait = waitSeconds ?? _current.waitSeconds;
    if (wait <= 0) wait = _current.waitSeconds;
    _current = DemoSettings(mode: mode ?? _current.mode, waitSeconds: wait);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _key,
        jsonEncode({'mode': _current.mode.name, 'waitSeconds': _current.waitSeconds}),
      );
    } catch (e) {
      debugPrint('BloodLink settings save failed: $e');
    }
  }
}
