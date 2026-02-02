// lib/api/score_api.dart
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart' show kIsWeb;

// Dynamische Base-URL: Nimmt den Host von dem die Seite geladen wurde
String get baseUrl {
  if (kIsWeb) {
    final uri = Uri.base;
    return '${uri.scheme}://${uri.host}:${uri.port}';
  } else {
    return 'http://127.0.0.1:5000';
  }
}

class ScoreApi {
  final http.Client _client;
  ScoreApi({http.Client? client}) : _client = client ?? http.Client();

  /// Speichert ein Spiel für einen Spieler (erstellt Spieler automatisch falls nötig)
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

  /// Holt alle Spiele als PlayerEntry-Liste (für Statistik-Anzeige)
  /// Kompatibel mit altem Format
  Future<List<PlayerEntry>> fetchPlayers() async {
    final uri = Uri.parse('$baseUrl/api/players');
    final res = await _client.get(uri);
    if (res.statusCode != 200) {
      throw Exception('Abruf fehlgeschlagen: ${res.statusCode} ${res.body}');
    }
    final List data = jsonDecode(res.body) as List;
    return data.map((e) => PlayerEntry.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Holt alle eindeutigen Spieler mit aggregierten Stats (NEUER Endpoint)
  Future<List<UniquePlayer>> fetchUniquePlayers() async {
    final uri = Uri.parse('$baseUrl/api/players/unique');
    final res = await _client.get(uri);
    if (res.statusCode != 200) {
      throw Exception('Abruf fehlgeschlagen: ${res.statusCode} ${res.body}');
    }
    final List data = jsonDecode(res.body) as List;
    return data.map((e) => UniquePlayer.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Holt alle eindeutigen Spieler als Map-Liste (Kompatibilität)
  Future<List<Map<String, dynamic>>> getPlayers() async {
    final uri = Uri.parse('$baseUrl/api/players/unique');
    final res = await _client.get(uri);
    if (res.statusCode != 200) {
      throw Exception('Abruf fehlgeschlagen: ${res.statusCode} ${res.body}');
    }
    final List data = jsonDecode(res.body) as List;

    return data.map((e) => <String, dynamic>{
      'id': e['id'] as int,
      'name': e['name'] as String,
      'average': (e['average'] as num).toDouble(),
      'avatar_index': e['avatar_index'] as int,
      'games_played': e['games_played'] as int,
      'last_played': e['last_played'] as String?,
    }).toList();
  }

  /// Prüft ob ein Spieler mit Name und Avatar bereits existiert
  Future<Map<String, dynamic>?> getPlayerByNameAndAvatar(String name, int avatarIndex) async {
    try {
      final uri = Uri.parse('$baseUrl/api/player/lookup')
          .replace(queryParameters: {
        'name': name,
        'avatar_index': avatarIndex.toString(),
      });

      final res = await _client.get(uri);

      if (res.statusCode != 200) {
        return null;
      }

      final data = jsonDecode(res.body);
      if (data == null) {
        return null;
      }

      return {
        'id': data['id'],
        'name': data['name'],
        'average': (data['average'] as num).toDouble(),
        'avatar_index': data['avatar_index'],
        'games_played': data['games_played'],
      };
    } catch (e) {
      return null;
    }
  }

  /// Holt alle Spiele eines bestimmten Spielers
  Future<List<GameEntry>> fetchPlayerGames(int playerId) async {
    final uri = Uri.parse('$baseUrl/api/player/$playerId/games');
    final res = await _client.get(uri);
    if (res.statusCode != 200) {
      throw Exception('Abruf fehlgeschlagen: ${res.statusCode} ${res.body}');
    }
    final List data = jsonDecode(res.body) as List;
    return data.map((e) => GameEntry.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Löscht einen Spieler und alle seine Spiele
  Future<void> deletePlayer(int playerId) async {
    final uri = Uri.parse('$baseUrl/api/player/$playerId');
    final res = await _client.delete(uri);
    if (res.statusCode != 200) {
      throw Exception('Löschen fehlgeschlagen: ${res.statusCode} ${res.body}');
    }
  }

  /// Löscht ein einzelnes Spiel
  Future<void> deleteGame(int gameId) async {
    final uri = Uri.parse('$baseUrl/api/game/$gameId');
    final res = await _client.delete(uri);
    if (res.statusCode != 200) {
      throw Exception('Löschen fehlgeschlagen: ${res.statusCode} ${res.body}');
    }
  }
}

/// Eindeutiger Spieler mit aggregierten Stats
class UniquePlayer {
  final int id;
  final String name;
  final int avatarIndex;
  final int gamesPlayed;
  final double average;
  final String? lastPlayed;

  UniquePlayer({
    required this.id,
    required this.name,
    required this.avatarIndex,
    required this.gamesPlayed,
    required this.average,
    this.lastPlayed,
  });

  factory UniquePlayer.fromJson(Map<String, dynamic> json) => UniquePlayer(
    id: json['id'] as int,
    name: json['name'] as String,
    avatarIndex: json['avatar_index'] as int? ?? 0,
    gamesPlayed: json['games_played'] as int? ?? 0,
    average: (json['average'] as num?)?.toDouble() ?? 0.0,
    lastPlayed: json['last_played'] as String?,
  );
}

/// Einzelnes Spiel
class GameEntry {
  final int id;
  final double average;
  final String date;

  GameEntry({
    required this.id,
    required this.average,
    required this.date,
  });

  factory GameEntry.fromJson(Map<String, dynamic> json) => GameEntry(
    id: json['id'] as int,
    average: (json['average'] as num).toDouble(),
    date: _formatDate(json['date'] as String),
  );

  static String _formatDate(String date) {
    try {
      if (date.contains('.')) {
        return date.contains(':') ? date : '$date 00:00';
      }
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

/// Spieleintrag (Kompatibilität mit altem Format)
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

  static String _formatDate(String date) {
    try {
      if (date.contains('.')) {
        return date.contains(':') ? date : '$date 00:00';
      }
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