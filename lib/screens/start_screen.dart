import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import '../services/settings_service.dart';
import '../translations/app_translations.dart';

class StartScreen extends StatefulWidget {
  const StartScreen({super.key});

  @override
  State<StartScreen> createState() => _StartScreenState();
}

class _StartScreenState extends State<StartScreen> {
  bool _isLightOn = false;
  bool _isLoading = false;

  // Helper Getter für Theme-Farben
  Color get _bg => Theme.of(context).scaffoldBackgroundColor;
  Color get _primary => Theme.of(context).colorScheme.primary;
  Color get _primaryLight => Theme.of(context).colorScheme.primaryContainer;
  Color get _secondary => Theme.of(context).colorScheme.secondary;
  Color get _accent => Theme.of(context).colorScheme.tertiary;
  Color get _cardBg => Theme.of(context).colorScheme.surface;
  Color get _textColor => Theme.of(context).colorScheme.onSurface;

  // Funktion zum Umschalten des Lichts
  Future<void> _toggleLight() async {
    setState(() {
      _isLoading = true;
    });

    try {
      // Hier musst du die IP-Adresse deiner Dartscheiben-Steuerung eintragen
      final url = _isLightOn
          ? 'http://DEINE_IP_ADRESSE/light/off'  // URL zum Ausschalten
          : 'http://DEINE_IP_ADRESSE/light/on';   // URL zum Einschalten

      final response = await http.get(
        Uri.parse(url),
      ).timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          throw Exception('Zeitüberschreitung');
        },
      );

      if (response.statusCode == 200) {
        setState(() {
          _isLightOn = !_isLightOn;
        });
      } else {
        throw Exception('Fehler beim Schalten');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Center(
              child: Text('Verbindungsfehler: ${e.toString()}'),
            ),
            duration: const Duration(seconds: 3),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Colors.red.shade600,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = Provider.of<SettingsService>(context);

    // Bildschirmgröße für responsive Design
    final screenHeight = MediaQuery.of(context).size.height;
    final screenWidth = MediaQuery.of(context).size.width;

    // Skalierungsfaktoren - nur für sehr sehr kleine Bildschirme (kleine Smartphones)
    final isSmallScreen = screenHeight < 550;
    final logoSize = isSmallScreen ? 140.0 : 230.0;
    final titleSize = isSmallScreen ? 34.0 : 46.0;
    final subtitleSize = isSmallScreen ? 12.0 : 15.0;
    final buttonPadding = isSmallScreen ? 12.0 : 16.0;
    final buttonFontSize = isSmallScreen ? 15.0 : 17.0;
    final spacing = isSmallScreen ? 12.0 : 24.0;
    final topSpacing = isSmallScreen ? 50.0 : 60.0; // Platz für Button

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(
          scrollbars: false,
        ),
        child: SafeArea(
          child: Stack(
            children: [
              // Moderne Gradient-Blobs im Hintergrund
              Positioned(
                top: -100,
                right: -50,
                child: Container(
                  width: 300,
                  height: 300,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        _primaryLight.withOpacity(0.15),
                        _primaryLight.withOpacity(0.0),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 150,
                left: -80,
                child: Container(
                  width: 250,
                  height: 250,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        _secondary.withOpacity(0.12),
                        _secondary.withOpacity(0.0),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: -120,
                right: 20,
                child: Container(
                  width: 350,
                  height: 350,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        _accent.withOpacity(0.1),
                        _accent.withOpacity(0.0),
                      ],
                    ),
                  ),
                ),
              ),

              // Hauptinhalt
              Stack(
                children: [
                  Align(
                    alignment: Alignment.topCenter,
                    child: SingleChildScrollView(
                      physics: isSmallScreen
                          ? const ClampingScrollPhysics()
                          : const NeverScrollableScrollPhysics(),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 10),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 500),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Platz für den Button - responsive
                              SizedBox(height: topSpacing),
                              // Logo über dem Titel - responsive
                              Center(
                                child: SizedBox(
                                  width: logoSize,
                                  height: logoSize,
                                  child: Image.asset(
                                    'assets/images/logo.png',
                                    fit: BoxFit.contain,
                                    filterQuality: FilterQuality.high,
                                  ),
                                ),
                              ),

                              SizedBox(height: isSmallScreen ? 8 : 16),

                              // Titel mit Gradient
                              ShaderMask(
                                shaderCallback: (bounds) => LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [_primary, _primaryLight],
                                ).createShader(bounds),
                                child: Text(
                                  'app_title'.tr(settings.language),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: titleSize,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -1.5,
                                    height: 1.1,
                                  ),
                                ),
                              ),

                              const SizedBox(height: 8),

                              // Untertitel
                              Text(
                                settings.language == 'de'
                                    ? 'Dein professionelles Dart-Zählsystem'
                                    : 'Your professional dart scoring system',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: _textColor.withOpacity(0.7),
                                  fontSize: subtitleSize,
                                  fontWeight: FontWeight.w500,
                                  letterSpacing: 0.2,
                                ),
                              ),

                              SizedBox(height: spacing),

                              // Spiel starten Button - schmaler
                              Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(18),
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [_primary, _primaryLight],
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: _primary.withOpacity(0.4),
                                      blurRadius: 24,
                                      offset: const Offset(0, 12),
                                    ),
                                  ],
                                ),
                                child: Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    onTap: () => Navigator.pushNamed(context, '/game'),
                                    borderRadius: BorderRadius.circular(18),
                                    child: Padding(
                                      padding: EdgeInsets.symmetric(vertical: buttonPadding),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(6),
                                            decoration: BoxDecoration(
                                              color: Colors.white.withOpacity(0.25),
                                              shape: BoxShape.circle,
                                            ),
                                            child: Icon(
                                              Icons.play_arrow_rounded,
                                              size: isSmallScreen ? 20 : 22,
                                              color: Colors.white,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Text(
                                            'start_game'.tr(settings.language),
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: buttonFontSize,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: 0.3,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),

                              const SizedBox(height: 14),

                              // Statistiken Button - schmaler
                              Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(18),
                                  color: _cardBg,
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withOpacity(0.06),
                                      blurRadius: 16,
                                      offset: const Offset(0, 6),
                                    ),
                                  ],
                                ),
                                child: Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    onTap: () => Navigator.pushNamed(context, '/stats'),
                                    borderRadius: BorderRadius.circular(18),
                                    child: Padding(
                                      padding: EdgeInsets.symmetric(vertical: isSmallScreen ? 12 : 14),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(7),
                                            decoration: BoxDecoration(
                                              gradient: LinearGradient(
                                                colors: [_secondary, _secondary.withOpacity(0.8)],
                                              ),
                                              shape: BoxShape.circle,
                                            ),
                                            child: Icon(
                                              Icons.insights_rounded,
                                              size: isSmallScreen ? 16 : 18,
                                              color: Colors.white,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Text(
                                            'statistics'.tr(settings.language),
                                            style: TextStyle(
                                              color: _textColor,
                                              fontSize: isSmallScreen ? 14 : 16,
                                              fontWeight: FontWeight.w600,
                                              letterSpacing: 0.2,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),

                              SizedBox(height: isSmallScreen ? 12 : 20),

                              // Credits
                              Column(
                                children: [
                                  Text(
                                    settings.language == 'de' ? 'Entwickelt von' : 'Developed by',
                                    style: TextStyle(
                                      color: _textColor.withOpacity(0.5),
                                      fontSize: isSmallScreen ? 10 : 11,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Jan-Philipp Niemann, Florian Settler & Leon Kühnle',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: _textColor.withOpacity(0.6),
                                      fontSize: isSmallScreen ? 11 : 12,
                                      fontWeight: FontWeight.w400,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    '© ScoreVision – v1.0',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: _textColor.withOpacity(0.4),
                                      fontSize: isSmallScreen ? 9 : 10,
                                    ),
                                  ),
                                ],
                              ),

                              SizedBox(height: isSmallScreen ? 10 : 20),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Licht-Button ganz oben links
                  Positioned(
                    top: 10,
                    left: 10,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(isSmallScreen ? 14 : 16),
                        color: _cardBg,
                        boxShadow: [
                          BoxShadow(
                            color: _isLightOn
                                ? _accent.withOpacity(0.3)
                                : Colors.black.withOpacity(0.06),
                            blurRadius: _isLightOn ? 20 : 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: _isLoading ? null : _toggleLight,
                          borderRadius: BorderRadius.circular(isSmallScreen ? 14 : 16),
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: isSmallScreen ? 12 : 16,
                              vertical: isSmallScreen ? 10 : 12,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_isLoading)
                                  SizedBox(
                                    width: isSmallScreen ? 18 : 20,
                                    height: isSmallScreen ? 18 : 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: _accent,
                                    ),
                                  )
                                else
                                  Container(
                                    padding: EdgeInsets.all(isSmallScreen ? 5 : 6),
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: _isLightOn
                                            ? [_accent, _accent.withOpacity(0.8)]
                                            : [
                                          _textColor.withOpacity(0.4),
                                          _textColor.withOpacity(0.5)
                                        ],
                                      ),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      _isLightOn
                                          ? Icons.lightbulb
                                          : Icons.lightbulb_outline,
                                      size: isSmallScreen ? 18 : 20,
                                      color: Colors.white,
                                    ),
                                  ),
                                SizedBox(width: isSmallScreen ? 6 : 8),
                                Text(
                                  _isLightOn
                                      ? (settings.language == 'de' ? 'Licht an' : 'Light on')
                                      : (settings.language == 'de' ? 'Licht aus' : 'Light off'),
                                  style: TextStyle(
                                    color: _isLightOn
                                        ? _accent
                                        : _textColor.withOpacity(0.7),
                                    fontSize: isSmallScreen ? 12 : 14,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Settings Buttons oben rechts
                  Positioned(
                    top: 10,
                    right: 10,
                    child: Row(
                      children: [
                        // Theme Toggle Button
                        _SettingsButton(
                          icon: settings.isDarkMode ? Icons.light_mode : Icons.dark_mode,
                          label: settings.isDarkMode
                              ? (settings.language == 'de' ? 'Hell' : 'Light')
                              : (settings.language == 'de' ? 'Dunkel' : 'Dark'),
                          color: _primary,
                          onTap: () => settings.toggleTheme(),
                          isSmallScreen: isSmallScreen,
                        ),

                        const SizedBox(width: 8),

                        // Language Toggle Button
                        _SettingsButton(
                          emoji: settings.language == 'de' ? '🇩🇪' : '🇬🇧',
                          label: settings.language == 'de' ? 'Deutsch' : 'English',
                          color: _secondary,
                          onTap: () => settings.toggleLanguage(),
                          isSmallScreen: isSmallScreen,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Settings Button Widget
class _SettingsButton extends StatelessWidget {
  final IconData? icon;
  final String? emoji;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final bool isSmallScreen;

  const _SettingsButton({
    this.icon,
    this.emoji,
    required this.label,
    required this.color,
    required this.onTap,
    required this.isSmallScreen,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(isSmallScreen ? 14 : 16),
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(isSmallScreen ? 14 : 16),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: isSmallScreen ? 12 : 16,
              vertical: isSmallScreen ? 10 : 12,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null)
                  Container(
                    padding: EdgeInsets.all(isSmallScreen ? 5 : 6),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [color, color.withOpacity(0.8)],
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      icon,
                      size: isSmallScreen ? 18 : 20,
                      color: Colors.white,
                    ),
                  )
                else if (emoji != null)
                  Text(
                    emoji!,
                    style: TextStyle(
                      fontSize: isSmallScreen ? 20 : 24,
                    ),
                  ),
                SizedBox(width: isSmallScreen ? 6 : 8),
                Text(
                  label,
                  style: TextStyle(
                    color: color,
                    fontSize: isSmallScreen ? 12 : 14,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}