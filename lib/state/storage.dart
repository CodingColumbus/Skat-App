import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../logic/game.dart';
import '../logic/stats.dart';

/// Gespeichertes lokales Spiel („Spiel fortsetzen“).
class SavedGame {
  SavedGame(this.json, this.time);
  final Map<String, dynamic> json;
  final DateTime time;

  static const _key = 'saved_game';

  static Future<void> save(SkatGame g) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key, jsonEncode({'t': DateTime.now().toIso8601String(), 'g': g.toJson()}));
    } catch (_) {}
  }

  static Future<SavedGame?> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final s = p.getString(_key);
      if (s == null) return null;
      final j = jsonDecode(s) as Map<String, dynamic>;
      final g = (j['g'] as Map).cast<String, dynamic>();
      SkatGame.restore(g).dispose(); // prüft, dass der Stand lesbar ist
      return SavedGame(g, DateTime.tryParse(j['t'] as String? ?? '') ?? DateTime.now());
    } catch (_) {
      return null;
    }
  }

  static Future<void> clear() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove(_key);
    } catch (_) {}
  }

  String get description {
    final names = [for (final s in (json['seats'] as List)) (s as Map)['n'] as String];
    return 'Runde ${json['round']} · ${names.join(', ')}';
  }

  SkatGame restore({required Duration botDelay, required Duration trickDelay}) =>
      SkatGame.restore(json, botDelay: botDelay, trickDelay: trickDelay);
}

/// Statistik aller Spieler auf diesem Gerät.
class StatsStore {
  static const _key = 'stats_v1';

  static Future<StatsBook> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      return StatsBook.decode(p.getString(_key));
    } catch (_) {
      return StatsBook();
    }
  }

  static Future<void> _save(StatsBook b) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key, b.encode());
    } catch (_) {}
  }

  static Future<void> record(SkatGame g, Iterable<int> seats) async {
    final b = await load();
    b.recordRound(g, seats);
    await _save(b);
  }

  static Future<void> reset() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove(_key);
    } catch (_) {}
  }
}
