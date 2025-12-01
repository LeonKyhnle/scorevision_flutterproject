import 'package:flutter/material.dart';

// Screens
import 'screens/start_screen.dart';
import 'screens/players_screen.dart';
import 'screens/menu_screen.dart';
import 'screens/stats_screen.dart';
import 'screens/game_screen.dart';
import 'screens/game_over_screen.dart';

// Models
import 'screens/models.dart';

// Comm-Clients
import 'services/pi_client_base.dart';
import 'services/fake_pi_client.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  /// Toggle: Fake (lokal testen) vs. echter Pi-WebSocket
  /// Für Entwicklung: true (Fake-Client simuliert alles)
  /// Für Production: false (echter Pi mit WebSocket)
  static const bool useFake = true;  // ✅ Für Entwicklung

  PiClientBase _createClient() {
    if (useFake) {
      return FakePiClient();  // Simuliert automatisch Würfe
    }
    // Für später mit echtem Pi:
    // return WebSocketPiClient(Uri.parse('ws://192.168.1.XXX:8765'));
    throw UnimplementedError('WebSocket-Client für Production noch nicht konfiguriert');
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ScoreVision',
      debugShowCheckedModeBanner: false,
      initialRoute: '/start',

      // Statische Routen
      routes: {
        '/start': (ctx) => const StartScreen(),
        '/': (ctx) => const PlayersScreen(),
        '/menu': (ctx) => const MenuScreen(),
        '/stats': (ctx) => const StatsScreen(),
        '/gameover': (ctx) => const GameOverScreen(),
      },

      // Dynamisch: /game bekommt settings + players + client
      onGenerateRoute: (RouteSettings settings) {
        if (settings.name == '/game') {
          final args = settings.arguments as Map<String, dynamic>?;

          if (args == null ||
              !args.containsKey('settings') ||
              !args.containsKey('players')) {
            return MaterialPageRoute(builder: (_) => const PlayersScreen());
          }

          final gameSettings = args['settings'] as GameSettings;
          final players = args['players'] as List<PlayerModel>;

          final client = _createClient(); // Fake-Client für Entwicklung

          return MaterialPageRoute(
            builder: (_) => GameScreen(
              settings: gameSettings,
              players: players,
              client: client,
            ),
          );
        }

        // Unbekannte Route -> Start
        return MaterialPageRoute(builder: (_) => const StartScreen());
      },
    );
  }
}