import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists the user's theme preference. Defaults to [ThemeMode.light] for a
/// comfortable, bright daytime reading experience while letting the user switch
/// to [ThemeMode.dark] at any time.
class ThemeController extends ChangeNotifier {
  ThemeController({ThemeMode initialMode = ThemeMode.light})
      : _mode = initialMode;

  static const String _prefKey = 'miudo_theme_mode';

  ThemeMode _mode;

  ThemeMode get mode => _mode;
  bool get isDark => _mode == ThemeMode.dark;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey);
      if (saved == 'dark') {
        _mode = ThemeMode.dark;
        notifyListeners();
      } else if (saved == 'light') {
        _mode = ThemeMode.light;
        notifyListeners();
      }
    } catch (_) {
      // Fall back to default light mode if preferences are unavailable.
    }
  }

  Future<void> setMode(ThemeMode newMode) async {
    if (_mode == newMode) {
      return;
    }
    _mode = newMode;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefKey,
        newMode == ThemeMode.dark ? 'dark' : 'light',
      );
    } catch (_) {
      // Ignore storage failures in test or restricted environments.
    }
  }

  Future<void> toggle() =>
      setMode(isDark ? ThemeMode.light : ThemeMode.dark);
}
