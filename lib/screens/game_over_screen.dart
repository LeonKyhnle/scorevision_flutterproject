import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'players_screen.dart' show AvatarData;
import '../main.dart';  // fuer globalWsClient

class GameOverScreen extends StatefulWidget {
  const GameOverScreen({super.key});

  @override
  State<GameOverScreen> createState() => _GameOverScreenState();
}

class _GameOverScreenState extends State<GameOverScreen> with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _scaleAnim;
  late Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );
    _scaleAnim = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.elasticOut),
    );
    _fadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOut),
    );
    _animController.forward();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  // ============ MODE HELPERS ============
  static bool _isRoundMode(String mode) => mode == 'shanghai' || mode == 'bestof9';

  static String _modeLabel(String mode) {
    switch (mode) {
      case 'shanghai': return 'Shanghai';
      case 'bestof9': return 'Best of 9';
      default: return 'X01';
    }
  }

  static List<Color> _modeGradient(String mode) {
    switch (mode) {
      case 'shanghai': return [const Color(0xFF10B981), const Color(0xFF059669)];
      case 'bestof9': return [const Color(0xFF8B5CF6), const Color(0xFF7C3AED)];
      default: return [const Color(0xFFFFD700), const Color(0xFFFFA500)];
    }
  }

  static IconData _modeIcon(String mode) {
    switch (mode) {
      case 'shanghai': return Icons.auto_awesome_rounded;
      case 'bestof9': return Icons.filter_9_plus_rounded;
      default: return Icons.emoji_events_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    // ============ THEME FARBEN ============
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final bgColor = theme.scaffoldBackgroundColor;
    final cardBg = colorScheme.surface;
    final textDark = colorScheme.onSurface;
    final textMedium = colorScheme.onSurface.withOpacity(0.7);
    final textLight = colorScheme.onSurface.withOpacity(0.5);
    final primary = colorScheme.primary;
    final primaryLight = colorScheme.primaryContainer;
    final secondary = colorScheme.secondary;
    final accent = colorScheme.tertiary;

    final args = (ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?) ?? {};

    // Match-Stats extrahieren
    final List<dynamic> results = (args['results'] as List<dynamic>? ?? <dynamic>[]);
    final gameMode = (args['gameMode'] as String?) ?? 'x01';
    final isRound = _isRoundMode(gameMode);

    // Sortierung: X01 nach Average, Runden-Modi nach Gesamtpunkten
    final sorted = List<Map<String, dynamic>>.from(
      results.cast<Map<String, dynamic>>(),
    );
    if (isRound) {
      sorted.sort((a, b) => ((b['score'] ?? b['totalPoints'] ?? 0) as num)
          .compareTo((a['score'] ?? a['totalPoints'] ?? 0) as num));
    } else {
      sorted.sort((a, b) => ((b['avg'] ?? 0.0) as num)
          .compareTo((a['avg'] ?? 0.0) as num));
    }

    // Shanghai-Sofortsieg?
    final hasShanghaiWin = sorted.any((r) => r['shanghaiWin'] == true);

    // Beste Stats sammeln
    double bestAverage = 0.0;
    int highestScore = 0;
    int roundsPlayed = 0;
    List<int> allBestThrows = [];
    for (final player in sorted) {
      final avg = ((player['avg'] ?? 0.0) as num).toDouble();
      if (avg > bestAverage) bestAverage = avg;
      final score = ((player['score'] ?? player['totalPoints'] ?? 0) as num).toInt();
      if (score > highestScore) highestScore = score;
      final rp = ((player['roundsPlayed'] ?? 0) as num).toInt();
      if (rp > roundsPlayed) roundsPlayed = rp;
      final throws = player['bestThrows'] as List<dynamic>?;
      if (throws != null) allBestThrows.addAll(throws.cast<int>());
    }
    allBestThrows.sort((a, b) => b.compareTo(a));
    final top3Throws = allBestThrows.take(3).toList();

    // Mode colors
    final modeColors = _modeGradient(gameMode);
    final modeColor = modeColors[0];

    // ============ RESPONSIVE SETUP ============
    final mq = MediaQuery.of(context);
    final h = mq.size.height - mq.padding.top - mq.padding.bottom;
    final w = mq.size.width - mq.padding.left - mq.padding.right;

    final isLandscape = w > h;
    final isTouchDevice = kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.android);
    final isPhoneLandscape = isTouchDevice && isLandscape && h < 500;

    // Bitte drehen Screen
    if (h < 250 || isPhoneLandscape) {
      return Scaffold(
        backgroundColor: bgColor,
        body: SafeArea(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.screen_rotation_rounded, size: 48, color: primary),
                const SizedBox(height: 16),
                Text('Bitte drehen', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: textDark)),
                const SizedBox(height: 8),
                Text('Für eine bessere Ansicht', style: TextStyle(fontSize: 14, color: textMedium)),
              ],
            ),
          ),
        ),
      );
    }

    // ============ DEVICE CATEGORIES ============
    final isPhone = w < 600;
    final isTablet = w >= 600 && w < 1000;
    final isDesktop = w >= 1000;

    // ============ SCALES ============
    final hs = (h / 700).clamp(0.3, 2.0);
    final ws = (w / 450).clamp(0.3, 1.8);
    final s = (hs * 0.7 + ws * 0.3).clamp(0.3, 2.0);

    final phoneScale = isPhone ? 0.65 : 1.0;
    final desktopHeightScale = isDesktop ? (h / 900).clamp(0.7, 1.2) : 1.0;

    // ============ SIZES ============
    final pad = (18 * s * phoneScale).clamp(4.0, 42.0);
    final gap = (16 * s * phoneScale).clamp(3.0, 40.0);
    final iconSize = (24 * s * phoneScale).clamp(10.0, 50.0);
    final iconPad = (10 * s * phoneScale).clamp(3.0, 22.0);
    final titleSize = (22 * s * phoneScale).clamp(9.0, 46.0);
    final labelSize = (15 * s * phoneScale).clamp(7.0, 30.0);
    final radius = (18 * s * phoneScale).clamp(4.0, 38.0);

    // Winner card sizes
    final winnerAvatarSize = isPhone
        ? (70 * s).clamp(50.0, 90.0)
        : isTablet
        ? (90 * s).clamp(70.0, 120.0)
        : (80 * s * desktopHeightScale).clamp(60.0, 110.0);
    final winnerNameSize = isPhone
        ? (24 * s).clamp(18.0, 32.0)
        : isDesktop
        ? (28 * s * desktopHeightScale).clamp(20.0, 40.0)
        : (26 * s).clamp(20.0, 36.0);
    final winnerAvgSize = isPhone
        ? (40 * s).clamp(30.0, 52.0)
        : isDesktop
        ? (48 * s * desktopHeightScale).clamp(36.0, 64.0)
        : (44 * s).clamp(34.0, 58.0);

    // Other player sizes
    final playerAvatarSize = isPhone
        ? (36 * s).clamp(28.0, 46.0)
        : isDesktop
        ? (44 * s * desktopHeightScale).clamp(34.0, 58.0)
        : (40 * s).clamp(32.0, 52.0);
    final playerNameSize = isPhone
        ? (14 * s).clamp(11.0, 18.0)
        : isDesktop
        ? (16 * s * desktopHeightScale).clamp(12.0, 22.0)
        : (15 * s).clamp(12.0, 20.0);
    final playerAvgSize = isPhone
        ? (18 * s).clamp(14.0, 24.0)
        : isDesktop
        ? (22 * s * desktopHeightScale).clamp(16.0, 30.0)
        : (20 * s).clamp(16.0, 28.0);

    // Stat chip sizes
    final statIconSize = isPhone ? (12 * s).clamp(9.0, 16.0) : (16 * s).clamp(12.0, 22.0);
    final statLabelSize = isPhone ? (8 * s).clamp(6.0, 11.0) : (10 * s).clamp(8.0, 14.0);
    final statValueSize = isPhone ? (11 * s).clamp(9.0, 15.0) : (13 * s).clamp(10.0, 18.0);

    // Button sizes
    final buttonPad = (16 * s * phoneScale).clamp(8.0, 28.0);
    final buttonFontSize = (16 * s * phoneScale).clamp(10.0, 24.0);
    final buttonIconSize = (20 * s * phoneScale).clamp(14.0, 32.0);

    // Wide layout
    final isWide = (isDesktop || (isTablet && isLandscape)) && h >= 400;

    // ============ MODE-SPECIFIC HEADER ============
    final headerTitle = hasShanghaiWin ? 'Shanghai!' : 'Spiel beendet!';
    final headerSubtitle = hasShanghaiWin
        ? 'Sofortsieg durch Shanghai'
        : isRound
        ? '${_modeLabel(gameMode)} - $roundsPlayed Runden gespielt'
        : 'Herzlichen Glückwunsch';

    return Scaffold(
      backgroundColor: bgColor,
      body: SafeArea(
        child: AnimatedBuilder(
          animation: _animController,
          builder: (context, child) => FadeTransition(
            opacity: _fadeAnim,
            child: Padding(
              padding: EdgeInsets.fromLTRB(pad, pad * 0.5, pad, pad),
              child: Column(
                children: [
                  // ===== HEADER =====
                  Padding(
                    padding: EdgeInsets.only(bottom: pad * 0.5),
                    child: Row(
                      children: [
                        Container(
                          padding: EdgeInsets.all(iconPad),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(colors: modeColors),
                            borderRadius: BorderRadius.circular(iconPad + 4),
                            boxShadow: [
                              BoxShadow(
                                color: modeColor.withOpacity(0.4),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Icon(_modeIcon(gameMode), color: Colors.white, size: iconSize),
                        ),
                        SizedBox(width: gap * 0.8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                headerTitle,
                                style: TextStyle(
                                  fontSize: titleSize,
                                  fontWeight: FontWeight.w800,
                                  color: textDark,
                                ),
                              ),
                              Text(
                                headerSubtitle,
                                style: TextStyle(
                                  fontSize: labelSize * 0.85,
                                  color: textMedium,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  // ===== CONTENT =====
                  Expanded(
                    child: isWide
                        ? _buildWideLayout(
                      sorted: sorted, top3Throws: top3Throws, bestAverage: bestAverage,
                      highestScore: highestScore, roundsPlayed: roundsPlayed,
                      gameMode: gameMode, hasShanghaiWin: hasShanghaiWin,
                      pad: pad, gap: gap, radius: radius,
                      winnerAvatarSize: winnerAvatarSize, winnerNameSize: winnerNameSize, winnerAvgSize: winnerAvgSize,
                      playerAvatarSize: playerAvatarSize, playerNameSize: playerNameSize, playerAvgSize: playerAvgSize,
                      statIconSize: statIconSize, statLabelSize: statLabelSize, statValueSize: statValueSize, labelSize: labelSize,
                      textDark: textDark, textMedium: textMedium, textLight: textLight,
                      primary: primary, primaryLight: primaryLight, secondary: secondary, accent: accent,
                      cardBg: cardBg, bgColor: bgColor, modeColor: modeColor, modeColors: modeColors,
                    )
                        : _buildNarrowLayout(
                      sorted: sorted, top3Throws: top3Throws, bestAverage: bestAverage,
                      highestScore: highestScore, roundsPlayed: roundsPlayed,
                      gameMode: gameMode, hasShanghaiWin: hasShanghaiWin,
                      pad: pad, gap: gap, radius: radius,
                      winnerAvatarSize: winnerAvatarSize, winnerNameSize: winnerNameSize, winnerAvgSize: winnerAvgSize,
                      playerAvatarSize: playerAvatarSize, playerNameSize: playerNameSize, playerAvgSize: playerAvgSize,
                      statIconSize: statIconSize, statLabelSize: statLabelSize, statValueSize: statValueSize, labelSize: labelSize,
                      textDark: textDark, textMedium: textMedium, textLight: textLight,
                      primary: primary, primaryLight: primaryLight, secondary: secondary, accent: accent,
                      cardBg: cardBg, bgColor: bgColor, modeColor: modeColor, modeColors: modeColors,
                    ),
                  ),

                  SizedBox(height: gap),

                  // ===== BUTTONS =====
                  _buildButtons(buttonPad, buttonFontSize, buttonIconSize, radius, gap, textDark, primary, primaryLight, cardBg, modeColor, modeColors),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ============ WIDE LAYOUT (Desktop / Tablet Landscape) ============
  Widget _buildWideLayout({
    required List<Map<String, dynamic>> sorted,
    required List<int> top3Throws, required double bestAverage,
    required int highestScore, required int roundsPlayed,
    required String gameMode, required bool hasShanghaiWin,
    required double pad, required double gap, required double radius,
    required double winnerAvatarSize, required double winnerNameSize, required double winnerAvgSize,
    required double playerAvatarSize, required double playerNameSize, required double playerAvgSize,
    required double statIconSize, required double statLabelSize, required double statValueSize, required double labelSize,
    required Color textDark, required Color textMedium, required Color textLight,
    required Color primary, required Color primaryLight, required Color secondary, required Color accent,
    required Color cardBg, required Color bgColor, required Color modeColor, required List<Color> modeColors,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 3,
          child: sorted.isNotEmpty
              ? _WinnerCard(player: sorted[0], gameMode: gameMode, hasShanghaiWin: hasShanghaiWin, avatarSize: winnerAvatarSize, nameSize: winnerNameSize, avgSize: winnerAvgSize, pad: pad, radius: radius, scaleAnim: _scaleAnim, textDark: textDark, primary: primary, modeColor: modeColor, modeColors: modeColors)
              : _EmptyState(radius: radius, textLight: textLight, textMedium: textMedium),
        ),
        SizedBox(width: gap),
        Expanded(
          flex: 2,
          child: Column(
            children: [
              _StatsBar(top3Throws: top3Throws, bestAverage: bestAverage, highestScore: highestScore, roundsPlayed: roundsPlayed, gameMode: gameMode, hasShanghaiWin: hasShanghaiWin, iconSize: statIconSize, labelSize: statLabelSize, valueSize: statValueSize, pad: pad, gap: gap, radius: radius, isVertical: true, textDark: textDark, textMedium: textMedium, primary: primary, primaryLight: primaryLight, secondary: secondary, accent: accent, cardBg: cardBg, modeColor: modeColor),
              SizedBox(height: gap),
              Expanded(
                child: _OtherPlayersList(players: sorted.length > 1 ? sorted.sublist(1) : [], gameMode: gameMode, avatarSize: playerAvatarSize, nameSize: playerNameSize, avgSize: playerAvgSize, pad: pad, gap: gap, radius: radius, labelSize: labelSize, textDark: textDark, textMedium: textMedium, primary: primary, bgColor: bgColor, cardBg: cardBg, modeColor: modeColor),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ============ NARROW LAYOUT (Phone / Tablet Portrait) ============
  Widget _buildNarrowLayout({
    required List<Map<String, dynamic>> sorted,
    required List<int> top3Throws, required double bestAverage,
    required int highestScore, required int roundsPlayed,
    required String gameMode, required bool hasShanghaiWin,
    required double pad, required double gap, required double radius,
    required double winnerAvatarSize, required double winnerNameSize, required double winnerAvgSize,
    required double playerAvatarSize, required double playerNameSize, required double playerAvgSize,
    required double statIconSize, required double statLabelSize, required double statValueSize, required double labelSize,
    required Color textDark, required Color textMedium, required Color textLight,
    required Color primary, required Color primaryLight, required Color secondary, required Color accent,
    required Color cardBg, required Color bgColor, required Color modeColor, required List<Color> modeColors,
  }) {
    return Column(
      children: [
        _StatsBar(top3Throws: top3Throws, bestAverage: bestAverage, highestScore: highestScore, roundsPlayed: roundsPlayed, gameMode: gameMode, hasShanghaiWin: hasShanghaiWin, iconSize: statIconSize, labelSize: statLabelSize, valueSize: statValueSize, pad: pad, gap: gap, radius: radius, isVertical: false, textDark: textDark, textMedium: textMedium, primary: primary, primaryLight: primaryLight, secondary: secondary, accent: accent, cardBg: cardBg, modeColor: modeColor),
        SizedBox(height: gap),
        Expanded(
          flex: 3,
          child: sorted.isNotEmpty
              ? _WinnerCard(player: sorted[0], gameMode: gameMode, hasShanghaiWin: hasShanghaiWin, avatarSize: winnerAvatarSize, nameSize: winnerNameSize, avgSize: winnerAvgSize, pad: pad, radius: radius, scaleAnim: _scaleAnim, textDark: textDark, primary: primary, modeColor: modeColor, modeColors: modeColors)
              : _EmptyState(radius: radius, textLight: textLight, textMedium: textMedium),
        ),
        SizedBox(height: gap),
        if (sorted.length > 1)
          Expanded(
            flex: 2,
            child: _OtherPlayersList(players: sorted.sublist(1), gameMode: gameMode, avatarSize: playerAvatarSize, nameSize: playerNameSize, avgSize: playerAvgSize, pad: pad, gap: gap, radius: radius, labelSize: labelSize, textDark: textDark, textMedium: textMedium, primary: primary, bgColor: bgColor, cardBg: cardBg, modeColor: modeColor),
          ),
      ],
    );
  }

  // ============ BUTTONS ============
  Widget _buildButtons(double buttonPad, double buttonFontSize, double buttonIconSize, double radius, double gap, Color textDark, Color primary, Color primaryLight, Color cardBg, Color modeColor, List<Color> modeColors) {
    return Row(
      children: [
        // Home Button
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(radius),
              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 14, offset: const Offset(0, 5))],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () {
                  globalWsClient?.sendNavigate('/start');
                  Navigator.of(context).pushNamedAndRemoveUntil('/start', (route) => false);
                },
                borderRadius: BorderRadius.circular(radius),
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: buttonPad),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.home_rounded, size: buttonIconSize, color: textDark),
                      SizedBox(width: gap * 0.4),
                      Text('Start', style: TextStyle(color: textDark, fontSize: buttonFontSize, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        SizedBox(width: gap),
        // Neues Spiel Button
        Expanded(
          flex: 2,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: modeColors),
              boxShadow: [BoxShadow(color: modeColor.withOpacity(0.4), blurRadius: 20, offset: const Offset(0, 10))],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () {
                  globalWsClient?.sendNavigate('/players');
                  Navigator.of(context).pushNamedAndRemoveUntil('/players', (route) => false);
                },
                borderRadius: BorderRadius.circular(radius),
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: buttonPad),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: EdgeInsets.all(buttonIconSize * 0.3),
                        decoration: BoxDecoration(color: Colors.white.withOpacity(0.25), shape: BoxShape.circle),
                        child: Icon(Icons.play_arrow_rounded, size: buttonIconSize, color: Colors.white),
                      ),
                      SizedBox(width: gap * 0.5),
                      Text('Neues Spiel', style: TextStyle(color: Colors.white, fontSize: buttonFontSize, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ============ WINNER CARD ============
class _WinnerCard extends StatelessWidget {
  final Map<String, dynamic> player;
  final String gameMode;
  final bool hasShanghaiWin;
  final double avatarSize;
  final double nameSize;
  final double avgSize;
  final double pad;
  final double radius;
  final Animation<double> scaleAnim;
  final Color textDark;
  final Color primary;
  final Color modeColor;
  final List<Color> modeColors;

  const _WinnerCard({
    required this.player, required this.gameMode, required this.hasShanghaiWin,
    required this.avatarSize, required this.nameSize, required this.avgSize,
    required this.pad, required this.radius, required this.scaleAnim,
    required this.textDark, required this.primary, required this.modeColor, required this.modeColors,
  });

  bool get _isRound => gameMode == 'shanghai' || gameMode == 'bestof9';

  @override
  Widget build(BuildContext context) {
    final name = (player['name'] as String?) ?? 'Gewinner';
    final avg = ((player['avg'] ?? 0.0) as num).toDouble();
    final totalPoints = ((player['score'] ?? player['totalPoints'] ?? 0) as num).toInt();
    final avatarIndex = (player['avatarIndex'] as int?) ?? 0;
    final avatar = AvatarData.avatars[avatarIndex.clamp(0, AvatarData.avatars.length - 1)];
    final isShanghaiWinner = player['shanghaiWin'] == true;

    // Card color: mode-specific
    final accentColor = _isRound ? modeColor : const Color(0xFFFFD700);
    final accentColor2 = _isRound ? modeColors.last : const Color(0xFFFFA500);

    return ScaleTransition(
      scale: scaleAnim,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [accentColor.withOpacity(0.15), accentColor2.withOpacity(0.08)],
          ),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: accentColor.withOpacity(0.4), width: 2),
          boxShadow: [BoxShadow(color: accentColor.withOpacity(0.2), blurRadius: 30, offset: const Offset(0, 10))],
        ),
        child: Stack(
          children: [
            // Background decorations
            Positioned(
              top: -20, right: -20,
              child: Container(
                width: 100, height: 100,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [accentColor.withOpacity(0.3), accentColor.withOpacity(0.0)]),
                ),
              ),
            ),
            Positioned(
              bottom: -30, left: -30,
              child: Container(
                width: 120, height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [accentColor2.withOpacity(0.2), accentColor2.withOpacity(0.0)]),
                ),
              ),
            ),
            // Content
            Center(
              child: Padding(
                padding: EdgeInsets.all(pad),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Crown / Mode icon
                    Icon(
                      isShanghaiWinner ? Icons.auto_awesome : Icons.workspace_premium_rounded,
                      color: accentColor,
                      size: avatarSize * 0.5,
                    ),
                    SizedBox(height: pad * 0.3),
                    // Avatar
                    Container(
                      width: avatarSize, height: avatarSize,
                      decoration: BoxDecoration(
                        color: avatar.color.withOpacity(0.15),
                        shape: BoxShape.circle,
                        border: Border.all(color: avatar.color, width: 4),
                        boxShadow: [BoxShadow(color: avatar.color.withOpacity(0.4), blurRadius: 20, offset: const Offset(0, 8))],
                      ),
                      child: Center(child: Icon(avatar.icon, color: avatar.color, size: avatarSize * 0.55)),
                    ),
                    SizedBox(height: pad * 0.5),
                    // Badge
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: pad * 0.7, vertical: pad * 0.25),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [accentColor, accentColor2]),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [BoxShadow(color: accentColor.withOpacity(0.4), blurRadius: 8, offset: const Offset(0, 2))],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isShanghaiWinner ? Icons.temple_hindu_rounded : Icons.emoji_events_rounded,
                            color: Colors.white,
                            size: nameSize * 0.5,
                          ),
                          SizedBox(width: nameSize * 0.15),
                          Text(
                            isShanghaiWinner ? 'Shanghai!' : '1. Platz',
                            style: TextStyle(color: Colors.white, fontSize: nameSize * 0.45, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: pad * 0.3),
                    // Name
                    Text(
                      name,
                      style: TextStyle(color: textDark, fontSize: nameSize, fontWeight: FontWeight.w900, letterSpacing: -0.5),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    SizedBox(height: pad * 0.4),
                    // Score display - MODE-SPECIFIC
                    if (_isRound) ...[
                      // Round modes: Total points prominently
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: pad * 0.8, vertical: pad * 0.4),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.7),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: modeColor.withOpacity(0.3), width: 2),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.star_rounded, color: modeColor, size: avgSize * 0.4),
                            SizedBox(width: pad * 0.25),
                            Text(
                              '$totalPoints',
                              style: TextStyle(color: modeColor, fontSize: avgSize, fontWeight: FontWeight.w900),
                            ),
                            SizedBox(width: pad * 0.2),
                            Text(
                              'Punkte',
                              style: TextStyle(color: modeColor.withOpacity(0.7), fontSize: avgSize * 0.35, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: pad * 0.25),
                      // Average smaller underneath
                      Text(
                        'Ø ${avg.toStringAsFixed(1)} pro Runde',
                        style: TextStyle(color: textDark.withOpacity(0.5), fontSize: nameSize * 0.45, fontWeight: FontWeight.w600),
                      ),
                    ] else ...[
                      // X01: Average prominently
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: pad * 0.8, vertical: pad * 0.4),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.7),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: primary.withOpacity(0.3), width: 2),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('Ø', style: TextStyle(color: primary, fontSize: avgSize * 0.45, fontWeight: FontWeight.w700)),
                            SizedBox(width: pad * 0.25),
                            Text(avg.toStringAsFixed(1), style: TextStyle(color: primary, fontSize: avgSize, fontWeight: FontWeight.w900)),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============ STATS BAR ============
class _StatsBar extends StatelessWidget {
  final List<int> top3Throws;
  final double bestAverage;
  final int highestScore;
  final int roundsPlayed;
  final String gameMode;
  final bool hasShanghaiWin;
  final double iconSize;
  final double labelSize;
  final double valueSize;
  final double pad;
  final double gap;
  final double radius;
  final bool isVertical;
  final Color textDark;
  final Color textMedium;
  final Color primary;
  final Color primaryLight;
  final Color secondary;
  final Color accent;
  final Color cardBg;
  final Color modeColor;

  const _StatsBar({
    required this.top3Throws, required this.bestAverage,
    required this.highestScore, required this.roundsPlayed,
    required this.gameMode, required this.hasShanghaiWin,
    required this.iconSize, required this.labelSize, required this.valueSize,
    required this.pad, required this.gap, required this.radius, required this.isVertical,
    required this.textDark, required this.textMedium,
    required this.primary, required this.primaryLight, required this.secondary, required this.accent,
    required this.cardBg, required this.modeColor,
  });

  bool get _isRound => gameMode == 'shanghai' || gameMode == 'bestof9';

  @override
  Widget build(BuildContext context) {
    // Mode-specific stats chips
    final List<_StatChipData> chips;

    if (_isRound) {
      chips = [
        _StatChipData(Icons.emoji_events_rounded, 'Höchste Punkte', '$highestScore', modeColor),
        _StatChipData(Icons.repeat_rounded, 'Runden', '$roundsPlayed', const Color(0xFF3B82F6)),
        if (hasShanghaiWin) _StatChipData(Icons.auto_awesome, 'Shanghai!', 'S + D + T', const Color(0xFFEF4444)),
      ];
    } else {
      chips = [
        _StatChipData(Icons.stars_rounded, 'Top Würfe', _formatTop3(), accent),
        _StatChipData(Icons.trending_up_rounded, 'Bester Ø', bestAverage.toStringAsFixed(1), secondary),
      ];
    }

    final borderColor = _isRound ? modeColor : primary;

    if (isVertical) {
      return Container(
        padding: EdgeInsets.all(pad * 0.6),
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [borderColor.withOpacity(0.08), borderColor.withOpacity(0.04)]),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: borderColor.withOpacity(0.15), width: 1.5),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: chips.map((chip) => Padding(
            padding: EdgeInsets.symmetric(vertical: gap * 0.2),
            child: _StatChip(icon: chip.icon, label: chip.label, value: chip.value, color: chip.color, iconSize: iconSize, labelSize: labelSize, valueSize: valueSize, pad: pad, textDark: textDark, textMedium: textMedium, cardBg: cardBg),
          )).toList(),
        ),
      );
    }

    return Container(
      padding: EdgeInsets.all(pad * 0.5),
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [borderColor.withOpacity(0.08), borderColor.withOpacity(0.04)]),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor.withOpacity(0.15), width: 1.5),
      ),
      child: Row(
        children: chips.map((chip) => Expanded(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: gap * 0.2),
            child: _StatChip(icon: chip.icon, label: chip.label, value: chip.value, color: chip.color, iconSize: iconSize, labelSize: labelSize, valueSize: valueSize, pad: pad, textDark: textDark, textMedium: textMedium, cardBg: cardBg),
          ),
        )).toList(),
      ),
    );
  }

  String _formatTop3() {
    if (top3Throws.isEmpty) return '--';
    return top3Throws.take(3).map((v) => _formatDart(v)).join(', ');
  }

  static String _formatDart(int value) {
    if (value == 0) return '0';
    if (value == 50) return '50';
    if (value == 25) return '25';
    if (value % 3 == 0 && value <= 60) return 'T${value ~/ 3}';
    if (value % 2 == 0 && value <= 40) return 'D${value ~/ 2}';
    return 'S$value';
  }
}

class _StatChipData {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  const _StatChipData(this.icon, this.label, this.value, this.color);
}

class _StatChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final double iconSize;
  final double labelSize;
  final double valueSize;
  final double pad;
  final Color textDark;
  final Color textMedium;
  final Color cardBg;

  const _StatChip({
    required this.icon, required this.label, required this.value, required this.color,
    required this.iconSize, required this.labelSize, required this.valueSize,
    required this.pad, required this.textDark, required this.textMedium, required this.cardBg,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: pad * 0.5, vertical: pad * 0.4),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.2), width: 1.5),
      ),
      child: Row(
        children: [
          Container(
            padding: EdgeInsets.all(pad * 0.25),
            decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(8)),
            child: Icon(icon, color: color, size: iconSize),
          ),
          SizedBox(width: pad * 0.4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: TextStyle(color: textMedium, fontSize: labelSize, fontWeight: FontWeight.w600)),
                Text(value, style: TextStyle(color: textDark, fontSize: valueSize, fontWeight: FontWeight.w800), maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============ OTHER PLAYERS LIST ============
class _OtherPlayersList extends StatelessWidget {
  final List<Map<String, dynamic>> players;
  final String gameMode;
  final double avatarSize;
  final double nameSize;
  final double avgSize;
  final double pad;
  final double gap;
  final double radius;
  final double labelSize;
  final Color textDark;
  final Color textMedium;
  final Color primary;
  final Color bgColor;
  final Color cardBg;
  final Color modeColor;

  const _OtherPlayersList({
    required this.players, required this.gameMode,
    required this.avatarSize, required this.nameSize, required this.avgSize,
    required this.pad, required this.gap, required this.radius, required this.labelSize,
    required this.textDark, required this.textMedium, required this.primary,
    required this.bgColor, required this.cardBg, required this.modeColor,
  });

  @override
  Widget build(BuildContext context) {
    if (players.isEmpty) return const SizedBox.shrink();

    return Container(
      decoration: BoxDecoration(
        color: cardBg.withOpacity(0.7),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: cardBg, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(pad, pad * 0.6, pad, pad * 0.3),
            child: Text('Weitere Spieler', style: TextStyle(color: textMedium, fontSize: labelSize * 0.9, fontWeight: FontWeight.w700)),
          ),
          Expanded(
            child: ListView.separated(
              padding: EdgeInsets.fromLTRB(pad * 0.5, 0, pad * 0.5, pad * 0.5),
              itemCount: players.length,
              separatorBuilder: (_, __) => SizedBox(height: gap * 0.3),
              itemBuilder: (context, index) {
                final player = players[index];
                final rank = index + 2;
                return _PlayerRow(player: player, rank: rank, gameMode: gameMode, avatarSize: avatarSize, nameSize: nameSize, avgSize: avgSize, pad: pad, radius: radius, textDark: textDark, primary: primary, bgColor: bgColor, modeColor: modeColor);
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _PlayerRow extends StatelessWidget {
  final Map<String, dynamic> player;
  final int rank;
  final String gameMode;
  final double avatarSize;
  final double nameSize;
  final double avgSize;
  final double pad;
  final double radius;
  final Color textDark;
  final Color primary;
  final Color bgColor;
  final Color modeColor;

  const _PlayerRow({
    required this.player, required this.rank, required this.gameMode,
    required this.avatarSize, required this.nameSize, required this.avgSize,
    required this.pad, required this.radius, required this.textDark,
    required this.primary, required this.bgColor, required this.modeColor,
  });

  bool get _isRound => gameMode == 'shanghai' || gameMode == 'bestof9';

  Color _getMedalColor() {
    switch (rank) {
      case 2: return const Color(0xFFC0C0C0);
      case 3: return const Color(0xFFCD7F32);
      default: return _isRound ? modeColor : primary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = (player['name'] as String?) ?? 'Spieler';
    final avg = ((player['avg'] ?? 0.0) as num).toDouble();
    final totalPoints = ((player['score'] ?? player['totalPoints'] ?? 0) as num).toInt();
    final avatarIndex = (player['avatarIndex'] as int?) ?? 0;
    final avatar = AvatarData.avatars[avatarIndex.clamp(0, AvatarData.avatars.length - 1)];
    final medalColor = _getMedalColor();
    final scoreColor = _isRound ? modeColor : primary;

    return Container(
      padding: EdgeInsets.all(pad * 0.4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(radius * 0.6),
        border: Border.all(color: medalColor.withOpacity(0.3), width: 1.5),
      ),
      child: Row(
        children: [
          // Rank Badge
          Container(
            width: avatarSize * 0.65, height: avatarSize * 0.65,
            decoration: BoxDecoration(
              color: medalColor, shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: medalColor.withOpacity(0.4), blurRadius: 6, offset: const Offset(0, 2))],
            ),
            child: Center(child: Text('$rank', style: TextStyle(color: Colors.white, fontSize: nameSize * 0.85, fontWeight: FontWeight.w900))),
          ),
          SizedBox(width: pad * 0.4),
          // Avatar
          Container(
            width: avatarSize, height: avatarSize,
            decoration: BoxDecoration(
              color: avatar.color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(avatarSize * 0.3),
              border: Border.all(color: avatar.color.withOpacity(0.5), width: 2),
            ),
            child: Center(child: Icon(avatar.icon, color: avatar.color, size: avatarSize * 0.55)),
          ),
          SizedBox(width: pad * 0.4),
          // Name
          Expanded(
            child: Text(name, style: TextStyle(color: textDark, fontSize: nameSize, fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          // Score: Points for round modes, Average for X01
          Container(
            padding: EdgeInsets.symmetric(horizontal: pad * 0.4, vertical: pad * 0.25),
            decoration: BoxDecoration(
              color: scoreColor.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: scoreColor.withOpacity(0.3), width: 1.5),
            ),
            child: _isRound
                ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.star_rounded, color: scoreColor, size: avgSize * 0.55),
                SizedBox(width: pad * 0.15),
                Text('$totalPoints', style: TextStyle(color: scoreColor, fontSize: avgSize, fontWeight: FontWeight.w800)),
              ],
            )
                : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Ø ', style: TextStyle(color: scoreColor, fontSize: avgSize * 0.55, fontWeight: FontWeight.w600)),
                Text(avg.toStringAsFixed(1), style: TextStyle(color: scoreColor, fontSize: avgSize, fontWeight: FontWeight.w800)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============ EMPTY STATE ============
class _EmptyState extends StatelessWidget {
  final double radius;
  final Color textLight;
  final Color textMedium;

  const _EmptyState({required this.radius, required this.textLight, required this.textMedium});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(color: Colors.white.withOpacity(0.5), borderRadius: BorderRadius.circular(radius)),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.search_off_rounded, size: 48, color: textLight),
            const SizedBox(height: 16),
            Text('Keine Ergebnisse', style: TextStyle(color: textMedium, fontSize: 16, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}