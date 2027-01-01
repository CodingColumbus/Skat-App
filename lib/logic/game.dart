import 'dart:math';
import 'package:flutter/foundation.dart';
import 'bot.dart';
import 'bot_config.dart';
import 'cards.dart';
import 'house_rules.dart';
import 'models.dart';
import 'rules.dart';
import 'scoring.dart';
import 'view.dart';

export 'bot_config.dart';
export 'house_rules.dart';
export 'models.dart';

/// Autoritativer Spielzustand für 3 oder 4 Sitze (bei 4 setzt der Geber aus).
/// Alle Aktionen prüfen Sitz, Phase und Regeln und geben `false` zurück, wenn sie ungültig sind.
class SkatGame extends ChangeNotifier {
  SkatGame({
    required List<SeatInfo> seats,
    Random? rng,
    this.rules = const SkatRules(),
    this.bots = const BotConfig(),
    this.botDelay = const Duration(milliseconds: 700),
    this.trickDelay = const Duration(milliseconds: 1400),
  })  : assert(seats.length == 3 || seats.length == 4),
        seats = List.of(seats),
        n = seats.length,
        _rng = rng ?? Random() {
    dealer = _rng.nextInt(n);
    totals = List.filled(n, 0);
    deal();
  }

  /// Stellt ein gespeichertes Spiel wieder her (siehe [toJson]).
  SkatGame.restore(
    Map<String, dynamic> j, {
    this.bots = const BotConfig(),
    this.botDelay = const Duration(milliseconds: 700),
    this.trickDelay = const Duration(milliseconds: 1400),
  })  : n = j['n'] as int,
        rules = SkatRules.fromJson((j['rules'] as Map).cast<String, dynamic>()),
        seats = [
          for (final x in (j['seats'] as List))
            SeatInfo((x as Map)['n'] as String, x['b'] as bool, away: x['a'] as bool? ?? false)
        ],
        _rng = Random() {
    restoreFrom(j);
  }

  final int n;
  final SkatRules rules;

  /// Stärke der Bots (änderbar, gehört nicht zum Spielstand).
  BotConfig bots;
  final List<SeatInfo> seats;
  final Random _rng;
  Duration botDelay;
  Duration trickDelay;

  late int dealer;
  late List<int> totals;
  int round = 0;

  List<List<SkatCard>> hands = [];
  List<SkatCard> skat = [];
  Phase phase = Phase.bidding;

  // Reizen
  int stage = 0;
  int caller = 0, responder = 0;
  int bid = 0;
  bool callerToAct = true;
  int? declarer;
  GameType? game;
  bool isHand = false;
  List<SkatCard> twelve = [];

  // Kontra-Kette: 0 keine, 1 Kontra, 2 Re, 3 Supra, 4 Hirsch
  int kontraLevel = 0;
  int _kontraAsked = 0;

  // Bockrunden: verbleibende Bock-Spiele und ob diese Runde eine Bockrunde ist
  int bockLeft = 0;
  bool bockRound = false;

  // Ansage (Schneider/Schwarz/Ouvert), bereits gespielte Karten, Verlauf der Runden
  Ansage ansage = Ansage.keine;
  List<SkatCard> played = [];
  List<HistoryEntry> history = [];

  // Spiel
  List<SkatCard> trick = [];
  List<int> trickSeats = [];
  int turn = 0;
  List<int> points = [];
  List<int> tricksWon = [];
  List<SkatCard> discarded = [];
  List<SkatCard> lastTrick = [];
  List<int> lastTrickSeats = [];
  int? lastTrickWinner;
  RoundResult? result;
  String message = '';

  bool _disposed = false;
  bool _botScheduled = false;
  int _gen = 0;

  /// Sitzreihenfolge der drei aktiven Spieler: Vorhand, Mittelhand, Hinterhand.
  List<int> get order => [for (var k = 1; k <= 3; k++) (dealer + k) % n];
  int get vorhand => order[0];
  int get mittelhand => order[1];
  int get hinterhand => order[2];

  /// Die beiden Gegenspieler des Alleinspielers in Spielreihenfolge.
  List<int> get opponents => [for (final s in order) if (s != declarer) s];

  int nextActive(int seat) {
    final o = order;
    return o[(o.indexOf(seat) + 1) % 3];
  }

  String name(int seat) => seats[seat].away ? '${seats[seat].name} (Bot)' : seats[seat].name;

  /// Sitz, der gerade etwas tun muss (null, wenn nichts ansteht).
  int? get actingSeat => switch (phase) {
        Phase.bidding => callerToAct ? caller : responder,
        Phase.decide18 || Phase.handDecision || Phase.discard => declarer,
        Phase.playing => turn,
        Phase.kontra => kontraLevel.isEven ? opponents[_kontraAsked] : declarer,
        _ => null,
      };

  int get nextBid {
    for (final v in bidValues()) {
      if (v > bid) return v;
    }
    return bid + 1;
  }

  // ---------- Geben ----------
  void deal() {
    _gen++;
    _botScheduled = false;
    final deck = shuffledDeck(_rng);
    dealer = (dealer + 1) % n;
    hands = List.generate(n, (_) => <SkatCard>[]);
    final o = order;
    for (var i = 0; i < 3; i++) {
      hands[o[i]] = deck.sublist(i * 10, i * 10 + 10)..sort(handCompare);
    }
    skat = deck.sublist(30, 32);
    stage = 0;
    caller = mittelhand;
    responder = vorhand;
    bid = 0;
    callerToAct = true;
    declarer = null;
    game = null;
    isHand = false;
    twelve = [];
    kontraLevel = 0;
    _kontraAsked = 0;
    ansage = Ansage.keine;
    played = [];
    bockRound = rules.bock && bockLeft > 0;
    trick = [];
    trickSeats = [];
    points = List.filled(n, 0);
    tricksWon = List.filled(n, 0);
    discarded = [];
    lastTrick = [];
    lastTrickSeats = [];
    lastTrickWinner = null;
    result = null;
    turn = vorhand;
    phase = Phase.bidding;
    round++;
    message = 'Neue Runde${bockRound ? ' (Bockrunde, zählt ×${rules.bockFactor})' : ''}. ${name(mittelhand)} beginnt mit dem Reizen.';
    _changed();
  }

  bool nextRound() {
    if (phase != Phase.roundOver && phase != Phase.allPassed) return false;
    deal();
    return true;
  }

  // ---------- Reizen ----------
  bool bidCall(int seat) {
    if (phase != Phase.bidding || !callerToAct || seat != caller) return false;
    bid = nextBid;
    callerToAct = false;
    message = '${name(caller)} sagt $bid.';
    _changed();
    return true;
  }

  bool bidHold(int seat) {
    if (phase != Phase.bidding || callerToAct || seat != responder) return false;
    callerToAct = true;
    message = '${name(responder)} hält.';
    _changed();
    return true;
  }

  bool bidPass(int seat) {
    if (phase != Phase.bidding || seat != actingSeat) return false;
    final loser = seat;
    final winner = callerToAct ? responder : caller;
    message = '${name(loser)} passt.';
    _stageEnd(winner);
    return true;
  }

  void _stageEnd(int winner) {
    if (stage == 0) {
      stage = 1;
      caller = hinterhand;
      responder = winner;
      callerToAct = true;
      _changed();
      return;
    }
    declarer = winner;
    if (bid == 0) {
      phase = Phase.decide18;
      message = '${name(winner)} muss spielen oder einwerfen.';
    } else {
      phase = Phase.handDecision;
      message = '${name(winner)} spielt (Gebot $bid).';
    }
    _changed();
  }

  bool decide18(int seat, bool play) {
    if (phase != Phase.decide18 || seat != declarer) return false;
    if (!play) {
      if (!rules.ramsch && !rules.einwerfen) return false; // Einwerfen nicht erlaubt
      if (rules.ramsch) {
        _startRamsch();
        return true;
      }
      phase = Phase.allPassed;
      message = 'Alle haben gepasst – neu geben.';
    } else {
      bid = 18;
      phase = Phase.handDecision;
      message = '${name(seat)} spielt (Gebot 18).';
    }
    _changed();
    return true;
  }

  // ---------- Skat / Spielwahl ----------
  bool pickUpSkat(int seat) {
    if (phase != Phase.handDecision || seat != declarer) return false;
    hands[seat] = [...hands[seat], ...skat]..sort(handCompare);
    twelve = List.of(hands[seat]);
    isHand = false;
    phase = Phase.discard;
    message = '${name(seat)} nimmt den Skat auf.';
    _changed();
    return true;
  }

  /// Ob die Ansage zum Spiel passt: Schneider/Schwarz nur bei Hand (nicht Null),
  /// Ouvert nur bei Hand, Null Ouvert auch nach dem Drücken.
  bool _validAnsage(GameType g, bool hand, Ansage a) {
    if (g.isRamsch) return false;
    return switch (a) {
      Ansage.keine => true,
      Ansage.schneider || Ansage.schwarz => rules.ansagen && hand && !g.isNull,
      Ansage.ouvert => rules.ouvert && (hand || g.isNull),
    };
  }

  bool playHand(int seat, GameType g, {Ansage ansage = Ansage.keine}) {
    if (phase != Phase.handDecision || seat != declarer) return false;
    if (!_validAnsage(g, true, ansage)) return false;
    this.ansage = ansage;
    isHand = true;
    twelve = List.of(hands[seat]);
    _startPlay(g);
    return true;
  }

  bool discardAndPlay(int seat, List<SkatCard> two, GameType g, {Ansage ansage = Ansage.keine}) {
    if (phase != Phase.discard || seat != declarer) return false;
    if (!_validAnsage(g, false, ansage)) return false;
    this.ansage = ansage;
    if (two.length != 2 || two[0] == two[1]) return false;
    if (!two.every(hands[seat].contains)) return false;
    discarded = List.of(two);
    hands[seat] = hands[seat].where((c) => !two.contains(c)).toList();
    _startPlay(g);
    return true;
  }

  void _startPlay(GameType g) {
    game = g;
    for (final h in hands) {
      h.sort(handCompare);
    }
    kontraLevel = 0;
    _kontraAsked = 0;
    if (rules.kontraOn) {
      phase = Phase.kontra;
      message = '${_playText()}. Kontra?';
      _changed();
    } else {
      _beginTricks('${_playText()}.');
    }
  }

  void _beginTricks(String msg) {
    phase = Phase.playing;
    turn = vorhand;
    trick = [];
    trickSeats = [];
    message = msg;
    _changed();
  }

  /// Alle haben gepasst und Ramsch ist an: Jeder spielt für sich, der Skat bleibt liegen.
  void _startRamsch() {
    declarer = null;
    game = const GameType.ramsch();
    isHand = false;
    twelve = [];
    discarded = [];
    kontraLevel = 0;
    for (final h in hands) {
      h.sort(handCompare);
    }
    _beginTricks('Ramsch! Wer die meisten Augen sammelt, verliert.');
  }

  // ---------- Kontra / Re ----------
  /// Der Sitz, der gerade erhöhen darf, sagt Kontra (bzw. Re, Supra, Hirsch).
  bool kontraCall(int seat) {
    if (phase != Phase.kontra || seat != actingSeat) return false;
    kontraLevel++;
    _kontraAsked = 0;
    final text = '${name(seat)} sagt ${kontraName(kontraLevel)}!';
    if (kontraLevel >= rules.kontraMax) {
      _beginTricks('$text Das Spiel zählt ×${1 << kontraLevel}.');
    } else {
      message = text;
      _changed();
    }
    return true;
  }

  /// Der Sitz, der gerade erhöhen darf, verzichtet.
  bool kontraPass(int seat) {
    if (phase != Phase.kontra || seat != actingSeat) return false;
    final opponentsTurn = kontraLevel.isEven;
    if (opponentsTurn && ++_kontraAsked < 2) {
      message = '${name(seat)} sagt nichts.';
      _changed();
      return true;
    }
    _endKontra();
    return true;
  }

  String _playText() {
    final a = switch (ansage) {
      Ansage.keine => '',
      Ansage.schneider => ', Schneider angesagt',
      Ansage.schwarz => ', Schwarz angesagt',
      Ansage.ouvert => ' Ouvert',
    };
    return '${name(declarer!)} spielt ${game!.label}${isHand ? ' Hand' : ''}$a';
  }

  void _endKontra() {
    final base = _playText();
    _beginTricks(kontraLevel == 0 ? '$base.' : '$base – ${kontraName(kontraLevel)}, ×${1 << kontraLevel}.');
  }

  // ---------- Stichspiel ----------
  List<SkatCard> legalFor(int seat) =>
      phase == Phase.playing && seat == turn ? legalMoves(hands[seat], trick, game!) : const [];

  bool playCard(int seat, SkatCard c) {
    if (phase != Phase.playing || seat != turn) return false;
    if (!hands[seat].contains(c)) return false;
    if (!legalMoves(hands[seat], trick, game!).contains(c)) return false;
    hands[seat].remove(c);
    trick.add(c);
    trickSeats.add(seat);
    if (trick.length == 3) {
      final w = trickSeats[trickWinnerIndex(trick, game!)];
      lastTrick = List.of(trick);
      lastTrickSeats = List.of(trickSeats);
      lastTrickWinner = w;
      points[w] += pointsOf(trick);
      tricksWon[w]++;
      phase = Phase.trickDone;
      message = '${name(w)} sticht.';
      turn = w;
    } else {
      turn = nextActive(seat);
    }
    _changed();
    return true;
  }

  void collectTrick() {
    if (phase != Phase.trickDone) return;
    played.addAll(trick);
    trick = [];
    trickSeats = [];
    if (order.every((s) => hands[s].isEmpty)) {
      _finishRound();
    } else {
      phase = Phase.playing;
    }
    _changed();
  }

  void _finishRound() {
    if (game!.isRamsch) {
      _finishRamsch();
      return;
    }
    final d = declarer!;
    final g = game!;
    final dPoints = points[d] + (isHand ? pointsOf(skat) : pointsOf(discarded));
    final dTricks = tricksWon[d];
    bool won;
    var schneider = false, schwarz = false;
    final schneiderAn = !g.isNull && ansage != Ansage.keine;
    final schwarzAn = !g.isNull && (ansage == Ansage.schwarz || ansage == Ansage.ouvert);
    if (g.isNull) {
      won = dTricks == 0;
    } else {
      won = dPoints >= 61;
      // Angesagtes Schneider/Schwarz muss auch erreicht werden (Ouvert = Schwarz).
      if (schneiderAn && dPoints < 90) won = false;
      if (schwarzAn && dTricks < 10) won = false;
      schneider = won ? dPoints >= 90 : dPoints <= 30;
      schwarz = won ? dTricks == 10 : dTricks == 0;
    }
    final (_, sp) = g.isNull ? (true, 0) : spitzen(twelve, g);
    final input = ScoreInput(
      game: g,
      spitzen: sp,
      hand: isHand,
      schneider: schneider,
      schwarz: schwarz,
      won: won,
      bid: bid,
      kontra: kontraLevel,
      bock: bockRound,
      bockFactor: rules.bockFactor,
      lossFactor: rules.lossFor(g.isNull),
      schneiderAnsage: schneiderAn,
      schwarzAnsage: schwarzAn,
      ouvert: ansage == Ansage.ouvert,
    );
    final score = scoreFor(input);
    final deltas = rules.seeger
        ? seegerDeltas(declarer: d, score: score, opponents: opponents, base: rules.seegerBase, opp: rules.seegerOpp)
        : {d: score};
    for (final e in deltas.entries) {
      totals[e.key] += e.value;
    }
    final newBock = _bockAfterRound(
      lost: score < 0,
      kontra: kontraLevel > 0,
      ramschSpecial: false,
    );
    result = RoundResult(
      declarer: d,
      game: g,
      won: score > 0,
      declarerPoints: dPoints,
      score: score,
      gameValue: gameValue(input),
      schneider: schneider,
      schwarz: schwarz,
      hand: isHand,
      kontra: kontraLevel,
      bock: bockRound,
      newBock: newBock,
      ansage: ansage.index,
    );
    _addHistory(
      '${name(d)}: ${g.label}${isHand ? ' Hand' : ''}'
      '${ansage == Ansage.keine ? '' : ' ${ansage.name}'}'
      '${kontraLevel > 0 ? ' ${kontraName(kontraLevel)}' : ''}'
      '${bockRound ? ' Bock' : ''} (${score > 0 ? 'gewonnen' : 'verloren'})',
      deltas,
    );
    phase = Phase.roundOver;
    message = score > 0 ? '${name(d)} gewinnt!' : '${name(d)} verliert.';
  }

  /// Ramsch: Der Skat zählt für den letzten Stich. Wer die meisten Augen hat, verliert.
  void _finishRamsch() {
    final active = order;
    final last = lastTrickWinner;
    if (last != null) points[last] += pointsOf(skat);
    final augen = {for (final s in active) s: points[s]};
    final marsch = [for (final s in active) if (tricksWon[s] == 10) s];
    final jungfrau = marsch.isEmpty && active.any((s) => tricksWon[s] == 0);
    final out = ramschScore(
      augen: augen,
      durchmarsch: marsch.isEmpty ? null : marsch.first,
      jungfrau: jungfrau,
      bock: bockRound,
      bockFactor: rules.bockFactor,
      fixed: rules.ramschFixed,
      penalty: rules.ramschPenalty,
      jungfrauDouble: rules.ramschJungfrau,
    );
    for (final e in out.deltas.entries) {
      totals[e.key] += e.value;
    }
    final newBock = _bockAfterRound(
      lost: false,
      kontra: false,
      ramschSpecial: out.durchmarsch != null || out.jungfrau,
    );
    result = RoundResult(
      declarer: -1,
      game: const GameType.ramsch(),
      won: false,
      declarerPoints: 0,
      score: 0,
      gameValue: 0,
      schneider: false,
      schwarz: false,
      hand: false,
      bock: bockRound,
      newBock: newBock,
      ramschAugen: augen,
      ramschDeltas: out.deltas,
      durchmarsch: out.durchmarsch,
      jungfrau: out.jungfrau,
    );
    _addHistory(
      out.durchmarsch != null
          ? 'Ramsch: Durchmarsch ${name(out.durchmarsch!)}${bockRound ? ' Bock' : ''}'
          : 'Ramsch: ${out.losers.map(name).join(' + ')}${bockRound ? ' Bock' : ''}',
      out.deltas,
    );
    phase = Phase.roundOver;
    if (out.durchmarsch != null) {
      message = '${name(out.durchmarsch!)} macht einen Durchmarsch!';
    } else {
      message = '${out.losers.map(name).join(' und ')} verliert${out.losers.length > 1 ? 'en' : ''} den Ramsch.';
    }
  }

  /// Spielende erreicht (Zielpunkte oder Rundenzahl laut Regeln).
  bool get isGameOver =>
      (rules.maxRounds > 0 && history.length >= rules.maxRounds) ||
      (rules.targetScore > 0 && totals.any((t) => t >= rules.targetScore));

  void _addHistory(String desc, Map<int, int> deltas) {
    final l = List.filled(n, 0);
    for (final e in deltas.entries) {
      l[e.key] = e.value;
    }
    history.add(HistoryEntry(round, desc, l));
  }

  /// Bockrunden mitführen. Gibt zurück, wie viele Bock-Spiele neu dazukamen.
  int _bockAfterRound({required bool lost, required bool kontra, required bool ramschSpecial}) {
    if (!rules.bock) return 0;
    if (bockRound && bockLeft > 0) bockLeft--;
    final trigger = (rules.bockOnLost && lost) || (rules.bockOnKontra && kontra) || (rules.bockOnRamsch && ramschSpecial);
    if (!trigger) return 0;
    if (bockRound && !rules.bockStack) return 0;
    bockLeft += rules.bockLength;
    return rules.bockLength;
  }

  // ---------- Ansicht ----------
  GameView viewFor(int seat) {
    final d = declarer;
    var augen = 0;
    if (game != null && game!.isRamsch) {
      augen = points[seat];
    } else if (d != null && game != null) {
      if (seat == d) {
        augen = points[d] + (isHand ? 0 : pointsOf(discarded));
      } else {
        for (final s in order) {
          if (s != d) augen += points[s];
        }
      }
    }
    final over = phase == Phase.roundOver;
    return GameView(
      n: n,
      names: [for (var i = 0; i < seats.length; i++) name(i)],
      isBot: [for (final s in seats) s.isBot],
      mySeat: seat,
      dealer: dealer,
      phase: phase,
      actingSeat: actingSeat,
      callerToAct: callerToAct,
      caller: caller,
      responder: responder,
      bid: bid,
      nextBid: nextBid,
      declarer: declarer,
      game: game,
      isHand: isHand,
      myHand: List.of(hands[seat]),
      handSizes: [for (final h in hands) h.length],
      legal: legalFor(seat),
      trick: List.of(trick),
      trickSeats: List.of(trickSeats),
      turn: turn,
      tricksWon: List.of(tricksWon),
      totals: List.of(totals),
      message: message,
      result: result,
      lastTrick: List.of(lastTrick),
      lastTrickSeats: List.of(lastTrickSeats),
      lastTrickWinner: lastTrickWinner,
      revealedSkat: over ? (isHand || (game?.isRamsch ?? false) ? List.of(skat) : List.of(discarded)) : const [],
      myAugen: augen,
      round: round,
      kontra: kontraLevel,
      bock: bockRound,
      bockLeft: bockLeft,
      ramschOn: rules.ramsch,
      ansage: ansage.index,
      openHand: ansage == Ansage.ouvert && declarer != null && (phase == Phase.playing || phase == Phase.trickDone)
          ? List.of(hands[declarer!])
          : const [],
      history: List.of(history),
      ramschFixed: rules.ramschFixed,
      bockFactor: rules.bockFactor,
      ansagenOn: rules.ansagen,
      ouvertOn: rules.ouvert,
      einwerfenOn: rules.einwerfen,
      gameOver: isGameOver,
    );
  }

  // ---------- Bots ----------
  void _changed() {
    if (_disposed) return;
    notifyListeners();
    _scheduleBot();
  }

  bool get _botToAct {
    if (phase == Phase.trickDone) return true;
    final a = actingSeat;
    return a != null && seats[a].isBot;
  }

  void _scheduleBot() {
    if (_botScheduled || !_botToAct) return;
    _botScheduled = true;
    final gen = _gen;
    final delay = phase == Phase.trickDone ? trickDelay : botDelay;
    Future.delayed(delay, () {
      _botScheduled = false;
      if (_disposed || gen != _gen) return;
      _botStep();
      // Falls der Schritt nichts geändert hat, nicht endlos neu planen.
    });
  }

  void _botStep() {
    if (phase == Phase.trickDone) {
      collectTrick();
      return;
    }
    final a = actingSeat;
    if (a == null || !seats[a].isBot) return;
    switch (phase) {
      case Phase.bidding:
        final limit = maxBid(hands[a], risk: bots.risk);
        if (callerToAct) {
          nextBid <= limit ? bidCall(a) : bidPass(a);
        } else {
          bid <= limit ? bidHold(a) : bidPass(a);
        }
      case Phase.decide18:
        decide18(a, (!rules.ramsch && !rules.einwerfen) || bestGame(hands[a]) != null || _rng.nextBool());
      case Phase.kontra:
        final up = botKontra(hand: hands[a], game: game!, asDeclarer: a == declarer, level: kontraLevel, risk: bots.risk);
        up ? kontraCall(a) : kontraPass(a);
      case Phase.handDecision:
        final choice = bestGame(hands[a]);
        if (choice != null && choice.value >= bid && choice.value >= 48 - 6 * bots.risk && !choice.game.isNull) {
          playHand(a, choice.game, ansage: rules.ansagen ? botAnsage(hands[a], choice.game, risk: bots.risk) : Ansage.keine);
        } else {
          pickUpSkat(a);
        }
      case Phase.discard:
        final choice = bestGame(hands[a]) ?? GameChoice(_fallbackGame(hands[a]), 0);
        final two = chooseDiscard(hands[a], choice.game);
        final remaining = hands[a].where((c) => !two.contains(c)).toList();
        final g = bestGame(remaining)?.game ?? choice.game;
        discardAndPlay(a, two, g);
      case Phase.playing:
        final c = botPlay(
          hand: hands[a],
          trick: trick,
          seatsInTrick: trickSeats,
          seat: a,
          declarer: declarer ?? -1,
          game: game!,
          played: bots.countCards ? [...played, if (a == declarer) ...discarded] : const [],
          mistake: bots.mistake,
          rng: _rng,
        );
        playCard(a, c);
      default:
        break;
    }
  }

  GameType _fallbackGame(List<SkatCard> h) {
    final counts = {for (final s in Suit.values) s: h.where((c) => c.suit == s && !c.isJack).length};
    final best = counts.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    return GameType.suit(best);
  }

  /// Ein Mensch ist weg (Verbindung verloren): Ein Bot spielt vorübergehend für ihn.
  void replaceWithBot(int seat) {
    seats[seat].isBot = true;
    seats[seat].away = true;
    _changed();
  }

  /// Der Mensch ist wieder da und übernimmt seinen Sitz.
  void restoreHuman(int seat) {
    seats[seat].isBot = false;
    seats[seat].away = false;
    _gen++; // geplante Bot-Züge verwerfen
    _botScheduled = false;
    _changed();
  }

  void resetTotals() {
    totals = List.filled(n, 0);
    bockLeft = 0;
    _changed();
  }

  // ---------- Speichern / Wiederherstellen ----------
  Map<String, dynamic> toJson() => {
        'n': n,
        'rules': rules.toJson(),
        'seats': [for (final x in seats) {'n': x.name, 'b': x.isBot, 'a': x.away}],
        'dealer': dealer,
        'totals': totals,
        'round': round,
        'hands': [for (final h in hands) cardsToJson(h)],
        'skat': cardsToJson(skat),
        'phase': phase.index,
        'stage': stage,
        'caller': caller,
        'resp': responder,
        'bid': bid,
        'cta': callerToAct,
        'decl': declarer,
        'game': game == null ? null : gameTypeToJson(game!),
        'hand': isHand,
        'twelve': cardsToJson(twelve),
        'kl': kontraLevel,
        'ka': _kontraAsked,
        'bl': bockLeft,
        'br': bockRound,
        'an': ansage.index,
        'trick': cardsToJson(trick),
        'ts': trickSeats,
        'turn': turn,
        'points': points,
        'tw': tricksWon,
        'disc': cardsToJson(discarded),
        'lt': cardsToJson(lastTrick),
        'lts': lastTrickSeats,
        'ltw': lastTrickWinner,
        'res': result?.toJson(),
        'msg': message,
        'played': cardsToJson(played),
        'hist': [for (final h in history) h.toJson()],
      };

  /// Setzt den kompletten Zustand aus [toJson] (auch für „Rückgängig“ im laufenden Spiel).
  void restoreFrom(Map<String, dynamic> j) {
    List<int> ints(dynamic l) => (l as List).cast<int>();
    final sj = j['seats'] as List;
    for (var i = 0; i < seats.length && i < sj.length; i++) {
      seats[i]
        ..name = (sj[i] as Map)['n'] as String
        ..isBot = sj[i]['b'] as bool
        ..away = sj[i]['a'] as bool? ?? false;
    }
    dealer = j['dealer'] as int;
    totals = ints(j['totals']);
    round = j['round'] as int;
    hands = [for (final h in (j['hands'] as List)) cardsFromJson(h)];
    skat = cardsFromJson(j['skat']);
    phase = Phase.values[j['phase'] as int];
    stage = j['stage'] as int;
    caller = j['caller'] as int;
    responder = j['resp'] as int;
    bid = j['bid'] as int;
    callerToAct = j['cta'] as bool;
    declarer = j['decl'] as int?;
    game = j['game'] == null ? null : gameTypeFromJson((j['game'] as Map).cast<String, dynamic>());
    isHand = j['hand'] as bool;
    twelve = cardsFromJson(j['twelve']);
    kontraLevel = j['kl'] as int;
    _kontraAsked = j['ka'] as int;
    bockLeft = j['bl'] as int;
    bockRound = j['br'] as bool;
    ansage = Ansage.values[j['an'] as int];
    trick = cardsFromJson(j['trick']);
    trickSeats = ints(j['ts']);
    turn = j['turn'] as int;
    points = ints(j['points']);
    tricksWon = ints(j['tw']);
    discarded = cardsFromJson(j['disc']);
    lastTrick = cardsFromJson(j['lt']);
    lastTrickSeats = ints(j['lts']);
    lastTrickWinner = j['ltw'] as int?;
    result = j['res'] == null ? null : RoundResult.fromJson((j['res'] as Map).cast<String, dynamic>());
    message = j['msg'] as String;
    played = cardsFromJson(j['played']);
    history = [for (final h in (j['hist'] as List)) HistoryEntry.fromJson((h as Map).cast<String, dynamic>())];
    _gen++; // geplante Bot-Züge des alten Zustands verwerfen
    _botScheduled = false;
    _changed();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
