import 'package:flutter/material.dart';
import '../logic/stats.dart';
import '../state/storage.dart';

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});
  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  StatsBook? book;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final b = await StatsStore.load();
    if (mounted) setState(() => book = b);
  }

  Widget _row(String a, String b) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [Expanded(child: Text(a)), Text(b, style: const TextStyle(fontWeight: FontWeight.w600))]),
      );

  @override
  Widget build(BuildContext context) {
    final b = book;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Statistik'),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: 'Statistik löschen',
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Statistik löschen?'),
                  content: const Text('Alle Zahlen aller Spieler auf diesem Gerät werden gelöscht.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Löschen')),
                  ],
                ),
              );
              if (ok == true) {
                await StatsStore.reset();
                _load();
              }
            },
          ),
        ],
      ),
      body: b == null
          ? const Center(child: CircularProgressIndicator())
          : b.players.isEmpty
              ? const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('Noch keine Runden gespielt. Die Statistik füllt sich, sobald eine Runde zu Ende ist.', textAlign: TextAlign.center)))
              : ListView(padding: const EdgeInsets.all(12), children: [
                  for (final e in b.players.entries)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(e.key, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 6),
                          _row('Gespielte Runden', '${e.value.rounds}'),
                          _row('Punkte gesamt', '${e.value.points}'),
                          _row('Als Alleinspieler', '${e.value.declared}'),
                          _row('Gewonnen / Verloren', '${e.value.won} / ${e.value.lost}'),
                          _row('Gewinnquote', e.value.declared == 0 ? '–' : '${(e.value.winRate * 100).round()} %'),
                          _row('Bestes / schlechtestes Spiel', '${e.value.bestRound} / ${e.value.worstRound}'),
                          if (e.value.ramschRounds > 0) ...[
                            _row('Ramsch gespielt / verloren', '${e.value.ramschRounds} / ${e.value.ramschLost}'),
                            if (e.value.durchmarsch > 0) _row('Durchmärsche', '${e.value.durchmarsch}'),
                          ],
                          if (e.value.played.isNotEmpty) ...[
                            const Divider(),
                            const Text('Nach Spielart (gewonnen / gespielt)', style: TextStyle(fontSize: 12)),
                            for (final g in e.value.played.entries) _row(g.key, '${e.value.wonBy[g.key] ?? 0} / ${g.value}'),
                          ],
                        ]),
                      ),
                    ),
                ]),
    );
  }
}
