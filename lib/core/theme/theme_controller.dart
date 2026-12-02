import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/settings_store.dart';

/// Single source of truth for [MaterialApp.themeMode].
class ThemeController extends ChangeNotifier {
  ThemeController._();

  static final ThemeController instance = ThemeController._();

  static const String _themeKey = 'theme_mode';
  ThemeMode _themeMode = ThemeMode.dark;

  ThemeMode get mode => _themeMode;
  ThemeMode get themeMode => _themeMode;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw =
        prefs.getString(_themeKey) ?? prefs.getString('settings_theme_mode');
    _themeMode = themeModeFromString(raw);
    notifyListeners();
    // Keep SettingsStore label/persistence in sync with the same value.
    if (SettingsStore.instance.themeMode != _themeMode) {
      await SettingsStore.instance.setThemeMode(_themeMode);
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final resolved = mode == ThemeMode.system ? ThemeMode.dark : mode;
    _themeMode = resolved;
    notifyListeners();
    final settingsWrite = SettingsStore.instance.setThemeMode(resolved);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, themeModeToString(resolved));
    await settingsWrite;
  }

  /// Align with [SettingsStore] after cloud settings refresh.
  Future<void> syncFromSettings() async {
    final next = themeModeFromString(
      themeModeToString(SettingsStore.instance.themeMode),
    );
    if (next == _themeMode) return;
    _themeMode = next;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, themeModeToString(_themeMode));
  }

  static ThemeMode themeModeFromString(String? value) {
    switch (value?.toLowerCase()) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      case 'system':
        // Appearance offers Light/Dark only; treat legacy System as Dark.
        return ThemeMode.dark;
      default:
        return ThemeMode.dark;
    }
  }

  static String themeModeToString(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'light';
      case ThemeMode.dark:
        return 'dark';
      case ThemeMode.system:
        return 'dark';
    }
  }
}
