// lib/api/score_api.dart
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart' show kIsWeb;

// Dynamische Base-URL: Nimmt den Host von dem die Seite geladen wurde
String get baseUrl {
  if (kIsWeb) {
    // Im Web: Verwende den gleichen Host/Port wie die Seite
    final uri = Uri.base;
    return '${uri.scheme}://${uri.host}:${uri.port}';
  } else {
    // Für Mobile/Desktop Development
    return 'http://127.0.0.1:5000';
  }
}

class ScoreApi {
  final http.Client _client;
  ScoreApi({http.Client? client}) : _client = client ?? http.Client();

  Future<void> savePlayer({
    required String name,
    required double average,
    required String date,
    int avatarIndex = 0,
  }) async {
    final uri = Uri.parse('$baseUrl/api/player');
    final res = await _client.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'name': name,
        'average': average,
        'date': date,
        'avatar_index': avatarIndex,
      }),
    );
    if (res.statusCode != 200) {
      throw Exception('Speichern fehlgeschlagen: ${res.statusCode} ${res.body}');
    }
  }

  Future<List<PlayerEntry>> fetchPlayers() async {
    final uri = Uri.parse('$baseUrl/api/players');
    final res = await _client.get(uri);
    if (res.statusCode != 200) {
      throw Exception('Abruf fehlgeschlagen: ${res.statusCode} ${res.body}');
    }
    final List data = jsonDecode(res.body) as List;
    return data.map((e) => PlayerEntry.fromJson(e as Map<String, dynamic>)).toList();
  }
}

class PlayerEntry {
  final int id;
  final String name;
  final double average;
  final String date;
  final int avatarIndex;

  PlayerEntry({
    required this.id,
    required this.name,
    required this.average,
    required this.date,
    this.avatarIndex = 0,
  });

  factory PlayerEntry.fromJson(Map<String, dynamic> json) => PlayerEntry(
    id: json['id'] as int,
    name: json['name'] as String,
    average: (json['average'] as num).toDouble(),
    date: _formatDate(json['date'] as String),
    avatarIndex: json['avatar_index'] as int? ?? 0,
  );

  /// Konvertiert verschiedene Datumsformate zu "TT.MM.YYYY HH:MM"
  static String _formatDate(String date) {
    try {
      // Fall 1: Bereits im richtigen Format "DD.MM.YYYY HH:MM" oder "DD.MM.YYYY"
      if (date.contains('.')) {
        if (date.contains(':')) {
          return date;
        }
        return '$date 00:00';
      }

      // Fall 2: ISO-Format "YYYY-MM-DD HH:MM:SS" oder "YYYY-MM-DD"
      if (date.contains('-')) {
        final parts = date.split(' ');
        final datePart = parts[0];
        final timePart = parts.length > 1 ? parts[1] : '00:00:00';

        final dateComponents = datePart.split('-');
        if (dateComponents.length == 3) {
          final year = dateComponents[0];
          final month = dateComponents[1];
          final day = dateComponents[2];

          final timeComponents = timePart.split(':');
          final hour = timeComponents.isNotEmpty ? timeComponents[0] : '00';
          final minute = timeComponents.length > 1 ? timeComponents[1] : '00';

          return '$day.$month.$year $hour:$minute';
        }
      }

      return date;
    } catch (e) {
      return date;
    }
  }
}

String todayISO() {
  final now = DateTime.now();
  return '${now.day.toString().padLeft(2, '0')}.${now.month.toString().padLeft(2, '0')}.${now.year} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
}