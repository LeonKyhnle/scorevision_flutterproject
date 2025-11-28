import 'package:flutter/material.dart';
import '../models/game_args.dart';

class MenuScreen extends StatelessWidget {
  const MenuScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Modus wählen')),
      body: ListView(
        children: [
          ListTile(
            title: const Text('Spiel starten'),
            subtitle: const Text('301 / 501, Single/Double Out …'),
            onTap: () => Navigator.pushNamed(
              context,
              '/game',
              arguments: const GameArgs(mode: '301'),
            ),
          ),
          ListTile(
            title: const Text('Statistiken'),
            onTap: () => Navigator.pushNamed(context, '/stats'),
          ),
        ],
      ),
    );
  }
}
