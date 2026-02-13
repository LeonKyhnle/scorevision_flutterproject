import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

// Screens
import 'screens/start_screen.dart';
import 'screens/players_screen.dart';
import 'screens/stats_screen.dart';
import 'screens/game_screen.dart';
import 'screens/game_over_screen.dart';

// Models
import 'screens/models.dart';

// Comm-Clients
import 'services/pi_client_base.dart';
import 'services/fake_pi_client.dart';
import 'services/websocket_pi_client.dart';
import 'services/hybrid_pi_client.dart';  // NEU
import 'services/sync_navigator_observer.dart';

// Settings & Theme
import 'services/settings_service.dart';
import 'theme/app_themes.dart';

// Globaler WebSocket Client für Screen-Sync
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

  // ============ CLIENT-MODUS ============
  //
  // useFake = true:  Komplett lokal, kein WebSocket (FakePiClient)
  // useFake = false + useSimulation = true:  WebSocket + simulierte Würfe (HybridPiClient)
  // useFake = false + useSimulation = false: Echter Pi-Modus (WebSocketPiClient)
  //
  static const bool useFake = true;           // Lokal ohne WebSocket
  static const bool useSimulation = true;      // Simulierte Würfe (nur wenn useFake = false)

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
    // WebSocket nur initialisieren wenn nicht im Fake-Modus
    if (!MyApp.useFake) {
      globalWsClient = WebSocketPiClient();
      globalWsClient!.connect();

      // Screen-Sync: Wenn Server neue Route schickt -> navigieren
      globalWsClient!.onScreenSync = (route, args) {
        print('[Main] Screen sync empfangen: $route');

        // Bei /game: Args müssen in richtige Objekte konvertiert werden
        if (route == '/game' && args != null) {
          try {
            final settingsMap = args['settings'] as Map<String, dynamic>?;
            final playersJson = args['players'] as List<dynamic>?;

            if (settingsMap == null || playersJson == null) {
              print('[Main] /game sync: settings oder players fehlen');
              return;
            }

            // gameMode aus den Settings extrahieren
            final gameMode = settingsMap['gameMode'] as String? ?? 'x01';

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

            print('[Main] /game sync ($gameMode): ${players.length} Spieler, ${settings.points} Start');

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
  }

  PiClientBase _createClient() {
    // Modus 1: Komplett lokal (FakePiClient)
    if (MyApp.useFake) {
      return FakePiClient();
    }

    // Modus 2: WebSocket + Simulation (HybridPiClient)
    if (MyApp.useSimulation) {
      return HybridPiClient(globalWsClient!);
    }

    // Modus 3: Echter Pi (WebSocketPiClient)
    return globalWsClient!;
  }

  /// Prüft ob Debug-Controls (Taste M, etc.) angezeigt werden sollen
  bool get _showDebugControls => MyApp.useFake || MyApp.useSimulation;

  @override
  Widget build(BuildContext context) {
    final settings = Provider.of<SettingsService>(context);

    return MaterialApp(
      title: 'ScoreVision',
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigatorKey,

      // Navigator Observer für automatische Sync (nur bei WebSocket)
      navigatorObservers: [
        if (!MyApp.useFake && globalWsClient != null)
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
            print('[Main] /game Route: args fehlen, zurück zu /players');
            return MaterialPageRoute(builder: (_) => const PlayersScreen());
          }

          final gameSettings = args['settings'] as GameSettings;
          final players = args['players'] as List<PlayerModel>;
          final gameMode = args['gameMode'] as String? ?? 'x01';

          final client = _createClient();

          return MaterialPageRoute(
            settings: routeSettings,
            builder: (_) => GameScreen(
              settings: gameSettings,
              players: players,
              client: client,
              showDebugControls: _showDebugControls,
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