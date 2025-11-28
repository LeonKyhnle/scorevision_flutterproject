import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

// Screens
import 'screens/start_screen.dart';
import 'screens/players_screen.dart';
import 'screens/menu_screen.dart';
import 'screens/stats_screen.dart';
import 'screens/game_screen.dart';        // GameScreen, GameSettings, PlayerModel
import 'screens/game_over_screen.dart';   // << NEU: GameOver-Screen

// Comm-Clients (Base + Fake + WebSocket)
import 'services/pi_client_base.dart';
import 'services/fake_pi_client.dart';

// Wichtig: WebSocket-Client conditional importen (Web nutzt Stub ohne dart:io)
import 'services/websocket_pi_client.dart'
if (dart.library.html) 'services/websocket_pi_client_stub.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  /// Toggle: Fake (lokal testen) vs. echter Pi-WebSocket
  static const bool useFake = true;

  /// WebSocket-Host des Pi (IP:Port)
  static const String _piHost = '192.168.1.50:8080'; // <- anpassen

  /// WS/WSS-URL je nach Umgebung
  static String get _wsUrl {
    // Falls die App im Browser und über HTTPS läuft -> WSS verwenden
    final useWssOnWeb = kIsWeb && Uri.base.scheme == 'https';
    final scheme = useWssOnWeb ? 'wss' : 'ws';
    return '$scheme://$_piHost';
  }

  PiClientBase _createClient() {
    if (useFake) return FakePiClient();
    return WebSocketPiClient(Uri.parse(_wsUrl));
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Darts',
      debugShowCheckedModeBanner: false,
      initialRoute: '/start',

      // Statische Routen
      routes: {
        '/start': (ctx) => const StartScreen(),
        '/':      (ctx) => const PlayersScreen(),
        '/menu':  (ctx) => const MenuScreen(),
        '/stats': (ctx) => const StatsScreen(),
        '/gameover': (ctx) => const GameOverScreen(), // << NEU
      },

      // Dynamisch: /game bekommt settings + players + COMM-CLIENT
      onGenerateRoute: (RouteSettings settings) {
        if (settings.name == '/game') {
          final args = settings.arguments as Map<String, dynamic>?;

          if (args == null ||
              !args.containsKey('settings') ||
              !args.containsKey('players')) {
            return MaterialPageRoute(builder: (_) => const PlayersScreen());
          }

          final gameSettings = args['settings'] as GameSettings;
          final players      = args['players']  as List<PlayerModel>;

          final client = _createClient(); // Comm-Client erzeugen

          return MaterialPageRoute(
            builder: (_) => GameScreen(
              settings: gameSettings,
              players: players,
              logoAsset: 'assets/images/logo.png',
              client: client, // Client injizieren
            ),
          );
        }

        // Unbekannte Route -> Start
        return MaterialPageRoute(builder: (_) => const StartScreen());
      },
    );
  }
}
