import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'screens/start_screen.dart';
import 'screens/players_screen.dart';
import 'screens/stats_screen.dart';
import 'screens/game_screen.dart';
import 'screens/game_over_screen.dart';
import 'screens/models.dart';

import 'services/pi_client_base.dart';
import 'services/websocket_pi_client.dart';
import 'services/sync_navigator_observer.dart';

import 'services/settings_service.dart';
import 'theme/app_themes.dart';

WebSocketPiClient? globalWsClient;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final settingsService = SettingsService();

  runApp(
    ChangeNotifierProvider.value(
      value: settingsService,
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    _initWebSocket();
  }

  void _initWebSocket() {
    globalWsClient = WebSocketPiClient();
    globalWsClient!.connect();

    globalWsClient!.onScreenSync = (route, args) {
      if (route == '/game' && args != null) {
        try {
          final settingsMap = args['settings'] as Map<String, dynamic>?;
          final playersJson = args['players'] as List<dynamic>?;

          if (settingsMap == null || playersJson == null) return;

          final gameMode = args['gameMode'] as String?
              ?? settingsMap['gameMode'] as String?
              ?? 'x01';

          final settings = GameSettings(
            points: settingsMap['startingScore'] ?? settingsMap['points'] ?? (gameMode == 'x01' ? 501 : 0),
            checkout: settingsMap['checkout'] ?? (gameMode == 'x01' ? 'Double Out' : gameMode == 'shanghai' ? 'Shanghai' : 'Best of 9'),
            bestOfSets: settingsMap['bestOfSets'] ?? 1,
            legsPerSet: settingsMap['legsPerSet'] ?? (gameMode == 'x01' ? 3 : 1),
          );

          final players = playersJson.map((p) {
            final playerMap = p as Map<String, dynamic>;
            return PlayerModel(
              id: playerMap['id']?.toString() ?? '',
              name: playerMap['name']?.toString() ?? '',
              avatarIndex: playerMap['avatar_index'] ?? playerMap['avatarIndex'],
            );
          }).toList();

          _navigatorKey.currentState?.pushReplacementNamed(
            route,
            arguments: {
              'settings': settings,
              'players': players,
              'gameMode': gameMode,
            },
          );
        } catch (e) {
          print('[Main] Fehler beim /game sync: $e');
        }
      } else {
        _navigatorKey.currentState?.pushReplacementNamed(route, arguments: args);
      }
    };
  }

  @override
  Widget build(BuildContext context) {
    final settings = Provider.of<SettingsService>(context);

    return MaterialApp(
      title: 'ScoreVision',
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigatorKey,

      navigatorObservers: [
        if (globalWsClient != null)
          SyncNavigatorObserver(globalWsClient!),
      ],

      theme: AppThemes.lightTheme,
      darkTheme: AppThemes.darkTheme,
      themeMode: settings.themeMode,

      initialRoute: '/start',

      routes: {
        '/start': (ctx) => const StartScreen(),
        '/players': (ctx) => const PlayersScreen(),
        '/stats': (ctx) => const StatsScreen(),
        '/gameover': (ctx) => const GameOverScreen(),
      },

      onGenerateRoute: (RouteSettings routeSettings) {
        if (routeSettings.name == '/game') {
          final args = routeSettings.arguments as Map<String, dynamic>?;

          if (args == null ||
              !args.containsKey('settings') ||
              !args.containsKey('players')) {
            return MaterialPageRoute(builder: (_) => const PlayersScreen());
          }

          final gameSettings = args['settings'] as GameSettings;
          final players = args['players'] as List<PlayerModel>;
          final gameMode = args['gameMode'] as String? ?? 'x01';

          return MaterialPageRoute(
            settings: routeSettings,
            builder: (_) => GameScreen(
              settings: gameSettings,
              players: players,
              client: globalWsClient!,
              showDebugControls: false,
              gameMode: gameMode,
            ),
          );
        }

        return MaterialPageRoute(
          settings: routeSettings,
          builder: (_) => const StartScreen(),
        );
      },
    );
  }
}