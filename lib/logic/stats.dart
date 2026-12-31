import 'dart:convert';
import 'game.dart';

/// Statistik eines Spielers (nach Namen geführt).
class PlayerStats {
  int rounds = 0; // gespielte Runden (ohne Aussetzen)
  int declared = 0; // als Alleinspieler
  int won = 0;
  int lost = 0;
  int points = 0;
  int ramschRounds = 0;
  int ramschLost = 0;
  int durchmarsch = 0;
  int bestRound = 0;
  int worstRound = 0;
  final Map<String, int> played = {}; // Spielart -> Anzahl als Alleinspieler
  final Map<String, int> wonBy = {}; // Spielart -> Siege

  double get winRate => declared == 0 ? 0 : won / declared;

  Map<String, dynamic> toJson() => {
        'rounds': rounds,
        'declared': declared,
        'won': won,
        'lost': lost,
        'points': points,
        'rr': ramschRounds,
        'rl': ramschLost,
        'dm': durchmarsch,
        'best': bestRound,
        'worst': worstRound,
        'played': played,
        'wonBy': wonBy,
      };

  static PlayerStats fromJson(Map<String, dynamic> j) {
    final s = PlayerStats()
      ..rounds = j['rounds'] as int? ?? 0
      ..declared = j['declared'] as int? ?? 0
      ..won = j['won'] as int? ?? 0
      ..lost = j['lost'] as int? ?? 0
      ..points = j['points'] as int? ?? 0
      ..ramschRounds = j['rr'] as int? ?? 0
      ..ramschLost = j['rl'] as int? ?? 0
      ..durchmarsch = j['dm'] as int? ?? 0
      ..bestRound = j['best'] as int? ?? 0
      ..worstRound = j['worst'] as int? ?? 0;
    (j['played'] as Map? ?? {}).forEach((k, v) => s.played[k as String] = v as int);
    (j['wonBy'] as Map? ?? {}).forEach((k, v) => s.wonBy[k as String] = v as int);
    return s;
  }
}

class StatsBook {
  final Map<String, PlayerStats> players = {};

  PlayerStats of(String name) => players.putIfAbsent(name, PlayerStats.new);

  /// Verbucht die gerade beendete Runde für die genannten Sitze.
  void recordRound(SkatGame g, Iterable<int> seats) {
    final r = g.result;
    if (r == null || g.history.isEmpty) return;
    final deltas = g.history.last.deltas;
    for (final seat in seats) {
      if (g.n == 4 && seat == g.dealer) continue; // Geber setzt aus
      final st = of(g.seats[seat].name);
      final d = deltas[seat];
      st.rounds++;
      st.points += d;
      if (d > st.bestRound) st.bestRound = d;
      if (d < st.worstRound) st.worstRound = d;
      if (r.isRamsch) {
        st.ramschRounds++;
        if (d < 0) st.ramschLost++;
        if (r.durchmarsch == seat) st.durchmarsch++;
      } else if (r.declarer == seat) {
        final label = r.game.label;
        st.declared++;
        st.played[label] = (st.played[label] ?? 0) + 1;
        if (r.score > 0) {
          st.won++;
          st.wonBy[label] = (st.wonBy[label] ?? 0) + 1;
        } else {
          st.lost++;
        }
      }
    }
  }

  String encode() => jsonEncode({for (final e in players.entries) e.key: e.value.toJson()});

  static StatsBook decode(String? s) {
    final b = StatsBook();
    if (s == null) return b;
    try {
      (jsonDecode(s) as Map).forEach((k, v) => b.players[k as String] = PlayerStats.fromJson((v as Map).cast<String, dynamic>()));
    } catch (_) {}
    return b;
  }
}
