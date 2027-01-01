import 'dart:math';
import 'cards.dart';
import 'models.dart' show Ansage;
import 'rules.dart';
import 'scoring.dart';

/// Ergebnis der Handbewertung eines Bots.
class GameChoice {
  final GameType game;
  final int value; // geschätzter Reizwert
  const GameChoice(this.game, this.value);
}

int _jacks(List<SkatCard> h) => h.where((c) => c.isJack).length;

int _trumpCount(List<SkatCard> h, GameType g) => h.where((c) => isTrump(c, g)).length;

int _aces(List<SkatCard> h, {Suit? except}) =>
    h.where((c) => c.rank == Rank.ass && c.suit != except).length;

/// Bestes Spiel für eine Hand (10 oder 12 Karten). null = nichts spielbar.
GameChoice? bestGame(List<SkatCard> hand) {
  GameChoice? best;
  void consider(GameType g, int value) {
    if (best == null || value > best!.value) best = GameChoice(g, value);
  }

  final j = _jacks(hand);
  // Farbspiele
  for (final s in Suit.values) {
    final g = GameType.suit(s);
    final t = _trumpCount(hand, g);
    final a = _aces(hand, except: s);
    final ok = (j >= 2 && t >= 5) || (j >= 3 && t >= 4) || (j >= 1 && t >= 6) ||
        (j >= 2 && t >= 4 && a >= 2);
    if (!ok) continue;
    final (_, n) = spitzen(hand, g);
    consider(g, s.baseValue * (n + 1));
  }
  // Grand
  const grand = GameType.grand();
  if (j >= 3 || (j == 2 && _aces(hand) >= 3 && hand.any((c) => c.suit == Suit.kreuz && c.isJack))) {
    final (_, n) = spitzen(hand, grand);
    consider(grand, 24 * (n + 1));
  }
  // Null
  final high = hand.where((c) => c.rank == Rank.ass || c.rank == Rank.koenig || c.rank == Rank.zehn).length;
  if (j == 0 && high <= 2 && _aces(hand) == 0 && best == null) {
    consider(const GameType.nullGame(), 23);
  }
  return best;
}

/// Höchstes Gebot, bis zu dem ein Bot mitgeht (0 = nie).
int maxBid(List<SkatCard> hand, {int risk = 0}) {
  final v = bestGame(hand)?.value ?? 0;
  return v == 0 ? 0 : (v * (1 + 0.12 * risk)).round();
}

/// Wählt zwei Karten zum Drücken aus 12 Karten.
List<SkatCard> chooseDiscard(List<SkatCard> twelve, GameType g) {
  final cards = List.of(twelve);
  if (g.isNull) {
    cards.sort((a, b) => cardOrderNull(b) - cardOrderNull(a));
    return cards.take(2).toList();
  }
  // Nicht-Trumpf-Karten, möglichst Singles/Kurzfarben mit hohen Augen, Asse behalten.
  final cands = cards.where((c) => !isTrump(c, g) && c.rank != Rank.ass).toList();
  int suitLen(Suit s) => cards.where((c) => c.suit == s && !isTrump(c, g)).length;
  cands.sort((a, b) {
    final la = suitLen(a.suit), lb = suitLen(b.suit);
    // Kürzere Farben zuerst, dann mehr Augen
    if (la != lb) return la - lb;
    return b.points - a.points;
  });
  final out = cands.take(2).toList();
  if (out.length < 2) {
    final rest = cards.where((c) => !out.contains(c)).toList()
      ..sort((a, b) => a.points - b.points);
    out.addAll(rest.take(2 - out.length));
  }
  return out;
}

int cardOrderNull(SkatCard c) {
  const o = {
    Rank.sieben: 0, Rank.acht: 1, Rank.neun: 2, Rank.zehn: 3,
    Rank.bube: 4, Rank.dame: 5, Rank.koenig: 6, Rank.ass: 7,
  };
  return o[c.rank]!;
}

/// Kartenwahl eines Bots.
/// [trick]: bisher gespielte Karten (in Spielreihenfolge),
/// [seatsInTrick]: Sitze dazu, [declarer]: Sitz des Alleinspielers.
SkatCard botPlay({
  required List<SkatCard> hand,
  required List<SkatCard> trick,
  required List<int> seatsInTrick,
  required int seat,
  required int declarer,
  required GameType game,
  List<SkatCard> played = const [],
  double mistake = 0,
  Random? rng,
}) {
  final legal = legalMoves(hand, trick, game);
  if (legal.length == 1) return legal.first;
  // Anfänger-Fehler: gelegentlich eine zufällige erlaubte Karte.
  if (mistake > 0 && rng != null && rng.nextDouble() < mistake) return legal[rng.nextInt(legal.length)];
  if (game.isRamsch) return _ramschPlay(legal, trick, game);
  final amDeclarer = seat == declarer;

  if (game.isNull) return _nullPlay(legal, trick, game, amDeclarer);

  int cost(SkatCard c) => (isTrump(c, game) ? 100 : 0) + c.points + c.rank.order;

  // Kartenzählen: Was kann noch bei den anderen liegen?
  final seen = {...hand, ...played, ...trick};
  final remaining = [for (final c in fullDeck()) if (!seen.contains(c)) c];
  final trumpsLeft = remaining.where((c) => isTrump(c, game)).length;

  /// Kann keine unbekannte Karte [c] stechen (wenn [c] angespielt wird)?
  bool isMaster(SkatCard c) {
    final mine = cardStrength(c, game, c);
    return !remaining.any((r) => cardStrength(r, game, c) > mine);
  }

  if (trick.isEmpty) {
    final trumps = legal.where((c) => isTrump(c, game)).toList()
      ..sort((a, b) => cardStrength(b, game, b) - cardStrength(a, game, a));
    final sideMasters = legal.where((c) => !isTrump(c, game) && isMaster(c)).toList()
      ..sort((a, b) => b.points - a.points);
    if (amDeclarer) {
      // Erst Trümpfe ziehen, solange die Gegner noch welche haben und ich viele habe.
      if (trumpsLeft > 0 && trumps.length >= 3) return trumps.first;
      if (sideMasters.isNotEmpty) return sideMasters.first;
      if (trumps.isNotEmpty && trumpsLeft > 0) return trumps.first;
    } else {
      if (sideMasters.isNotEmpty) return sideMasters.first;
      final aces = legal.where((c) => c.rank == Rank.ass && !isTrump(c, game)).toList();
      if (aces.isNotEmpty) return aces.first;
    }
    final sorted = List.of(legal)..sort((a, b) => cost(a) - cost(b));
    return sorted.first;
  }

  // Zugeben
  final lead = trick.first;
  final wi = trickWinnerIndex(trick, game);
  final winnerSeat = seatsInTrick[wi];
  final winning = trick[wi];
  final last = trick.length == 2;
  final winners = legal.where((c) => cardStrength(c, game, lead) > cardStrength(winning, game, lead)).toList()
    ..sort((a, b) => cost(a) - cost(b));
  final partnerWinning = !amDeclarer && winnerSeat != declarer;

  if (partnerWinning) {
    // Schmieren, wenn der Stich sicher ist: ich bin letzter oder die Karte kann nicht mehr gestochen werden.
    final safe = last || !remaining.any((r) => cardStrength(r, game, lead) > cardStrength(winning, game, lead));
    if (safe) {
      final s = List.of(legal)..sort((a, b) => b.points - a.points);
      return s.first;
    }
    final s = List.of(legal)..sort((a, b) => cost(a) - cost(b));
    return s.first;
  }
  if (winners.isNotEmpty) {
    // Billigsten gewinnenden Stich nehmen. Lohnt sich der Stich kaum (keine Augen)
    // und ich bin nicht letzter, lieber billig zugeben, außer ich bin Alleinspieler.
    final trickPoints = trick.fold<int>(0, (a, c) => a + c.points);
    if (!amDeclarer && !last && trickPoints == 0 && winners.first.points >= 10) {
      final s = List.of(legal)..sort((a, b) => cost(a) - cost(b));
      return s.first;
    }
    return winners.first;
  }
  final s = List.of(legal)..sort((a, b) => cost(a) - cost(b));
  return s.first;
}

SkatCard _nullPlay(List<SkatCard> legal, List<SkatCard> trick, GameType g, bool declarer) {
  final sorted = List.of(legal)..sort((a, b) => cardOrderNull(a) - cardOrderNull(b));
  if (trick.isEmpty) return sorted.first;
  final lead = trick.first;
  final wi = trickWinnerIndex(trick, g);
  final winning = trick[wi];
  final under = sorted.where((c) => cardStrength(c, g, lead) < cardStrength(winning, g, lead)).toList();
  if (declarer) {
    // Möglichst drunter bleiben (höchste Karte darunter), sonst niedrigste.
    if (under.isNotEmpty) return under.last;
    return sorted.first;
  }
  return sorted.first;
}

/// Wie viel Spielwert hat das ausgewählte Spiel mit diesen Karten (für Anzeige).
int estimateValue(List<SkatCard> cards, GameType g, {bool hand = false, Ansage ansage = Ansage.keine}) {
  final ouvert = ansage == Ansage.ouvert;
  if (g.isNull) return gameValue(ScoreInput(game: g, hand: hand, ouvert: ouvert, won: true));
  final (_, n) = spitzen(cards, g);
  return gameValue(ScoreInput(
    game: g,
    spitzen: n,
    hand: hand,
    ouvert: ouvert,
    schneiderAnsage: ansage != Ansage.keine,
    schwarzAnsage: ansage == Ansage.schwarz || ouvert,
    won: true,
  ));
}

/// Ramsch: Stiche (und Augen) vermeiden. Beim Ausspielen eine niedrige Karte,
/// beim Zugeben möglichst unter dem aktuellen Stich bleiben und dabei Augen loswerden.
SkatCard _ramschPlay(List<SkatCard> legal, List<SkatCard> trick, GameType g) {
  // Je höher der Wert, desto gefährlicher (Trumpf, hoher Rang, Augen).
  int danger(SkatCard c) => (isTrump(c, g) ? 100 : 0) + c.rank.order * 2 + c.points;

  if (trick.isEmpty) {
    final s = List.of(legal)..sort((a, b) => danger(a) - danger(b));
    return s.first;
  }
  final lead = trick.first;
  final winning = trick[trickWinnerIndex(trick, g)];
  final best = cardStrength(winning, g, lead);
  final under = legal.where((c) => cardStrength(c, g, lead) < best).toList();
  if (under.isNotEmpty) {
    // Sicher drunter: die Karte mit den meisten Augen loswerden.
    under.sort((a, b) => b.points != a.points ? b.points - a.points : danger(b) - danger(a));
    return under.first;
  }
  // Muss stechen: mit der billigsten Karte.
  final s = List.of(legal)..sort((a, b) => danger(a) - danger(b));
  return s.first;
}

/// Soll der Bot in der Kontra-Kette erhöhen? [level] ist die aktuelle Stufe.
/// Gegenspieler sagen nur Kontra (Stufe 0 -> 1), der Alleinspieler antwortet nur mit Re (1 -> 2).
bool botKontra({
  required List<SkatCard> hand,
  required GameType game,
  required bool asDeclarer,
  required int level,
  int risk = 0,
}) {
  if (game.isNull || game.isRamsch) return false;
  final j = _jacks(hand);
  if (asDeclarer) {
    return level == 1 && j >= 3 && _trumpCount(hand, game) >= 6;
  }
  if (risk < 0) return level == 0 && j >= 3 && _aces(hand) >= 2;
  if (risk > 0) return level == 0 && (j >= 3 || (j >= 2 && _aces(hand) >= 2));
  return level == 0 && (j >= 3 || (j >= 2 && _aces(hand) >= 3));
}

/// Ansage bei einem Handspiel: nur bei sehr starken Händen Schneider ansagen.
Ansage botAnsage(List<SkatCard> hand, GameType g, {int risk = 0}) {
  if (g.isNull || g.isRamsch || risk < 0) return Ansage.keine;
  final j = _jacks(hand);
  final t = _trumpCount(hand, g);
  if (j >= 3 && t >= (risk > 0 ? 6 : 7) && _aces(hand) >= 2) return Ansage.schneider;
  return Ansage.keine;
}
