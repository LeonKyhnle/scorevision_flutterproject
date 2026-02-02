import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/settings_service.dart';
import '../translations/app_translations.dart';
import '../main.dart';  // fuer globalWsClient
import '../widgets/app_menu.dart';  // NEU: Zentrales Menü

class StartScreen extends StatelessWidget {
  const StartScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = Provider.of<SettingsService>(context);
    final size = MediaQuery.of(context).size;
    final width = size.width;
    final height = size.height;
    final safePadding = MediaQuery.of(context).padding;

    final availableHeight = height - safePadding.top - safePadding.bottom;
    final availableWidth = width - safePadding.left - safePadding.right;

    // Theme-Farben
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).colorScheme.primary;
    final primaryLight = Theme.of(context).colorScheme.primaryContainer;
    final secondary = Theme.of(context).colorScheme.secondary;
    final accent = Theme.of(context).colorScheme.tertiary;
    final cardBg = Theme.of(context).colorScheme.surface;
    final textColor = Theme.of(context).colorScheme.onSurface;

    // ============ MINDESTHÖHE ============
    final minHeight = 350.0;
    final isTooSmall = availableHeight < minHeight;

    if (isTooSmall) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.screen_rotation_rounded, size: 40, color: primary),
                  const SizedBox(height: 12),
                  Text(
                    settings.language == 'de' ? 'Bildschirm zu klein' : 'Screen too small',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: textColor),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    settings.language == 'de'
                        ? 'Bitte vergrößere das Fenster.'
                        : 'Please resize the window.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: textColor.withOpacity(0.7)),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    // ============ RESPONSIVE WERTE ============

    // Höhen-Scale (Referenz: 700px)
    final heightScale = (availableHeight / 700).clamp(0.7, 1.3);

    // Breiten-Scale (Referenz: 400px)
    final widthScale = (availableWidth / 400).clamp(0.75, 1.4);

    // Button Scale - KLEINER (weniger aggressiv)
    final buttonScale = (heightScale * 0.6 + widthScale * 0.4).clamp(0.8, 1.15);

    // Edge Padding
    final edgePadding = (16.0 * widthScale).clamp(12.0, 24.0);

    // Settings Button
    final settingsButtonSize = (44.0 * heightScale).clamp(36.0, 50.0);

    // Buttons - KLEINERE Skalierung
    final buttonPadding = (14.0 * buttonScale).clamp(10.0, 16.0);
    final buttonFontSize = (16.0 * buttonScale).clamp(13.0, 18.0);
    final buttonIconSize = (20.0 * buttonScale).clamp(16.0, 22.0);
    final buttonSpacing = (10.0 * buttonScale).clamp(8.0, 12.0);
    final buttonRadius = (16.0 * buttonScale).clamp(12.0, 18.0);
    final buttonGap = (10.0 * heightScale).clamp(8.0, 14.0);

    // Credits
    final creditsFontSize = (10.0 * buttonScale).clamp(8.0, 12.0);
    final creditsHeight = (50.0 * heightScale).clamp(38.0, 60.0);

    // Top Section
    final topSectionHeight = settingsButtonSize + 12;

    // Berechne Button-Höhe
    final singleButtonHeight = buttonPadding * 2 + buttonFontSize;
    final buttonsHeight = singleButtonHeight * 2 + buttonGap;

    // Feste Höhen gesamt
    final fixedHeight = topSectionHeight + buttonsHeight + creditsHeight + 16;

    // Flexibler Bereich
    final flexibleSpace = availableHeight - fixedHeight;

    // Logo
    final logoScale = math.min(heightScale, widthScale);
    final logoSize = (flexibleSpace * 0.55).clamp(60.0, 280.0 * logoScale);

    // Titel & Untertitel
    final titleSize = (flexibleSpace * 0.10).clamp(22.0, 55.0);
    final subtitleSize = (flexibleSpace * 0.04).clamp(10.0, 18.0);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Stack(
          children: [
            // Hintergrund Blobs - nur im Light Mode
            if (!isDark)
              _buildBackgroundBlobs(width, height, primaryLight, secondary, accent),

            // Hauptinhalt
            Padding(
              padding: EdgeInsets.symmetric(horizontal: edgePadding),
              child: Column(
                children: [
                  // ===== MENÜ BUTTON =====
                  SizedBox(
                    height: topSectionHeight,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: _buildMenuButton(
                        context: context,
                        size: settingsButtonSize,
                        cardBg: cardBg,
                        textColor: textColor,
                        isDark: isDark,
                        onTap: () => AppMenu.show(context, currentRoute: '/start'),
                      ),
                    ),
                  ),

                  // ===== FLEXIBLER BEREICH =====
                  Expanded(
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Logo
                          SizedBox(
                            width: logoSize,
                            height: logoSize,
                            child: Image.asset(
                              'assets/images/logo.png',
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.high,
                            ),
                          ),

                          SizedBox(height: flexibleSpace * 0.025),

                          // Titel
                          ShaderMask(
                            shaderCallback: (bounds) => LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [primary, primaryLight],
                            ).createShader(bounds),
                            child: Text(
                              'app_title'.tr(settings.language),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: titleSize,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -1.0,
                                height: 1.1,
                              ),
                            ),
                          ),

                          SizedBox(height: flexibleSpace * 0.015),

                          // Untertitel
                          Text(
                            settings.language == 'de'
                                ? 'Dein professionelles Dart-Zählsystem'
                                : 'Your professional dart scoring system',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: textColor.withOpacity(0.7),
                              fontSize: subtitleSize,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // ===== BUTTONS =====
                  _buildPrimaryButton(
                    label: 'start_game'.tr(settings.language),
                    icon: Icons.play_arrow_rounded,
                    padding: buttonPadding,
                    fontSize: buttonFontSize,
                    iconSize: buttonIconSize,
                    spacing: buttonSpacing,
                    radius: buttonRadius,
                    primary: primary,
                    primaryLight: primaryLight,
                    isDark: isDark,
                    onTap: () {
                      globalWsClient?.sendNavigate('/players');
                      Navigator.pushNamed(context, '/players');
                    },
                  ),

                  SizedBox(height: buttonGap),

                  _buildSecondaryButton(
                    label: 'statistics'.tr(settings.language),
                    icon: Icons.insights_rounded,
                    padding: buttonPadding,
                    fontSize: buttonFontSize,
                    iconSize: buttonIconSize,
                    spacing: buttonSpacing,
                    radius: buttonRadius,
                    secondary: secondary,
                    cardBg: cardBg,
                    textColor: textColor,
                    isDark: isDark,
                    onTap: () {
                      globalWsClient?.sendNavigate('/stats');
                      Navigator.pushNamed(context, '/stats');
                    },
                  ),

                  SizedBox(height: buttonGap),

                  // ===== CREDITS =====
                  SizedBox(
                    height: creditsHeight,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            settings.language == 'de' ? 'Entwickelt von' : 'Developed by',
                            style: TextStyle(
                              color: textColor.withOpacity(0.5),
                              fontSize: creditsFontSize,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Jan-Philipp Niemann, Florian Settler & Leon Kühnle',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: textColor.withOpacity(0.6),
                              fontSize: creditsFontSize,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '© ScoreVision – v1.0',
                            style: TextStyle(
                              color: textColor.withOpacity(0.4),
                              fontSize: creditsFontSize - 1,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBackgroundBlobs(double width, double height, Color primaryLight, Color secondary, Color accent) {
    final blobSize1 = width * 0.7;
    final blobSize2 = width * 0.6;
    final blobSize3 = width * 0.8;

    return Stack(
      children: [
        Positioned(
          top: -blobSize1 * 0.3,
          right: -blobSize1 * 0.15,
          child: _Blob(size: blobSize1, color: primaryLight, opacity: 0.15),
        ),
        Positioned(
          top: height * 0.2,
          left: -blobSize2 * 0.3,
          child: _Blob(size: blobSize2, color: secondary, opacity: 0.12),
        ),
        Positioned(
          bottom: -blobSize3 * 0.3,
          right: width * 0.05,
          child: _Blob(size: blobSize3, color: accent, opacity: 0.1),
        ),
      ],
    );
  }

  Widget _buildMenuButton({
    required BuildContext context,
    required double size,
    required Color cardBg,
    required Color textColor,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.27),
        color: isDark ? const Color(0xFF2A2A2A) : cardBg,
        border: isDark ? Border.all(
          color: textColor.withOpacity(0.1),
          width: 1,
        ) : null,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(isDark ? 0.3 : 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(size * 0.27),
          child: Icon(
            Icons.menu_rounded,
            size: size * 0.5,
            color: textColor.withOpacity(0.7),
          ),
        ),
      ),
    );
  }

  Widget _buildPrimaryButton({
    required String label,
    required IconData icon,
    required double padding,
    required double fontSize,
    required double iconSize,
    required double spacing,
    required double radius,
    required Color primary,
    required Color primaryLight,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [primary, primaryLight],
        ),
        boxShadow: [
          BoxShadow(
            color: primary.withOpacity(isDark ? 0.3 : 0.4),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(radius),
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: padding),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: EdgeInsets.all(iconSize * 0.3),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.25),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: iconSize, color: Colors.white),
                ),
                SizedBox(width: spacing),
                Text(
                  label,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: fontSize,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSecondaryButton({
    required String label,
    required IconData icon,
    required double padding,
    required double fontSize,
    required double iconSize,
    required double spacing,
    required double radius,
    required Color secondary,
    required Color cardBg,
    required Color textColor,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        color: isDark ? const Color(0xFF2A2A2A) : cardBg,
        border: isDark ? Border.all(
          color: textColor.withOpacity(0.1),
          width: 1,
        ) : null,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(isDark ? 0.3 : 0.06),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(radius),
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: padding * 0.9),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: EdgeInsets.all(iconSize * 0.35),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [secondary, secondary.withOpacity(0.8)],
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: iconSize * 0.85, color: Colors.white),
                ),
                SizedBox(width: spacing),
                Text(
                  label,
                  style: TextStyle(
                    color: textColor,
                    fontSize: fontSize * 0.94,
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

class _Blob extends StatelessWidget {
  final double size;
  final Color color;
  final double opacity;

  const _Blob({required this.size, required this.color, required this.opacity});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [color.withOpacity(opacity), color.withOpacity(0.0)],
        ),
      ),
    );
  }
}