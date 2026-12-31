import 'dart:convert';
import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:skat_app/logic/bot.dart';
import 'package:skat_app/logic/cards.dart';
import 'package:skat_app/logic/export.dart';
import 'package:skat_app/logic/stats.dart';
import 'package:skat_app/net/net.dart';
import 'package:skat_app/logic/game.dart';
import 'package:skat_app/logic/models.dart';
import 'package:skat_app/logic/rules.dart';
import 'package:skat_app/logic/scoring.dart';
import 'package:skat_app/logic/view.dart';

/// Unabhängige Referenz für die Bedienpflicht (absichtlich getrennt von rules.dart geschrieben).
String _cat(SkatCard c, GameType g) {
  if (g.kind == GameKind.nullGame) return c.suit.name;
  if (c.rank == Rank.bube) return 'T';
  if (g.kind == GameKind.suit && c.suit == g.trump) return 'T';
  return c.suit.name;
}

List<SkatCard> _refLegal(List<SkatCard> hand, List<SkatCard> trick, GameType g) {
  if (trick.isEmpty) return hand;
  final lead = _cat(trick.first, g);
  final same = hand.where((c) => _cat(c, g) == lead).toList();
  return same.isEmpty ? hand : same;
}

const _games = [
  GameType.suit(Suit.karo),
  GameType.suit(Suit.herz),
  GameType.suit(Suit.pik),
  GameType.suit(Suit.kreuz),
  GameType.grand(),
  GameType.nullGame(),
];

List<SeatInfo> _humans(int n) => [for (var i = 0; i < n; i++) SeatInfo('P$i', false)];

/// Spielt eine Runde mit zufälligen (erlaubten) Zügen und prüft dabei die Regeln.
void _playRandomRound(SkatGame g, Random r) {
  var guard = 0;
  while (g.phase != Phase.roundOver && g.phase != Phase.allPassed && guard++ < 1000) {
    final a = g.actingSeat;
    switch (g.phase) {
      case Phase.bidding:
        final pass = r.nextInt(3) == 0;
        if (g.callerToAct) {
          pass ? g.bidPass(a!) : g.bidCall(a!);
        } else {
          pass ? g.bidPass(a!) : g.bidHold(a!);
        }
      case Phase.decide18:
        g.decide18(a!, r.nextBool());
      case Phase.handDecision:
        r.nextBool() ? g.pickUpSkat(a!) : g.playHand(a!, _games[r.nextInt(6)]);
      case Phase.discard:
        expect(g.hands[a!].length, 12);
        g.discardAndPlay(a, g.hands[a].take(2).toList(), _games[r.nextInt(6)]);
      case Phase.playing:
        final seat = a!;
        final hand = List.of(g.hands[seat]);
        final legal = _refLegal(hand, g.trick, g.game!);
        for (final c in hand) {
          if (!legal.contains(c)) {
            final before = g.hands[seat].length;
            expect(g.playCard(seat, c), false, reason: 'Illegale Karte $c wurde akzeptiert');
            expect(g.hands[seat].length, before);
          }
        }
        // Falsche Sitze dürfen nicht spielen
        for (var s = 0; s < g.n; s++) {
          if (s != seat) expect(g.playCard(s, hand.first), false);
        }
        expect(Set.of(g.legalFor(seat)), Set.of(legal), reason: 'legalFor weicht von der Referenz ab');
        expect(g.playCard(seat, legal[r.nextInt(legal.length)]), true);
      case Phase.kontra:
        final seat = a!;
        for (var o = 0; o < g.n; o++) {
          if (o != seat) {
            expect(g.kontraCall(o), false, reason: 'Falscher Sitz darf nicht Kontra sagen');
            expect(g.kontraPass(o), false);
          }
        }
        r.nextBool() ? g.kontraCall(seat) : g.kontraPass(seat);
      case Phase.trickDone:
        g.collectTrick();
      default:
        fail('unerwartete Phase ${g.phase}');
    }
  }
  expect(guard < 1000, true, reason: 'Runde endet nicht');
  if (g.phase == Phase.roundOver) {
    final total = g.points.fold(0, (x, y) => x + y) + pointsOf(g.isHand ? g.skat : g.discarded);
    expect(total, 120);
    _checkResult(g);
    expect(g.hands.every((h) => h.isEmpty), true);
    expect(g.result, isNotNull);
  }
}

/// Prüft, dass das Rundenergebnis zu Kontra, Bock und Ramsch passt.
void _checkResult(SkatGame g) {
  final r = g.result!;
  expect(r.kontra, g.kontraLevel);
  expect(r.bock, g.bockRound);
  final m = (1 << r.kontra) * (r.bock ? 2 : 1);
  if (r.isRamsch) {
    expect(g.declarer, null);
    final d = r.ramschDeltas!;
    final a = r.ramschAugen!;
    expect(a.values.fold(0, (x, y) => x + y), 120);
    final fixed = g.rules.ramschFixed;
    final pen = g.rules.ramschPenalty;
    if (r.durchmarsch != null) {
      expect(d[r.durchmarsch!], (fixed ? pen : 120) * (r.bock ? 2 : 1));
      expect(d.values.where((v) => v != 0).length, 1);
    } else {
      final worst = a.values.reduce(max);
      for (final e in a.entries) {
        expect(d[e.key], e.value == worst ? -(fixed ? pen : worst) * (r.jungfrau ? 2 : 1) * (r.bock ? 2 : 1) : 0);
      }
    }
  } else {
    final base = r.score > 0 ? r.gameValue : -2 * r.gameValue;
    // Überreizen kann den Verlustwert erhöhen; sonst muss es genau passen.
    if (r.score > 0) {
      expect(r.score, r.gameValue * m);
    } else {
      expect(r.score <= base * m, true, reason: 'Verlust ${r.score} kleiner als erwartet ${base * m}');
      expect(r.score % m, 0);
    }
  }
}

/// Führt Reizen und Spielansage so aus, dass die Mittelhand mit [game] Alleinspieler wird (Hand).
void _toKontra(SkatGame g, GameType game) {
  expect(g.bidCall(g.mittelhand), true);
  expect(g.bidPass(g.vorhand), true);
  expect(g.bidPass(g.hinterhand), true);
  expect(g.declarer, g.mittelhand);
  expect(g.playHand(g.mittelhand, game), true);
}

/// Wie `group`, aber ohne Abhängigkeit von dessen Verfügbarkeit im Mini-Runner.
void group_(String name, void Function() body) => body();

/// Bringt eine Reizphase zu einem gespielten Spiel (Mittelhand spielt Kreuz Hand, kein Kontra);
/// wird [forcePlay] nicht gesetzt, tut sie nichts, wenn nicht gereizt wird.
void _toKontraOrSkip(SkatGame g, {bool forcePlay = false}) {
  if (g.phase != Phase.bidding) return;
  g.bidCall(g.mittelhand);
  g.bidPass(g.vorhand);
  g.bidPass(g.hinterhand);
  g.playHand(g.mittelhand, const GameType.suit(Suit.kreuz));
  if (g.phase == Phase.kontra) {
    while (g.phase == Phase.kontra) {
      g.kontraPass(g.actingSeat!);
    }
  }
}

void _playOut(SkatGame g, Random r) {
  var guard = 0;
  while (g.phase != Phase.roundOver && guard++ < 200) {
    if (g.phase == Phase.trickDone) {
      g.collectTrick();
      continue;
    }
    final seat = g.actingSeat!;
    final legal = g.legalFor(seat);
    expect(g.playCard(seat, legal[r.nextInt(legal.length)]), true);
  }
  expect(g.phase, Phase.roundOver);
}

Future<void> _until(bool Function() cond, {int seconds = 10}) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (!cond() && DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

/// Mittelhand wird Alleinspieler und spielt [game] Hand mit [an].
bool _handWith(SkatGame g, GameType game, Ansage an) {
  g.bidCall(g.mittelhand);
  g.bidPass(g.vorhand);
  g.bidPass(g.hinterhand);
  return g.playHand(g.mittelhand, game, ansage: an);
}

void main() {
  test('Deck hat 32 Karten, 120 Augen', () {
    final d = fullDeck();
    expect(d.length, 32);
    expect(pointsOf(d), 120);
  });

  test('Buben sind Trumpf, Kreuz-Bube sticht Pik-Bube', () {
    const g = GameType.suit(Suit.herz);
    final trick = [
      const SkatCard(Suit.herz, Rank.ass),
      const SkatCard(Suit.pik, Rank.bube),
      const SkatCard(Suit.kreuz, Rank.bube),
    ];
    expect(trickWinnerIndex(trick, g), 2);
  });

  test('Bedienpflicht: Bube ist keine Farbkarte', () {
    const g = GameType.suit(Suit.karo);
    final hand = [const SkatCard(Suit.pik, Rank.bube), const SkatCard(Suit.pik, Rank.ass), const SkatCard(Suit.herz, Rank.sieben)];
    final legal = legalMoves(hand, [const SkatCard(Suit.pik, Rank.zehn)], g);
    expect(legal, [const SkatCard(Suit.pik, Rank.ass)]);
  });

  test('Trumpf angespielt: nur Trumpf (auch Buben) erlaubt', () {
    const g = GameType.suit(Suit.herz);
    final hand = [const SkatCard(Suit.pik, Rank.bube), const SkatCard(Suit.herz, Rank.sieben), const SkatCard(Suit.pik, Rank.ass)];
    final legal = legalMoves(hand, [const SkatCard(Suit.herz, Rank.ass)], g);
    expect(Set.of(legal), {const SkatCard(Suit.pik, Rank.bube), const SkatCard(Suit.herz, Rank.sieben)});
  });

  test('Null: 10 liegt zwischen 9 und Bube', () {
    const g = GameType.nullGame();
    final trick = [const SkatCard(Suit.herz, Rank.neun), const SkatCard(Suit.herz, Rank.zehn)];
    expect(trickWinnerIndex(trick, g), 1);
  });

  test('Spitzen: mit 2 Spiel 3', () {
    const g = GameType.suit(Suit.kreuz);
    final cards = [const SkatCard(Suit.kreuz, Rank.bube), const SkatCard(Suit.pik, Rank.bube), const SkatCard(Suit.karo, Rank.bube)];
    final (mit, n) = spitzen(cards, g);
    expect(mit, true);
    expect(n, 2);
  });

  test('Wertung: Kreuz mit 1 gewonnen = 24, verloren = -48', () {
    const g = GameType.suit(Suit.kreuz);
    expect(scoreFor(const ScoreInput(game: g, spitzen: 1, won: true)), 24);
    expect(scoreFor(const ScoreInput(game: g, spitzen: 1, won: false)), -48);
  });

  test('Wertung: Null Hand 35, Grand mit 2 Hand 96', () {
    expect(gameValue(const ScoreInput(game: GameType.nullGame(), hand: true, won: true)), 35);
    expect(gameValue(const ScoreInput(game: GameType.grand(), spitzen: 2, hand: true, won: true)), 96);
  });

  test('Überreizt: Gebot 30 bei Karo mit 1 -> verloren', () {
    const g = GameType.suit(Suit.karo);
    expect(scoreFor(const ScoreInput(game: g, spitzen: 1, won: true, bid: 30)), -72);
  });

  test('Engine lehnt illegale Züge ab (500 Zufallsrunden, 3 und 4 Sitze)', () {
    final r = Random(42);
    for (final n in [3, 4]) {
      final g = SkatGame(seats: _humans(n), rng: Random(7));
      var finished = 0;
      for (var i = 0; i < 250; i++) {
        _playRandomRound(g, r);
        if (g.phase == Phase.roundOver) finished++;
        expect(g.nextRound(), true);
      }
      expect(finished > 50, true);
      g.dispose();
    }
  });

  test('4 Sitze: Geber setzt aus und bekommt keine Karten', () {
    final g = SkatGame(seats: _humans(4), rng: Random(1));
    for (var i = 0; i < 8; i++) {
      expect(g.hands[g.dealer], isEmpty);
      expect(g.order.contains(g.dealer), false);
      expect(g.order.length, 3);
      g.nextRound();
    }
    g.dispose();
  });

  test('Ansicht überträgt sich verlustfrei als JSON und verbirgt fremde Karten', () {
    final g = SkatGame(seats: _humans(3), rng: Random(3));
    final v = g.viewFor(1);
    final back = GameView.fromJson(v.toJson());
    expect(back.myHand, g.hands[1]);
    expect(back.handSizes, [10, 10, 10]);
    expect(back.names, v.names);
    expect(back.phase, v.phase);
    // Sitz 1 darf Sitz 0s Karten nicht in seiner Ansicht haben.
    expect(v.myHand.any(g.hands[0].contains), false);
    expect(v.toJson()['mh'], cardsToJson(g.hands[1]));
    g.dispose();
  });

  for (final n in [3, 4]) {
    test('Bots spielen ganze Runden ohne zu hängen ($n Sitze)', () async {
      final seats = [for (var i = 0; i < n; i++) SeatInfo('B$i', true)];
      final g = SkatGame(seats: seats, botDelay: Duration.zero, trickDelay: Duration.zero, rng: Random(n));
      var rounds = 0;
      final deadline = DateTime.now().add(const Duration(seconds: 25));
      while (rounds < 6 && DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
        if (g.phase == Phase.roundOver || g.phase == Phase.allPassed) {
          if (g.phase == Phase.roundOver) rounds++;
          g.nextRound();
        }
      }
      expect(rounds >= 3, true, reason: 'Bots haben nur $rounds Runden geschafft');
      g.dispose();
    });
  }

  group_('Kontra, Re, Supra, Hirsch', () {
    test('Wertung: Kontra x2, Re x4, Bock x2, beides x8 (Gewinn und Verlust)', () {
      const g = GameType.suit(Suit.kreuz);
      expect(scoreFor(const ScoreInput(game: g, spitzen: 1, won: true, kontra: 1)), 48);
      expect(scoreFor(const ScoreInput(game: g, spitzen: 1, won: false, kontra: 1)), -96);
      expect(scoreFor(const ScoreInput(game: g, spitzen: 1, won: true, kontra: 2)), 96);
      expect(scoreFor(const ScoreInput(game: g, spitzen: 1, won: true, bock: true)), 48);
      expect(scoreFor(const ScoreInput(game: g, spitzen: 1, won: false, kontra: 2, bock: true)), -384);
      expect(scoreFor(const ScoreInput(game: g, spitzen: 1, won: true, kontra: 4)), 24 * 16);
    });

    test('Kontra rettet kein überreiztes Spiel: Verlust wird vervielfacht', () {
      const g = GameType.suit(Suit.karo);
      expect(scoreFor(const ScoreInput(game: g, spitzen: 1, won: true, bid: 30, kontra: 1)), -144);
    });

    test('Ablauf: beide Gegner passen -> Spiel läuft ohne Faktor', () {
      final g = SkatGame(seats: _humans(3), rules: const SkatRules(kontraMax: 4), rng: Random(11));
      _toKontra(g, const GameType.suit(Suit.kreuz));
      expect(g.phase, Phase.kontra);
      final opp = g.opponents;
      expect(opp, [g.vorhand, g.hinterhand]);
      expect(g.actingSeat, g.vorhand);
      expect(g.kontraPass(g.hinterhand), false); // nicht dran
      expect(g.kontraPass(g.vorhand), true);
      expect(g.actingSeat, g.hinterhand); // zweiter Gegner darf auch noch
      expect(g.kontraPass(g.hinterhand), true);
      expect(g.phase, Phase.playing);
      expect(g.kontraLevel, 0);
      _playOut(g, Random(1));
      expect(g.result!.kontra, 0);
      g.dispose();
    });

    test('Ablauf: Kontra, Re, Supra, Hirsch (zweiter Gegner kann Kontra sagen)', () {
      final g = SkatGame(seats: _humans(3), rules: const SkatRules(kontraMax: 4), rng: Random(12));
      _toKontra(g, const GameType.grand());
      final d = g.declarer!;
      expect(g.kontraPass(g.vorhand), true);
      expect(g.kontraCall(g.hinterhand), true);
      expect(g.kontraLevel, 1);
      expect(g.actingSeat, d);
      expect(g.kontraCall(g.vorhand), false);
      expect(g.kontraCall(d), true); // Re
      expect(g.kontraLevel, 2);
      expect(g.actingSeat, g.vorhand); // wieder die Gegner
      expect(g.kontraCall(g.vorhand), true); // Supra
      expect(g.actingSeat, d);
      expect(g.kontraCall(d), true); // Hirsch
      expect(g.kontraLevel, 4);
      expect(g.phase, Phase.playing); // höher geht nicht
      _playOut(g, Random(2));
      expect(g.result!.kontra, 4);
      _checkResult(g);
      final r = g.result!;
      expect(r.score, (r.score > 0 ? r.gameValue : -2 * r.gameValue) * 16);
      g.dispose();
    });

    test('Nur Kontra/Re erlaubt (kontraMax 2): nach Re geht es sofort los', () {
      final g = SkatGame(seats: _humans(3), rules: const SkatRules(kontraMax: 2), rng: Random(13));
      _toKontra(g, const GameType.suit(Suit.herz));
      expect(g.kontraCall(g.vorhand), true);
      expect(g.kontraCall(g.declarer!), true);
      expect(g.phase, Phase.playing);
      expect(g.kontraLevel, 2);
      g.dispose();
    });

    test('Ohne Kontra-Regel gibt es keine Kontra-Phase', () {
      final g = SkatGame(seats: _humans(3), rng: Random(14));
      _toKontra(g, const GameType.suit(Suit.kreuz));
      expect(g.phase, Phase.playing);
      expect(g.kontraCall(g.vorhand), false);
      g.dispose();
    });

    test('Bot-Entscheidung: Gegner mit starker Hand sagt Kontra, Alleinspieler antwortet nur mit Re', () {
      const g = GameType.suit(Suit.kreuz);
      final strong = [
        const SkatCard(Suit.kreuz, Rank.bube), const SkatCard(Suit.pik, Rank.bube), const SkatCard(Suit.herz, Rank.bube),
        const SkatCard(Suit.karo, Rank.ass), const SkatCard(Suit.herz, Rank.ass),
      ];
      expect(botKontra(hand: strong, game: g, asDeclarer: false, level: 0), true);
      expect(botKontra(hand: strong, game: g, asDeclarer: false, level: 2), false);
      expect(botKontra(hand: strong, game: const GameType.nullGame(), asDeclarer: false, level: 0), false);
      expect(botKontra(hand: [const SkatCard(Suit.karo, Rank.sieben)], game: g, asDeclarer: false, level: 0), false);
    });
  });

  group_('Ramsch', () {
    test('Wertung: Verlierer bekommt seine Augen als Minus, Jungfrau verdoppelt, Durchmarsch +120', () {
      var o = ramschScore(augen: {0: 70, 1: 30, 2: 20});
      o = ramschScore(augen: {0: 70, 1: 30, 2: 20}, fixed: true);
      expect(o.deltas, {0: -23, 1: 0, 2: 0});
      o = ramschScore(augen: {0: 60, 1: 60, 2: 0}, fixed: true, jungfrau: true, jungfrauDouble: false);
      expect(o.deltas, {0: -23, 1: -23, 2: 0});
      o = ramschScore(augen: {0: 0, 1: 120, 2: 0}, fixed: true, durchmarsch: 1, bock: true);
      expect(o.deltas, {0: 0, 1: 46, 2: 0});
      o = ramschScore(augen: {0: 70, 1: 30, 2: 20});
      expect(o.deltas, {0: -70, 1: 0, 2: 0});
      o = ramschScore(augen: {0: 70, 1: 50, 2: 0}, jungfrau: true);
      expect(o.deltas, {0: -140, 1: 0, 2: 0});
      o = ramschScore(augen: {0: 60, 1: 60, 2: 0}, jungfrau: true);
      expect(o.deltas, {0: -120, 1: -120, 2: 0}); // Gleichstand: beide verlieren
      o = ramschScore(augen: {0: 0, 1: 120, 2: 0}, durchmarsch: 1);
      expect(o.deltas, {0: 0, 1: 120, 2: 0});
      o = ramschScore(augen: {0: 70, 1: 30, 2: 20}, bock: true);
      expect(o.deltas, {0: -140, 1: 0, 2: 0});
    });

    test('Ohne Ramsch-Regel: alle passen -> neu geben (wie bisher)', () {
      final g = SkatGame(seats: _humans(3), rng: Random(21));
      g.bidPass(g.mittelhand);
      g.bidPass(g.hinterhand);
      expect(g.phase, Phase.decide18);
      g.decide18(g.declarer!, false);
      expect(g.phase, Phase.allPassed);
      g.dispose();
    });

    test('Mit Ramsch-Regel: Vorhand wirft ein -> Ramsch, jeder für sich', () {
      for (final n in [3, 4]) {
        final g = SkatGame(seats: _humans(n), rules: const SkatRules(ramsch: true), rng: Random(22));
        g.bidPass(g.mittelhand);
        g.bidPass(g.hinterhand);
        expect(g.decide18(g.declarer!, false), true);
        expect(g.phase, Phase.playing);
        expect(g.game!.isRamsch, true);
        expect(g.declarer, null);
        expect(g.turn, g.vorhand);
        // Buben sind Trumpf, es gilt Bedienpflicht wie beim Grand.
        expect(isTrump(const SkatCard(Suit.karo, Rank.bube), g.game!), true);
        expect(isTrump(const SkatCard(Suit.karo, Rank.ass), g.game!), false);
        final v = g.viewFor(g.vorhand);
        expect(v.isRamsch, true);
        expect(GameView.fromJson(v.toJson()).isRamsch, true);
        _playOut(g, Random(3));
        _checkResult(g);
        expect(g.result!.isRamsch, true);
        expect(g.totals.fold(0, (a, b) => a + b) != 0, true);
        // Skat wird am Ende aufgedeckt
        expect(g.viewFor(0).revealedSkat.length, 2);
        g.dispose();
      }
    });

    test('Skat zählt für den Gewinner des letzten Stichs', () {
      final g = SkatGame(seats: _humans(3), rules: const SkatRules(ramsch: true), rng: Random(23));
      g.bidPass(g.mittelhand);
      g.bidPass(g.hinterhand);
      g.decide18(g.declarer!, false);
      final skatPts = pointsOf(g.skat);
      _playOut(g, Random(5));
      final r = g.result!;
      expect(r.ramschAugen!.values.fold(0, (a, b) => a + b), 120);
      expect(g.points[g.lastTrickWinner!] >= skatPts, true);
      g.dispose();
    });

    test('Ramsch-Bot spielt nur erlaubte Karten und beendet die Runde', () async {
      final seats = [for (var i = 0; i < 3; i++) SeatInfo('B$i', true)];
      var ramschRounds = 0;
      final g = SkatGame(
          seats: seats,
          rules: const SkatRules(ramsch: true, ramschFixed: false, kontraMax: 4, bock: true, bockOnLost: true, bockOnRamsch: true),
          botDelay: Duration.zero,
          trickDelay: Duration.zero,
          rng: Random(99));
      final deadline = DateTime.now().add(const Duration(seconds: 40));
      var rounds = 0;
      while (rounds < 60 && DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
        if (g.phase == Phase.roundOver) {
          rounds++;
          _checkResult(g);
          if (g.result!.isRamsch) ramschRounds++;
          g.nextRound();
        } else if (g.phase == Phase.allPassed) {
          g.nextRound();
        }
      }
      expect(rounds >= 30, true, reason: 'nur $rounds Runden');
      expect(ramschRounds >= 1, true, reason: 'kein Ramsch aufgetreten');
      g.dispose();
    });
  });

  group_('Bockrunden', () {
    test('Verlorenes Spiel löst Bock aus: n Spiele doppelt, danach wieder normal', () {
      for (final n in [3, 4]) {
        final g = SkatGame(
            seats: _humans(n),
            rules: const SkatRules(bock: true, bockOnLost: true, bockOnKontra: false),
            rng: Random(31));
        var triggered = false;
        var guard = 0;
        // Spiele zufällig, bis eine Runde verloren wird.
        while (!triggered && guard++ < 300) {
          if (g.phase == Phase.bidding) {
            _toKontraOrSkip(g);
          }
          if (g.phase == Phase.playing) _playOut(g, Random(guard));
          if (g.phase == Phase.roundOver) {
            triggered = g.result!.newBock > 0;
            if (!triggered) expect(g.bockLeft, 0);
          }
          if (!triggered) g.nextRound();
        }
        expect(triggered, true);
        expect(g.result!.score < 0, true);
        expect(g.bockLeft, 3);
        // Die nächsten 3 Spiele sind Bockrunden (Einwerfen zählt nicht mit).
        for (var k = 0; k < 3; k++) {
          g.nextRound();
          expect(g.bockRound, true, reason: 'Spiel $k von 3 sollte Bock sein');
          expect(g.viewFor(0).bock, true);
          _toKontraOrSkip(g, forcePlay: true);
          _playOut(g, Random(100 + k));
          expect(g.result!.bock, true);
          _checkResult(g);
          // Wird in der Bockrunde erneut verloren, verlängert sich der Bock (bockStack).
          if (g.result!.newBock == 0) {
            expect(g.bockLeft, 3 - k - 1);
          }
          if (g.result!.newBock > 0) break;
        }
        g.dispose();
      }
    });

    test('Ohne bockStack verlängert sich eine Bockrunde nicht', () {
      final g = SkatGame(
          seats: _humans(3),
          rules: const SkatRules(bock: true, bockStack: false, bockOnLost: true, bockOnKontra: false),
          rng: Random(32));
      g.bockLeft = 2;
      g.deal();
      expect(g.bockRound, true);
      _toKontraOrSkip(g, forcePlay: true);
      _playOut(g, Random(7));
      expect(g.result!.newBock, 0);
      expect(g.bockLeft, 1);
      g.dispose();
    });

    test('Bock ist aus, wenn die Regel aus ist', () {
      final g = SkatGame(seats: _humans(3), rng: Random(33));
      g.bockLeft = 5;
      g.deal();
      expect(g.bockRound, false);
      g.dispose();
    });
  });

  test('Ergebnis und Ansicht mit Kontra/Bock/Ramsch überstehen JSON', () {
    const res = RoundResult(
      declarer: -1,
      game: GameType.ramsch(),
      won: false,
      declarerPoints: 0,
      score: 0,
      gameValue: 0,
      schneider: false,
      schwarz: false,
      hand: false,
      kontra: 0,
      bock: true,
      newBock: 3,
      ramschAugen: {0: 70, 1: 30, 2: 20},
      ramschDeltas: {0: -140, 1: 0, 2: 0},
      jungfrau: false,
    );
    final back = RoundResult.fromJson(jsonDecode(jsonEncode(res.toJson())) as Map<String, dynamic>);
    expect(back.ramschAugen, {0: 70, 1: 30, 2: 20});
    expect(back.ramschDeltas, {0: -140, 1: 0, 2: 0});
    expect(back.bock, true);
    expect(back.newBock, 3);
    expect(back.isRamsch, true);

    final g = SkatGame(seats: _humans(3), rules: const SkatRules(kontraMax: 4, ramsch: true, bock: true), rng: Random(41));
    g.bockLeft = 2;
    g.deal();
    final v = GameView.fromJson(jsonDecode(jsonEncode(g.viewFor(0).toJson())) as Map<String, dynamic>);
    expect(v.bock, true);
    expect(v.bockLeft, 2);
    expect(v.ramschOn, true);
    g.dispose();
  });

  test('SkatRules: Speichern und Laden', () {
    const r = SkatRules(ramsch: true, kontraMax: 4, bock: true, bockOnLost: false, bockStack: false);
    final b = SkatRules.decode(r.encode());
    expect(b.ramsch, true);
    expect(b.kontraMax, 4);
    expect(b.bockOnLost, false);
    expect(b.bockStack, false);
    expect(SkatRules.decode('kaputt').anyVariant, false);
    expect(SkatRules.decode(null).anyVariant, false);
  });

  group_('Ansagen', () {
    test('Gültigkeit: Schneider/Schwarz nur bei Hand, Ouvert bei Hand oder Null', () {
      final g = SkatGame(seats: _humans(3), rng: Random(51));
      g.bidCall(g.mittelhand);
      g.bidPass(g.vorhand);
      g.bidPass(g.hinterhand);
      expect(g.playHand(g.mittelhand, const GameType.nullGame(), ansage: Ansage.schneider), false);
      expect(g.playHand(g.mittelhand, const GameType.ramsch()), false);
      g.pickUpSkat(g.mittelhand);
      final two = g.hands[g.mittelhand].take(2).toList();
      expect(g.discardAndPlay(g.mittelhand, two, const GameType.grand(), ansage: Ansage.ouvert), false);
      expect(g.discardAndPlay(g.mittelhand, two, const GameType.grand(), ansage: Ansage.schneider), false);
      expect(g.discardAndPlay(g.mittelhand, two, const GameType.nullGame(), ansage: Ansage.ouvert), true);
      expect(g.ansage, Ansage.ouvert);
      g.dispose();
    });

    test('Schwarz angesagt: Wert Spielstufen, Verlust wenn nicht alle Stiche', () {
      final g = SkatGame(seats: _humans(3), rng: Random(52));
      expect(_handWith(g, const GameType.suit(Suit.kreuz), Ansage.schwarz), true);
      final sp = spitzen(g.twelve, g.game!).$2;
      _playOut(g, Random(4));
      final r = g.result!;
      expect(r.ansage, Ansage.schwarz.index);
      expect(r.gameValue, 12 * (sp + 1 + 1 + 2 + 2)); // Spiel, Hand, Schneider(+angesagt), Schwarz(+angesagt)
      if (g.tricksWon[g.declarer!] < 10) expect(r.score < 0, true);
      g.dispose();
    });

    test('Schneider angesagt: Verlust unter 90 Augen, auch bei 61+', () {
      var checked = 0;
      for (var seed = 0; seed < 60 && checked < 3; seed++) {
        final g = SkatGame(seats: _humans(3), rng: Random(seed));
        _handWith(g, const GameType.suit(Suit.kreuz), Ansage.schneider);
        _playOut(g, Random(seed));
        final r = g.result!;
        final pts = r.declarerPoints;
        if (pts >= 61 && pts < 90) {
          expect(r.score < 0, true, reason: '$pts Augen bei angesagtem Schneider müssen verlieren');
          checked++;
        }
        if (pts >= 90) expect(r.score > 0, true);
        g.dispose();
      }
      expect(checked >= 1, true);
    });

    test('Ouvert: Hand des Alleinspielers ist für alle sichtbar, erst nach der Kontra-Phase', () {
      final g = SkatGame(seats: _humans(3), rules: const SkatRules(kontraMax: 2), rng: Random(53));
      expect(_handWith(g, const GameType.grand(), Ansage.ouvert), true);
      expect(g.phase, Phase.kontra);
      expect(g.viewFor(g.vorhand).openHand, isEmpty);
      g.kontraPass(g.vorhand);
      g.kontraPass(g.hinterhand);
      final v = g.viewFor(g.vorhand);
      expect(v.openHand, g.hands[g.mittelhand]);
      expect(GameView.fromJson(v.toJson()).openHand, v.openHand);
      g.dispose();
    });

    test('Bot sagt nur bei sehr starker Hand Schneider an', () {
      final strong = [
        const SkatCard(Suit.kreuz, Rank.bube), const SkatCard(Suit.pik, Rank.bube), const SkatCard(Suit.herz, Rank.bube),
        const SkatCard(Suit.kreuz, Rank.ass), const SkatCard(Suit.kreuz, Rank.zehn), const SkatCard(Suit.kreuz, Rank.koenig),
        const SkatCard(Suit.kreuz, Rank.dame), const SkatCard(Suit.kreuz, Rank.neun), const SkatCard(Suit.herz, Rank.ass),
        const SkatCard(Suit.pik, Rank.ass),
      ];
      expect(botAnsage(strong, const GameType.suit(Suit.kreuz)), Ansage.schneider);
      expect(botAnsage(strong, const GameType.nullGame()), Ansage.keine);
      expect(botAnsage([const SkatCard(Suit.karo, Rank.sieben)], const GameType.suit(Suit.karo)), Ansage.keine);
    });
  });

  group_('Hausregeln: Kontra -> 3 Böcke, Ramsch -23, Seeger', () {
    test('Kontra löst automatisch drei Bockspiele aus, ohne Kontra nicht', () {
      final g = SkatGame(seats: _humans(3), rules: SkatRules.hausregeln, rng: Random(61));
      _toKontra(g, const GameType.suit(Suit.kreuz));
      g.kontraCall(g.vorhand);
      g.kontraPass(g.declarer!);
      _playOut(g, Random(1));
      expect(g.result!.newBock, 3);
      expect(g.bockLeft, 3);
      final h = SkatGame(seats: _humans(3), rules: SkatRules.hausregeln, rng: Random(62));
      _toKontra(h, const GameType.suit(Suit.kreuz));
      h.kontraPass(h.vorhand);
      h.kontraPass(h.hinterhand);
      _playOut(h, Random(1));
      expect(h.result!.newBock, 0);
      expect(h.bockLeft, 0);
      g.dispose();
      h.dispose();
    });

    test('Ramsch fest: Verlierer bekommt genau -23', () {
      final g = SkatGame(seats: _humans(3), rules: SkatRules.hausregeln, rng: Random(63));
      g.bidPass(g.mittelhand);
      g.bidPass(g.hinterhand);
      g.decide18(g.declarer!, false);
      _playOut(g, Random(2));
      final d = g.result!.ramschDeltas!;
      if (g.result!.durchmarsch == null) {
        expect(d.values.where((v) => v == -23).isNotEmpty, true);
        expect(d.values.every((v) => v == 0 || v == -23), true);
      }
      g.dispose();
    });

    test('Seeger-Fabian im Live-Spiel: Gewinner +50, Verlierer -50, Gegner +40', () {
      expect(seegerDeltas(declarer: 0, score: 24, opponents: [1, 2]), {0: 74});
      expect(seegerDeltas(declarer: 0, score: -48, opponents: [1, 2]), {0: -98, 1: 40, 2: 40});
      final g = SkatGame(seats: _humans(3), rules: const SkatRules(seeger: true), rng: Random(64));
      _toKontra(g, const GameType.suit(Suit.kreuz));
      _playOut(g, Random(3));
      final r = g.result!;
      final last = g.history.last.deltas;
      expect(last[g.declarer!], r.score > 0 ? 50 + r.score : -50 + r.score);
      expect(g.totals, last);
      g.dispose();
    });
  });

  group_('Speichern, Rückgängig, Verlauf, Reconnect-Flag', () {
    test('Speichern und Wiederherstellen mitten im Spiel (JSON) ergibt identischen Zustand', () {
      final g = SkatGame(seats: _humans(3), rules: SkatRules.hausregeln, rng: Random(71));
      _toKontra(g, const GameType.suit(Suit.herz));
      g.kontraPass(g.vorhand);
      g.kontraPass(g.hinterhand);
      for (var i = 0; i < 7; i++) {
        if (g.phase == Phase.trickDone) {
          g.collectTrick();
          continue;
        }
        final seat = g.actingSeat!;
        g.playCard(seat, g.legalFor(seat).first);
      }
      final snap = jsonEncode(g.toJson());
      final h = SkatGame.restore(jsonDecode(snap) as Map<String, dynamic>);
      expect(jsonEncode(h.toJson()), snap);
      // Beide spielen identisch weiter und enden gleich.
      _playOut(g, Random(9));
      _playOut(h, Random(9));
      expect(jsonEncode(h.toJson()), jsonEncode(g.toJson()));
      g.dispose();
      h.dispose();
    });

    test('Rückgängig: restoreFrom setzt den früheren Zustand exakt zurück', () {
      final g = SkatGame(seats: _humans(3), rng: Random(72));
      _toKontra(g, const GameType.suit(Suit.kreuz));
      final snap = jsonEncode(g.toJson());
      final seat = g.actingSeat!;
      final card = g.legalFor(seat).first;
      expect(g.playCard(seat, card), true);
      expect(jsonEncode(g.toJson()) == snap, false);
      g.restoreFrom(jsonDecode(snap) as Map<String, dynamic>);
      expect(jsonEncode(g.toJson()), snap);
      expect(g.hands[seat].contains(card), true);
      expect(g.trick, isEmpty);
      g.dispose();
    });

    test('Verlauf sammelt jede Runde und überträgt sich in die Ansicht', () {
      final g = SkatGame(seats: _humans(3), rng: Random(73));
      for (var i = 0; i < 3; i++) {
        _toKontra(g, const GameType.suit(Suit.kreuz));
        _playOut(g, Random(i));
        g.nextRound();
      }
      expect(g.history.length, 3);
      expect(g.history.map((h) => h.round).toList(), [1, 2, 3]);
      final v = GameView.fromJson(jsonDecode(jsonEncode(g.viewFor(0).toJson())) as Map<String, dynamic>);
      expect(v.history.length, 3);
      final sum = List.filled(3, 0);
      for (final h in g.history) {
        for (var i = 0; i < 3; i++) {
          sum[i] += h.deltas[i];
        }
      }
      expect(sum, g.totals);
      g.dispose();
    });

    test('Weg-Markierung: Bot übernimmt vorübergehend, Mensch kommt zurück', () {
      final g = SkatGame(seats: _humans(3), rng: Random(74));
      g.replaceWithBot(1);
      expect(g.seats[1].isBot, true);
      expect(g.viewFor(0).names[1].contains('(Bot)'), true);
      g.restoreHuman(1);
      expect(g.seats[1].isBot, false);
      expect(g.viewFor(0).names[1], 'P1');
      g.dispose();
    });
  });

  test('Statistik: Alleinspieler, Siege, Ramsch', () {
    final book = StatsBook();
    final g = SkatGame(seats: _humans(3), rules: SkatRules.hausregeln, rng: Random(81));
    _toKontra(g, const GameType.suit(Suit.kreuz));
    g.kontraPass(g.vorhand);
    g.kontraPass(g.hinterhand);
    _playOut(g, Random(5));
    book.recordRound(g, [0, 1, 2]);
    final d = g.declarer!;
    final st = book.of('P$d');
    expect(st.declared, 1);
    expect(st.won + st.lost, 1);
    expect(st.points, g.history.last.deltas[d]);
    expect(book.of('P${(d + 1) % 3}').declared, 0);
    expect(book.of('P${(d + 1) % 3}').rounds, 1);
    final back = StatsBook.decode(book.encode());
    expect(back.of('P$d').points, st.points);
    expect(StatsBook.decode('kaputt').players.isEmpty, true);
    g.dispose();
  });

  test('Export: Text und CSV mit Summen', () {
    final rows = <ExportRow>[
      ('Anna: Kreuz (gewonnen)', [48, 0, 0]),
      ('Max: Grand; verloren', [0, -96, 0]),
    ];
    final csv = exportCsv(['Anna', 'Max', 'Lena'], rows);
    expect(csv.split('\n')[0], 'Nr;Spiel;Anna;Max;Lena');
    expect(csv.contains('"Max: Grand; verloren"'), true);
    expect(csv.trim().split('\n').last, ';Summe;48;-96;0');
    final txt = exportText('Skat', ['Anna', 'Max', 'Lena'], rows);
    expect(txt.contains('Anna: 48 | Max: -96 | Lena: 0'), true);
    expect(txt.contains('2. Max: Grand; verloren'), true);
  });

  test('Online: Verbindungsabbruch, Host hält den Sitz, Gast verbindet automatisch neu', () async {
    final host = HostServer('Host');
    await host.start();
    final c = ClientController();
    expect(await c.connect('127.0.0.1', kPort, 'Gast'), true);
    await _until(() => host.clients.length == 1);
    final hc = host.startGame(botDelay: const Duration(minutes: 5), trickDelay: const Duration(minutes: 5));
    await _until(() => c.view != null);
    expect(c.view != null, true);
    c.dropConnectionForTest();
    await _until(() => hc.game.seats[1].away);
    expect(hc.game.seats[1].isBot, true);
    await _until(() => !hc.game.seats[1].away, seconds: 12);
    expect(hc.game.seats[1].away, false);
    expect(hc.game.seats[1].isBot, false);
    await _until(() => c.status == null && c.view != null);
    expect(c.status, null);
    // Aktionen gehen wieder an den richtigen Sitz.
    expect(c.view!.mySeat, 1);
    c.dispose();
    hc.dispose();
  });
}
