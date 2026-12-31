import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../logic/cards.dart';
import '../logic/game.dart';
import '../logic/models.dart';
import '../logic/rules.dart';
import '../logic/view.dart';
import '../state/storage.dart';

Ansage _an(Map<String, dynamic> a) => Ansage.values[((a['an'] as int?) ?? 0).clamp(0, Ansage.values.length - 1)];

/// Wendet eine Aktion (vom lokalen Spieler oder über das Netzwerk) auf die Engine an.
bool applyAction(SkatGame g, int seat, Map<String, dynamic> a) {
  try {
    switch (a['a']) {
      case 'bidCall':
        return g.bidCall(seat);
      case 'bidHold':
        return g.bidHold(seat);
      case 'bidPass':
        return g.bidPass(seat);
      case 'decide18':
        return g.decide18(seat, a['play'] as bool);
      case 'kontra':
        return g.kontraCall(seat);
      case 'kontraPass':
        return g.kontraPass(seat);
      case 'pickUp':
        return g.pickUpSkat(seat);
      case 'playHand':
        return g.playHand(seat, gameTypeFromJson(a['g'] as Map<String, dynamic>), ansage: _an(a));
      case 'discard':
        return g.discardAndPlay(seat, cardsFromJson(a['c']), gameTypeFromJson(a['g'] as Map<String, dynamic>), ansage: _an(a));
      case 'play':
        return g.playCard(seat, cardFromInt(a['c'] as int));
      case 'next':
        return g.nextRound();
    }
  } catch (_) {}
  return false;
}

/// Schnittstelle, über die die Oberfläche das Spiel bedient – lokal, als Host oder als Client.
abstract class GameController extends ChangeNotifier {
  GameView? get view;
  /// Pass-and-Play: Sitz, an den das Gerät übergeben werden soll (Hand bleibt bis dahin verdeckt).
  int? get handoffSeat => null;
  void confirmHandoff() {}
  bool get isOnline => false;
  bool get canResetTotals => true;
  String? get status => null;

  /// Zug zurücknehmen (nur Einzelspieler gegen Bots).
  bool get canUndo => false;
  void undo() {}

  void send(Map<String, dynamic> action);

  void bidCall() => send({'a': 'bidCall'});
  void bidHold() => send({'a': 'bidHold'});
  void bidPass() => send({'a': 'bidPass'});
  void decide18(bool play) => send({'a': 'decide18', 'play': play});
  void kontra() => send({'a': 'kontra'});
  void kontraPass() => send({'a': 'kontraPass'});
  void pickUp() => send({'a': 'pickUp'});
  void playHand(GameType g, {Ansage ansage = Ansage.keine}) => send({'a': 'playHand', 'g': gameTypeToJson(g), 'an': ansage.index});
  void discard(List<SkatCard> two, GameType g, {Ansage ansage = Ansage.keine}) =>
      send({'a': 'discard', 'c': cardsToJson(two), 'g': gameTypeToJson(g), 'an': ansage.index});
  void playCard(SkatCard c) => send({'a': 'play', 'c': cardToInt(c)});
  void nextRound() => send({'a': 'next'});
  void resetTotals() {}
}

/// Ein Gerät, eine oder mehrere Personen (Pass-and-Play), Rest Bots.
class LocalController extends GameController {
  LocalController(this.game, {this.fixedSeat, this.persist = false, this.statSeats}) {
    _counted = game.phase == Phase.roundOver ? game.round : -1;
    final humans = this.humans;
    viewSeat = fixedSeat ?? (humans.isEmpty ? 0 : humans.first);
    game.addListener(_onGame);
    _onGame();
  }

  final SkatGame game;
  final int? fixedSeat;

  /// Lokales Spiel: Stand laufend speichern.
  final bool persist;

  /// Sitze, für die Statistik geführt wird (null = alle Menschen).
  final Set<int>? statSeats;
  final List<String> _undo = [];
  int _counted = -1;
  late int viewSeat;
  int? _handoff;

  List<int> get humans => [for (var i = 0; i < game.n; i++) if (!game.seats[i].isBot) i];

  @override
  int? get handoffSeat => _handoff;

  @override
  GameView get view => game.viewFor(viewSeat);

  bool get _solo => fixedSeat == null && humans.length == 1;

  @override
  bool get canUndo => _solo && _undo.isNotEmpty;

  @override
  void undo() {
    if (!canUndo || _handoff != null) return;
    game.restoreFrom(jsonDecode(_undo.removeLast()) as Map<String, dynamic>);
  }

  void _onGame() {
    if (game.phase == Phase.roundOver && _counted != game.round) {
      _counted = game.round;
      StatsStore.record(game, statSeats ?? [for (final i in humans) if (!game.seats[i].away) i]);
    }
    if (persist) SavedGame.save(game);
    final a = game.actingSeat;
    if (fixedSeat == null && humans.length > 1 && a != null && !game.seats[a].isBot && a != viewSeat) {
      _handoff = a;
    }
    notifyListeners();
  }

  @override
  void confirmHandoff() {
    if (_handoff == null) return;
    viewSeat = _handoff!;
    _handoff = null;
    notifyListeners();
  }

  @override
  void send(Map<String, dynamic> action) {
    if (_handoff != null) return;
    final snap = _solo ? jsonEncode(game.toJson()) : null;
    final ok = applyAction(game, viewSeat, action);
    if (snap != null && ok) {
      if (action['a'] == 'next') {
        _undo.clear();
      } else {
        _undo.add(snap);
        if (_undo.length > 60) _undo.removeAt(0);
      }
      notifyListeners();
    }
  }

  @override
  void resetTotals() => game.resetTotals();

  @override
  void dispose() {
    game.removeListener(_onGame);
    game.dispose();
    super.dispose();
  }
}
