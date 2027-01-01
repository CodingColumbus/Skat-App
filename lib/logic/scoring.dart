import 'dart:math' as math;
import 'rules.dart';

class ScoreInput {
  final GameType game;
  final bool mit;
  final int spitzen;
  final bool hand;
  final bool ouvert;
  final bool schneiderAnsage;
  final bool schwarzAnsage;
  final bool schneider; // erreicht
  final bool schwarz; // erreicht
  final bool won;
  final int bid;

  /// Stufe der Kontra-Kette: 0 keine, 1 Kontra, 2 Re, 3 Supra, 4 Hirsch.
  final int kontra;

  /// Bockrunde: alles zählt doppelt.
  final bool bock;

  /// Faktor bei Verlust (2 = doppelter Spielwert, wie in der Skatordnung).
  final int lossFactor;

  /// Faktor einer Bockrunde.
  final int bockFactor;
  const ScoreInput({
    required this.game,
    this.mit = true,
    this.spitzen = 1,
    this.hand = false,
    this.ouvert = false,
    this.schneiderAnsage = false,
    this.schwarzAnsage = false,
    this.schneider = false,
    this.schwarz = false,
    required this.won,
    this.bid = 0,
    this.kontra = 0,
    this.bock = false,
    this.lossFactor = 2,
    this.bockFactor = 2,
  });

  /// Faktor aus Kontra-Kette und Bockrunde.
  int get multiplier => (1 << kontra) * (bock ? bockFactor : 1);
}

/// Spielwert nach der Skatordnung.
int gameValue(ScoreInput i) {
  final g = i.game;
  if (g.isNull) {
    if (i.ouvert) return i.hand ? 59 : 46;
    return i.hand ? 35 : 23;
  }
  var mult = i.spitzen + 1; // Spiel
  if (i.hand) mult++;
  if (i.schneider || i.schneiderAnsage) mult++;
  if (i.schneiderAnsage) mult++;
  if (i.schwarz || i.schwarzAnsage) mult++;
  if (i.schwarzAnsage) mult++;
  if (i.ouvert) mult++;
  return g.baseValue * mult;
}

/// Punkte für den Alleinspieler (negativ bei Verlust, doppelt).
/// Kontra/Re/Bock multiplizieren das Ergebnis, bei Gewinn wie bei Verlust.
int scoreFor(ScoreInput i) {
  var v = gameValue(i);
  int result;
  if (i.bid > 0 && v < i.bid && i.won) {
    // Überreizt: Spiel verloren, Wert = kleinstes Vielfaches des Grundwerts >= Gebot.
    final b = i.game.baseValue;
    v = ((i.bid + b - 1) ~/ b) * b;
    result = -i.lossFactor * v;
  } else {
    result = i.won ? v : -i.lossFactor * v;
  }
  return result * i.multiplier;
}

/// Ergebnis einer Ramsch-Runde.
class RamschOutcome {
  /// Punkte je Sitz (nur beteiligte Sitze).
  final Map<int, int> deltas;
  final List<int> losers;
  final int? durchmarsch;
  final bool jungfrau;
  const RamschOutcome(this.deltas, this.losers, this.durchmarsch, this.jungfrau);
}

/// Ramsch-Wertung.
/// Fest ([fixed]): Wer die meisten Augen hat, bekommt −[penalty] (bei Gleichstand alle Betroffenen).
/// Sonst: Er bekommt seine Augen als Minuspunkte. Eine Jungfrau (Spieler ohne Stich)
/// verdoppelt den Verlust, wenn [jungfrauDouble] gilt. Ein Durchmarsch bringt +[penalty]
/// (fest) bzw. +120 (Augen). Bockrunde verdoppelt alles.
/// [augen]: Sitz -> Augen (inklusive Skat).
RamschOutcome ramschScore({
  required Map<int, int> augen,
  int? durchmarsch,
  bool jungfrau = false,
  bool bock = false,
  int bockFactor = 2,
  bool fixed = false,
  int penalty = 23,
  bool jungfrauDouble = true,
}) {
  final m = bock ? bockFactor : 1;
  final d = {for (final s in augen.keys) s: 0};
  if (durchmarsch != null) {
    d[durchmarsch] = (fixed ? penalty : 120) * m;
    return RamschOutcome(d, const [], durchmarsch, false);
  }
  final worst = augen.values.reduce(math.max);
  final losers = [for (final e in augen.entries) if (e.value == worst) e.key];
  final dbl = jungfrau && jungfrauDouble;
  for (final l in losers) {
    d[l] = -(fixed ? penalty : worst) * (dbl ? 2 : 1) * m;
  }
  return RamschOutcome(d, losers, null, dbl);
}

/// Seeger-Fabian: Gewinner 50 + Spielwert, Verlierer −(50 + doppelter Spielwert),
/// die Gegenspieler bekommen bei Verlust je 40.
Map<int, int> seegerDeltas({
  required int declarer,
  required int score,
  required List<int> opponents,
  int base = 50,
  int opp = 40,
}) {
  final d = {declarer: score > 0 ? base + score : -base + score};
  if (score <= 0) {
    for (final o in opponents) {
      d[o] = opp;
    }
  }
  return d;
}

/// Gültige Reizwerte aufsteigend.
List<int> bidValues() {
  final s = <int>{};
  for (final b in [9, 10, 11, 12, 23, 24]) {
    for (var m = 2; m <= 18; m++) {
      s.add(b * m);
    }
  }
  s.addAll([35, 46, 59]);
  final l = s.where((v) => v >= 18 && v <= 240).toList()..sort();
  return l;
}
