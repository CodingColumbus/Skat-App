import 'package:flutter/material.dart';
import '../logic/house_rules.dart';
import '../state/settings.dart';

/// Menü zum Einstellen und Anpassen der Spielregeln (mit Vorlagen).
class RulesMenuScreen extends StatelessWidget {
  const RulesMenuScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = SettingsScope.of(context);
    final r = s.rules;
    void set(SkatRules n) => s.update(() => s.rules = n);

    Widget section(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
          child: Text(t, style: TextStyle(fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary)),
        );

    Widget stepper(String title, int value, int min, int max, ValueChanged<int> onChanged, {String? subtitle}) => ListTile(
          title: Text(title),
          subtitle: subtitle == null ? null : Text(subtitle),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(onPressed: value > min ? () => onChanged(value - 1) : null, icon: const Icon(Icons.remove_circle_outline)),
            SizedBox(width: 32, child: Text('$value', textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
            IconButton(onPressed: value < max ? () => onChanged(value + 1) : null, icon: const Icon(Icons.add_circle_outline)),
          ]),
        );

    Widget check(String t, bool v, ValueChanged<bool> f, {String? sub}) => CheckboxListTile(
          dense: true,
          contentPadding: const EdgeInsets.only(left: 32, right: 16),
          title: Text(t),
          subtitle: sub == null ? null : Text(sub),
          value: v,
          onChanged: (x) => f(x ?? false),
        );

    final presets = <String, SkatRules>{
      'Klassisch': const SkatRules(),
      'Hausregeln': SkatRules.hausregeln,
      ...s.presets,
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Regeln einstellen')),
      body: ListView(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Card(
            child: ListTile(
              leading: const Icon(Icons.rule),
              title: const Text('Aktuell'),
              subtitle: Text(r.summary),
            ),
          ),
        ),
        section('Vorlagen'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(spacing: 8, runSpacing: 4, children: [
            for (final e in presets.entries)
              GestureDetector(
                onLongPress: s.presets.containsKey(e.key)
                    ? () async {
                        final del = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: Text('Vorlage „${e.key}“ löschen?'),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
                              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Löschen')),
                            ],
                          ),
                        );
                        if (del == true) s.update(() => s.presets.remove(e.key));
                      }
                    : null,
                child: ChoiceChip(label: Text(e.key), selected: r == e.value, onSelected: (_) => set(e.value)),
              ),
          ]),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Text('Hausregeln: Ramsch fest −23, Kontra/Re, Kontra löst drei Bockspiele aus. Eigene Vorlagen lange drücken zum Löschen.', style: TextStyle(fontSize: 12)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.save_alt),
              label: const Text('Aktuelle Regeln als Vorlage speichern'),
              onPressed: () async {
                final c = TextEditingController();
                final name = await showDialog<String>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Name der Vorlage'),
                    content: TextField(controller: c, maxLength: 20, autofocus: true),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Abbrechen')),
                      FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Speichern')),
                    ],
                  ),
                );
                if (name != null && name.isNotEmpty && name != 'Klassisch' && name != 'Hausregeln') {
                  s.update(() => s.presets[name] = s.rules);
                }
              },
            ),
          ),
        ),
        section('Ramsch'),
        SwitchListTile(
          title: const Text('Ramsch spielen'),
          subtitle: const Text('Passen alle, spielt jeder für sich (statt neu zu geben)'),
          value: r.ramsch,
          onChanged: (v) => set(r.copyWith(ramsch: v)),
        ),
        if (r.ramsch) ...[
          ListTile(
            title: const Text('Wertung'),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: true, label: Text('Fest −${r.ramschPenalty}')),
                  const ButtonSegment(value: false, label: Text('Augen')),
                ],
                selected: {r.ramschFixed},
                onSelectionChanged: (v) => set(r.copyWith(ramschFixed: v.first)),
              ),
            ),
          ),
          if (r.ramschFixed)
            stepper('Fester Wert', r.ramschPenalty, 1, 99, (v) => set(r.copyWith(ramschPenalty: v)),
                subtitle: 'Verlierer −${r.ramschPenalty}, Durchmarsch +${r.ramschPenalty}'),
          check('Jungfrau verdoppelt den Verlust', r.ramschJungfrau, (v) => set(r.copyWith(ramschJungfrau: v)),
              sub: 'Ein Spieler ohne Stich'),
        ],
        section('Kontra und Re'),
        ListTile(
          subtitle: SegmentedButton<int>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 0, label: Text('Aus')),
              ButtonSegment(value: 2, label: Text('Kontra/Re')),
              ButtonSegment(value: 4, label: Text('bis Hirsch')),
            ],
            selected: {r.kontraMax},
            onSelectionChanged: (v) => set(r.copyWith(kontraMax: v.first)),
          ),
        ),
        section('Bockrunden'),
        SwitchListTile(
          title: const Text('Bockrunden'),
          subtitle: const Text('Nach einem Auslöser zählen die nächsten Spiele doppelt'),
          value: r.bock,
          onChanged: (v) => set(r.copyWith(bock: v)),
        ),
        if (r.bock) ...[
          stepper('Bockspiele pro Auslöser', r.bockLength, 1, 12, (v) => set(r.copyWith(bockLength: v))),
          check('Auslöser: Kontra gesagt', r.bockOnKontra, (v) => set(r.copyWith(bockOnKontra: v)), sub: 'Automatisch ${r.bockLength} Bockspiele'),
          check('Auslöser: Spiel verloren', r.bockOnLost, (v) => set(r.copyWith(bockOnLost: v))),
          check('Auslöser: Ramsch mit Durchmarsch/Jungfrau', r.bockOnRamsch, (v) => set(r.copyWith(bockOnRamsch: v))),
          check('Bock verlängert sich in Bockrunden', r.bockStack, (v) => set(r.copyWith(bockStack: v)),
              sub: 'Löst ein Bockspiel erneut einen Auslöser aus, kommen weitere dazu'),
        ],
        section('Wertung'),
        SwitchListTile(
          title: const Text('Seeger-Fabian-Wertung'),
          subtitle: const Text('Gewinner +50 plus Spielwert, Verlierer −50 minus doppelter Spielwert, die Gegner +40'),
          value: r.seeger,
          onChanged: (v) => set(r.copyWith(seeger: v)),
        ),
        section('Ansagen'),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Text('Schneider, Schwarz und Ouvert wählst du beim Hand-Spiel direkt in der Spielauswahl (Null Ouvert auch nach dem Drücken).'),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text('Die Regeln gelten für neue Spiele (am Handy und als Host im WLAN). Ein laufendes oder gespeichertes Spiel behält seine Regeln.', style: Theme.of(context).textTheme.bodySmall),
        ),
        const SizedBox(height: 24),
      ]),
    );
  }
}
