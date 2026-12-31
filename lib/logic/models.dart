import 'cards.dart';
import 'rules.dart';

enum Phase { bidding, decide18, handDecision, discard, playing, trickDone, roundOver, allPassed, kontra }

/// Ansage des Alleinspielers bei Handspielen (Null Ouvert auch ohne Hand).
enum Ansage { keine, schneider, schwarz, ouvert }

class SeatInfo {
  String name;
  bool isBot;

  /// Ein Mensch ist weg (Verbindung verloren), ein Bot spielt vorübergehend für ihn.
  bool away;
  SeatInfo(this.name, this.isBot, {this.away = false});
}

/// Eintrag im Verlauf der Runden.
class HistoryEntry {
  final int round;
  final String desc;
  final List<int> deltas;
  const HistoryEntry(this.round, this.desc, this.deltas);
  Map<String, dynamic> toJson() => {'r': round, 'd': desc, 'p': deltas};
  factory HistoryEntry.fromJson(Map<String, dynamic> j) =>
      HistoryEntry(j['r'] as int, j['d'] as String, (j['p'] as List).cast<int>());
}

int cardToInt(SkatCard c) => c.suit.index * 8 + c.rank.index;
SkatCard cardFromInt(int v) => SkatCard(Suit.values[v ~/ 8], Rank.values[v % 8]);
List<int> cardsToJson(Iterable<SkatCard> l) => [for (final c in l) cardToInt(c)];
List<SkatCard> cardsFromJson(dynamic l) => [for (final v in (l as List)) cardFromInt(v as int)];

Map<String, dynamic> gameTypeToJson(GameType g) => {'k': g.kind.index, 't': g.trump?.index ?? -1};
GameType gameTypeFromJson(Map<String, dynamic> j) {
  final k = GameKind.values[j['k'] as int];
  return switch (k) {
    GameKind.suit => GameType.suit(Suit.values[j['t'] as int]),
    GameKind.grand => const GameType.grand(),
    GameKind.nullGame => const GameType.nullGame(),
    GameKind.ramsch => const GameType.ramsch(),
  };
}

class RoundResult {
  /// Alleinspieler; bei Ramsch -1.
  final int declarer;
  final GameType game;
  final bool won;
  final int declarerPoints;
  final int score;
  final int gameValue;
  final bool schneider, schwarz, hand;

  /// Stufe der Kontra-Kette (0 keine, 1 Kontra, 2 Re, 3 Supra, 4 Hirsch).
  final int kontra;

  /// Die Runde war eine Bockrunde (Wertung doppelt).
  final bool bock;

  /// So viele Bock-Spiele sind durch diese Runde neu dazugekommen.
  final int newBock;

  /// Nur Ramsch: Augen und Punkte je Sitz.
  final Map<int, int>? ramschAugen;
  final Map<int, int>? ramschDeltas;
  final int? durchmarsch;
  final bool jungfrau;

  /// Ansage des Alleinspielers (Index in [Ansage]).
  final int ansage;

  const RoundResult({
    required this.declarer,
    required this.game,
    required this.won,
    required this.declarerPoints,
    required this.score,
    required this.gameValue,
    required this.schneider,
    required this.schwarz,
    required this.hand,
    this.kontra = 0,
    this.bock = false,
    this.newBock = 0,
    this.ramschAugen,
    this.ramschDeltas,
    this.durchmarsch,
    this.jungfrau = false,
    this.ansage = 0,
  });

  bool get isRamsch => game.isRamsch;

  static Map<String, int>? _mapOut(Map<int, int>? m) => m == null ? null : {for (final e in m.entries) '${e.key}': e.value};
  static Map<int, int>? _mapIn(dynamic m) =>
      m == null ? null : {for (final e in (m as Map).entries) int.parse(e.key as String): e.value as int};

  Map<String, dynamic> toJson() => {
        'd': declarer,
        'g': gameTypeToJson(game),
        'w': won,
        'p': declarerPoints,
        's': score,
        'v': gameValue,
        'sn': schneider,
        'sw': schwarz,
        'h': hand,
        'ko': kontra,
        'bk': bock,
        'nb': newBock,
        'ra': _mapOut(ramschAugen),
        'rd': _mapOut(ramschDeltas),
        'dm': durchmarsch,
        'jf': jungfrau,
        'an': ansage,
      };

  factory RoundResult.fromJson(Map<String, dynamic> j) => RoundResult(
        declarer: j['d'] as int,
        game: gameTypeFromJson(j['g'] as Map<String, dynamic>),
        won: j['w'] as bool,
        declarerPoints: j['p'] as int,
        score: j['s'] as int,
        gameValue: j['v'] as int,
        schneider: j['sn'] as bool,
        schwarz: j['sw'] as bool,
        hand: j['h'] as bool,
        kontra: j['ko'] as int? ?? 0,
        bock: j['bk'] as bool? ?? false,
        newBock: j['nb'] as int? ?? 0,
        ramschAugen: _mapIn(j['ra']),
        ramschDeltas: _mapIn(j['rd']),
        durchmarsch: j['dm'] as int?,
        jungfrau: j['jf'] as bool? ?? false,
        ansage: j['an'] as int? ?? 0,
      );
}
