// lib/api/score_api.dart
import 'dart:convert';
import 'package:http/http.dart' as http;

const String baseUrl = 'http://127.0.0.1:5000'; // oder http://<PI-IP>:8080

class ScoreApi {
  final http.Client _client;
  ScoreApi({http.Client? client}) : _client = client ?? http.Client();

  Future<void> savePlayer({
    required String name,
    required double average,
    required String date, // "YYYY-MM-DD"
  }) async {
    final uri = Uri.parse('$baseUrl/api/player');
    final res = await _client.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'name': name, 'average': average, 'date': date}),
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
  PlayerEntry({required this.id, required this.name, required this.average, required this.date});
  factory PlayerEntry.fromJson(Map<String, dynamic> json) => PlayerEntry(
    id: json['id'] as int,
    name: json['name'] as String,
    average: (json['average'] as num).toDouble(),
    date: json['date'] as String,
  );
}

String todayISO() {
  final now = DateTime.now();
  return '${now.year.toString().padLeft(4,'0')}-${now.month.toString().padLeft(2,'0')}-${now.day.toString().padLeft(2,'0')}';
}
