import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/settings_service.dart';
import '../main.dart' show globalWsClient;

/// Zentrales App-Menü als BottomSheet
/// Verwendung: AppMenu.show(context, currentRoute: '/players');
class AppMenu {
  static void show(BuildContext context, {
    String? currentRoute,
    VoidCallback? onNavigateAway,  // Callback vor Navigation (z.B. für Spiel-Warnung im Game)
  }) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => _AppMenuSheet(
        currentRoute: currentRoute,
        onNavigateAway: onNavigateAway,
      ),
    );
  }
}

class _AppMenuSheet extends StatefulWidget {
  final String? currentRoute;
  final VoidCallback? onNavigateAway;

  const _AppMenuSheet({
    this.currentRoute,
    this.onNavigateAway,
  });

  @override
  State<_AppMenuSheet> createState() => _AppMenuSheetState();
}

class _AppMenuSheetState extends State<_AppMenuSheet> {
  bool _showSettings = false;

  @override
  Widget build(BuildContext context) {
    final settings = Provider.of<SettingsService>(context);
    final isGerman = settings.language == 'de';

    final cardBg = Theme.of(context).colorScheme.surface;
    final textColor = Theme.of(context).colorScheme.onSurface;
    final primary = Theme.of(context).colorScheme.primary;
    final secondary = Theme.of(context).colorScheme.secondary;

    // Farben fuer die Icons
    const homeColor = Color(0xFF6366F1);      // Primary/Indigo
    const gameColor = Color(0xFF10B981);      // Secondary/Green
    const newGameColor = Color(0xFFF59E0B);   // Accent/Orange
    const statsColor = Color(0xFFEC4899);     // Pink
    const settingsColor = Color(0xFF6B7280);  // Gray

    final isStartScreen = widget.currentRoute == '/start' || widget.currentRoute == '/';
    final isPlayersScreen = widget.currentRoute == '/players';
    final isGameScreen = widget.currentRoute == '/game'
        || widget.currentRoute == '/shanghai'
        || widget.currentRoute == '/bestof9';
    final isStatsScreen = widget.currentRoute == '/stats';

    return Container(
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.15),
            blurRadius: 20,
            offset: const Offset(0, -5),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ===== HANDLE =====
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: textColor.withOpacity(0.2),
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // ===== HEADER =====
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: primary.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.menu_rounded, color: primary, size: 24),
                ),
                const SizedBox(width: 14),
                Text(
                  isGerman ? 'Menü' : 'Menu',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: textColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.close, color: textColor.withOpacity(0.6), size: 20),
                  ),
                ),
              ],
            ),
          ),

          // ===== NAVIGATION ITEMS =====
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                // Start
                _MenuItem(
                  icon: Icons.home_rounded,
                  color: homeColor,
                  title: 'Start',
                  subtitle: isGerman ? 'Zur Startseite' : 'Go to home',
                  isActive: isStartScreen,
                  onTap: () => _navigate(context, '/start'),
                ),

                // Aktuelles Spiel (nur wenn im Spiel)
                if (isGameScreen)
                  _MenuItem(
                    icon: Icons.sports_esports_rounded,
                    color: gameColor,
                    title: isGerman ? 'Aktuelles Spiel' : 'Current Game',
                    subtitle: isGerman ? 'Aktueller Bildschirm' : 'Current screen',
                    isActive: true,
                    onTap: () => Navigator.pop(context),
                  ),

                // Neues Spiel
                _MenuItem(
                  icon: Icons.play_arrow_rounded,
                  color: newGameColor,
                  title: isGerman ? 'Neues Spiel' : 'New Game',
                  subtitle: isGameScreen
                      ? (isGerman ? 'Neues Spiel starten' : 'Start new game')
                      : (isGerman ? 'Spiel konfigurieren' : 'Configure game'),
                  isActive: isPlayersScreen,
                  onTap: () => _navigate(context, '/players'),
                ),

                // Statistiken
                _MenuItem(
                  icon: Icons.insights_rounded,
                  color: statsColor,
                  title: isGerman ? 'Statistiken' : 'Statistics',
                  subtitle: isGerman ? 'Spielverlauf ansehen' : 'View game history',
                  isActive: isStatsScreen,
                  onTap: () => _navigate(context, '/stats'),
                ),

                // Einstellungen (nur im Start Screen)
                if (isStartScreen)
                  _ExpandableMenuItem(
                    icon: Icons.settings_rounded,
                    color: settingsColor,
                    title: isGerman ? 'Einstellungen' : 'Settings',
                    subtitle: isGerman ? 'Design, Licht & Sprache' : 'Design, Light & Language',
                    isExpanded: _showSettings,
                    onTap: () => setState(() => _showSettings = !_showSettings),
                    child: _SettingsPanel(settings: settings),
                  ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // ===== FOOTER =====
          Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Text(
              '© ScoreVision – v1.0',
              style: TextStyle(
                color: textColor.withOpacity(0.4),
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _navigate(BuildContext context, String route) {
    Navigator.pop(context);

    // Wenn wir im Spiel sind und navigieren wollen, erst Warnung zeigen
    final isGameScreen = widget.currentRoute == '/game'
        || widget.currentRoute == '/shanghai'
        || widget.currentRoute == '/bestof9';
    if (isGameScreen && route != widget.currentRoute && widget.onNavigateAway != null) {
      widget.onNavigateAway!();
      return;
    }

    // Nicht zur gleichen Route navigieren
    if (widget.currentRoute == route) return;

    if (route == '/start') {
      Navigator.pushNamedAndRemoveUntil(context, '/start', (route) => false);
    } else {
      Navigator.pushNamed(context, route);
    }
  }
}

// ============ MENU ITEM ============
class _MenuItem extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final bool isActive;
  final VoidCallback onTap;

  const _MenuItem({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = Theme.of(context).colorScheme.onSurface;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: isActive ? color.withOpacity(0.1) : Colors.transparent,
              borderRadius: BorderRadius.circular(16),
              border: isActive
                  ? Border.all(color: color.withOpacity(0.3), width: 1.5)
                  : null,
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: color.withOpacity(isActive ? 0.2 : 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: color, size: 24),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
                          color: isActive ? color : textColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 13,
                          color: textColor.withOpacity(0.5),
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: isActive ? color : textColor.withOpacity(0.3),
                  size: 24,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============ EXPANDABLE MENU ITEM ============
class _ExpandableMenuItem extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final bool isExpanded;
  final VoidCallback onTap;
  final Widget child;

  const _ExpandableMenuItem({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.isExpanded,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = Theme.of(context).colorScheme.onSurface;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: isExpanded ? color.withOpacity(0.05) : Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: color.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(icon, color: color, size: 24),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: textColor,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            style: TextStyle(
                              fontSize: 13,
                              color: textColor.withOpacity(0.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                    AnimatedRotation(
                      turns: isExpanded ? 0.25 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: Icon(
                        Icons.chevron_right_rounded,
                        color: textColor.withOpacity(0.3),
                        size: 24,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedCrossFade(
            firstChild: const SizedBox.shrink(),
            secondChild: Padding(
              padding: const EdgeInsets.only(left: 16, right: 16, top: 8),
              child: child,
            ),
            crossFadeState: isExpanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 200),
          ),
        ],
      ),
    );
  }
}

// ============ SETTINGS PANEL ============
class _SettingsPanel extends StatefulWidget {
  final SettingsService settings;

  const _SettingsPanel({required this.settings});

  @override
  State<_SettingsPanel> createState() => _SettingsPanelState();
}

class _SettingsPanelState extends State<_SettingsPanel> {
  bool _isLightOn = false;

  @override
  void initState() {
    super.initState();
    // LED-Status Callback registrieren
    globalWsClient?.onLightingStatus = (enabled) {
      if (mounted) {
        setState(() => _isLightOn = enabled);
      }
    };
  }

  @override
  void dispose() {
    // Callback aufraeumen damit kein setState auf disposed Widget kommt
    globalWsClient?.onLightingStatus = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textColor = Theme.of(context).colorScheme.onSurface;
    final primary = Theme.of(context).colorScheme.primary;
    final secondary = Theme.of(context).colorScheme.secondary;
    final isGerman = widget.settings.language == 'de';
    const lightColor = Color(0xFFFBBF24);  // Yellow/Amber fuer Licht

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: textColor.withOpacity(0.03),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: textColor.withOpacity(0.08)),
      ),
      child: Column(
        children: [
          // Theme Toggle
          Row(
            children: [
              Icon(
                widget.settings.isDarkMode ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                color: primary,
                size: 22,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  isGerman ? 'Dunkelmodus' : 'Dark Mode',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: textColor,
                  ),
                ),
              ),
              Switch(
                value: widget.settings.isDarkMode,
                onChanged: (_) => widget.settings.toggleTheme(),
                activeColor: primary,
              ),
            ],
          ),

          Divider(color: textColor.withOpacity(0.08), height: 24),

          // Beleuchtung Toggle
          Row(
            children: [
              Icon(
                _isLightOn ? Icons.lightbulb_rounded : Icons.lightbulb_outline_rounded,
                color: lightColor,
                size: 22,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  isGerman ? 'Beleuchtung' : 'Lighting',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: textColor,
                  ),
                ),
              ),
              Switch(
                value: _isLightOn,
                onChanged: (value) {
                  setState(() => _isLightOn = value);
                  globalWsClient?.sendLighting(value);
                },
                activeColor: lightColor,
              ),
            ],
          ),

          Divider(color: textColor.withOpacity(0.08), height: 24),

          // Language Toggle
          Row(
            children: [
              Text(
                widget.settings.language == 'de' ? '🇩🇪' : '🇬🇧',
                style: const TextStyle(fontSize: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  isGerman ? 'Sprache' : 'Language',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: textColor,
                  ),
                ),
              ),
              _LanguageToggle(
                language: widget.settings.language,
                onToggle: () => widget.settings.toggleLanguage(),
                color: secondary,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ============ LANGUAGE TOGGLE ============
class _LanguageToggle extends StatelessWidget {
  final String language;
  final VoidCallback onToggle;
  final Color color;

  const _LanguageToggle({
    required this.language,
    required this.onToggle,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onToggle,
      child: Container(
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _LanguageOption(label: 'DE', isSelected: language == 'de', color: color),
            _LanguageOption(label: 'EN', isSelected: language == 'en', color: color),
          ],
        ),
      ),
    );
  }
}

class _LanguageOption extends StatelessWidget {
  final String label;
  final bool isSelected;
  final Color color;

  const _LanguageOption({
    required this.label,
    required this.isSelected,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: isSelected ? color : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: isSelected ? Colors.white : color,
          fontWeight: FontWeight.bold,
          fontSize: 14,
        ),
      ),
    );
  }
}