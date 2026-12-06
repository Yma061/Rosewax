import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Thème choisi (sombre par défaut), gardé entre deux lancements.
class ThemeProvider extends ChangeNotifier {
  bool _isDark = true;

  ThemeProvider() {
    SharedPreferences.getInstance().then((p) {
      final saved = p.getBool('dark_theme');
      if (saved != null && saved != _isDark) {
        _isDark = saved;
        notifyListeners();
      }
    });
  }

  bool get isDark => _isDark;
  ThemeMode get themeMode => _isDark ? ThemeMode.dark : ThemeMode.light;

  void setDark(bool value) {
    if (value == _isDark) return;
    _isDark = value;
    notifyListeners();
    SharedPreferences.getInstance().then((p) => p.setBool('dark_theme', value));
  }

  void toggle() => setDark(!_isDark);
}
