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

    Widget stepper(String title, int value, int min, int max, ValueChanged<int> onChanged, {String? subtitle, int step = 1, String zero = ''}) => ListTile(
          title: Text(title),
          subtitle: subtitle == null ? null : Text(subtitle),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(onPressed: value > min ? () => onChanged((value - step).clamp(min, max)) : null, icon: const Icon(Icons.remove_circle_outline)),
            SizedBox(width: 48, child: Text(value == 0 && zero.isNotEmpty ? zero : '$value', textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
            IconButton(onPressed: value < max ? () => onChanged((value + step).clamp(min, max)) : null, icon: const Icon(Icons.add_circle_outline)),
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
          if (s.expert) check('Jungfrau verdoppelt den Verlust', r.ramschJungfrau, (v) => set(r.copyWith(ramschJungfrau: v)),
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
          if (s.expert) stepper('Faktor einer Bockrunde', r.bockFactor, 2, 5, (v) => set(r.copyWith(bockFactor: v)), subtitle: 'Das Spiel zählt ×${r.bockFactor}'),
          check('Auslöser: Kontra gesagt', r.bockOnKontra, (v) => set(r.copyWith(bockOnKontra: v)), sub: 'Automatisch ${r.bockLength} Bockspiele'),
          check('Auslöser: Spiel verloren', r.bockOnLost, (v) => set(r.copyWith(bockOnLost: v))),
          if (s.expert) check('Auslöser: Ramsch mit Durchmarsch/Jungfrau', r.bockOnRamsch, (v) => set(r.copyWith(bockOnRamsch: v))),
          if (s.expert) check('Bock verlängert sich in Bockrunden', r.bockStack, (v) => set(r.copyWith(bockStack: v)),
              sub: 'Löst ein Bockspiel erneut einen Auslöser aus, kommen weitere dazu'),
        ],
        section('Wertung'),
        SwitchListTile(
          title: const Text('Verlorene Null zählt doppelt'),
          subtitle: const Text('Offizielle Regel: ein. Aus: Der Verlierer bekommt den einfachen Wert (z. B. −23).'),
          value: r.nullLostDouble,
          onChanged: (v) => set(r.copyWith(nullLostDouble: v)),
        ),
        if (s.expert) ListTile(
          title: const Text('Verlust bei Farb- und Grandspielen'),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: SegmentedButton<int>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 1, label: Text('einfach')),
                ButtonSegment(value: 2, label: Text('doppelt')),
                ButtonSegment(value: 3, label: Text('dreifach')),
              ],
              selected: {r.lossFactor},
              onSelectionChanged: (v) => set(r.copyWith(lossFactor: v.first)),
            ),
          ),
        ),
        SwitchListTile(
          title: const Text('Seeger-Fabian-Wertung'),
          subtitle: const Text('Gewinner +50 plus Spielwert, Verlierer −50 minus doppelter Spielwert, die Gegner +40'),
          value: r.seeger,
          onChanged: (v) => set(r.copyWith(seeger: v)),
        ),
        if (s.expert && r.seeger) ...[
          stepper('Seeger: Grundbetrag', r.seegerBase, 0, 200, (v) => set(r.copyWith(seegerBase: v)), step: 10, subtitle: 'Gewinner +Betrag plus Spielwert, Verlierer −Betrag minus Verlust'),
          stepper('Seeger: Punkte der Gegner', r.seegerOpp, 0, 200, (v) => set(r.copyWith(seegerOpp: v)), step: 10, subtitle: 'Jeder Gegner bekommt das bei verlorenem Spiel'),
        ],
        if (s.expert) ...[
        section('Ansagen'),
        SwitchListTile(
          title: const Text('Schneider und Schwarz ansagen'),
          subtitle: const Text('Beim Hand-Spiel wählbar, wird bei der Spielauswahl angeboten'),
          value: r.ansagen,
          onChanged: (v) => set(r.copyWith(ansagen: v)),
        ),
        SwitchListTile(
          title: const Text('Ouvert erlaubt'),
          subtitle: const Text('Spiel mit offenen Karten (Farbe/Grand nur mit Hand, Null auch nach dem Drücken)'),
          value: r.ouvert,
          onChanged: (v) => set(r.copyWith(ouvert: v)),
        ),
        section('Spielablauf'),
        SwitchListTile(
          title: const Text('Einwerfen erlaubt'),
          subtitle: Text(r.ramsch ? 'Bei eingeschaltetem Ramsch wird stattdessen Ramsch gespielt' : 'Aus: Vorhand muss spielen, wenn alle passen'),
          value: r.einwerfen || r.ramsch,
          onChanged: r.ramsch ? null : (v) => set(r.copyWith(einwerfen: v)),
        ),
        stepper('Spielende: Zielpunkte', r.targetScore, 0, 5000, (v) => set(r.copyWith(targetScore: v)), step: 50, zero: 'aus', subtitle: 'Sobald ein Spieler die Punktzahl erreicht, wird das Spielende angezeigt'),
        stepper('Spielende: Rundenzahl', r.maxRounds, 0, 200, (v) => set(r.copyWith(maxRounds: v)), step: 1, zero: 'aus', subtitle: 'Nach dieser Zahl gespielter Runden wird das Spielende angezeigt'),
        ],
        if (!s.expert)
          ListTile(
            leading: const Icon(Icons.tune),
            title: const Text('Mehr Optionen'),
            subtitle: const Text('Ansagen, Spielende, Bock-Faktor, Seeger-Werte und mehr gibt es im Experten-Modus'),
            trailing: TextButton(onPressed: () => s.update(() => s.expert = true), child: const Text('Einschalten')),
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
