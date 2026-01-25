import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsService extends ChangeNotifier {
  static const String _themeKey = 'theme_mode';
  static const String _languageKey = 'language';
  static const String _lightingKey = 'lighting_enabled';

  ThemeMode _themeMode = ThemeMode.light;
  String _language = 'de'; // 'de' oder 'en'
  bool _lightingEnabled = true;

  ThemeMode get themeMode => _themeMode;
  String get language => _language;
  bool get isDarkMode => _themeMode == ThemeMode.dark;
  bool get lightingEnabled => _lightingEnabled;

  SettingsService() {
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // Load Theme
      final themeString = prefs.getString(_themeKey) ?? 'light';
      _themeMode = themeString == 'dark' ? ThemeMode.dark : ThemeMode.light;

      // Load Language
      _language = prefs.getString(_languageKey) ?? 'de';

      // Load Lighting
      _lightingEnabled = prefs.getBool(_lightingKey) ?? true;

      notifyListeners();
    } catch (e) {
      print('[SettingsService] Fehler beim Laden: $e');
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_themeKey, mode == ThemeMode.dark ? 'dark' : 'light');
    } catch (e) {
      print('[SettingsService] Fehler beim Speichern Theme: $e');
    }
  }

  Future<void> setLanguage(String lang) async {
    _language = lang;
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_languageKey, lang);
    } catch (e) {
      print('[SettingsService] Fehler beim Speichern Sprache: $e');
    }
  }

  Future<void> setLightingEnabled(bool enabled) async {
    _lightingEnabled = enabled;
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_lightingKey, enabled);
    } catch (e) {
      print('[SettingsService] Fehler beim Speichern Beleuchtung: $e');
    }

    // TODO: Hier später WebSocket-Befehl für LED-Ring senden
    // globalWsClient?.sendLighting(enabled);
  }

  Future<void> toggleTheme() async {
    await setThemeMode(_themeMode == ThemeMode.light ? ThemeMode.dark : ThemeMode.light);
  }

  Future<void> toggleLanguage() async {
    await setLanguage(_language == 'de' ? 'en' : 'de');
  }

  Future<void> toggleLighting() async {
    await setLightingEnabled(!_lightingEnabled);
  }
}