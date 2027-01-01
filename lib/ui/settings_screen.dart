import 'package:flutter/material.dart';
import '../logic/cards.dart';
import '../logic/settings_spec.dart';
import '../state/settings.dart';
import 'bot_settings_screen.dart';
import 'card_widget.dart';
import 'data_screen.dart';
import 'home_customize_screen.dart';
import 'rules_menu_screen.dart';
import 'suit_shapes.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _search = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _push(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));

  Widget _item(String id, Settings s) {
    switch (id) {
      case 'name':
        return ListTile(
          leading: const Icon(Icons.person),
          title: const Text('Dein Name'),
          subtitle: Text(s.playerName),
          onTap: () async {
            final c = TextEditingController(text: s.playerName);
            final r = await showDialog<String>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Dein Name'),
                content: TextField(controller: c, maxLength: 14, autofocus: true),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Abbrechen')),
                  FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('OK')),
                ],
              ),
            );
            if (r != null && r.isNotEmpty) s.update(() => s.playerName = r);
          },
        );
      case 'deck':
        return Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<CardStyle>(
              segments: const [
                ButtonSegment(value: CardStyle.french, label: Text('Französisch')),
                ButtonSegment(value: CardStyle.german, label: Text('Deutsch')),
              ],
              selected: {s.cardStyle},
              onSelectionChanged: (v) => s.update(() => s.cardStyle = v.first),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 110 * s.cardScale,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final c in const [
                  SkatCard(Suit.kreuz, Rank.bube),
                  SkatCard(Suit.herz, Rank.ass),
                  SkatCard(Suit.pik, Rank.koenig),
                  SkatCard(Suit.karo, Rank.dame),
                  SkatCard(Suit.herz, Rank.zehn),
                ])
                  Padding(padding: const EdgeInsets.only(right: 8), child: CardView(card: c, width: 64 * s.cardScale, style: s.cardStyle)),
                Padding(padding: const EdgeInsets.only(right: 8), child: CardView(width: 64 * s.cardScale, style: s.cardStyle)),
              ],
            ),
          ),
        ]);
      case 'scale':
        return ListTile(
          title: const Text('Kartengröße'),
          subtitle: Slider(min: 0.8, max: 1.25, divisions: 9, value: s.cardScale, onChanged: (v) => s.update(() => s.cardScale = v)),
        );
      case 'hint':
        return SwitchListTile(
          title: const Text('Spielbare Karten hervorheben'),
          subtitle: const Text('Nicht erlaubte Karten werden abgedunkelt'),
          value: s.showLegalHint,
          onChanged: (v) => s.update(() => s.showLegalHint = v),
        );
      case 'dtap':
        return SwitchListTile(
          title: const Text('Karte per Doppeltipp spielen'),
          subtitle: const Text('Verhindert versehentliches Ausspielen'),
          value: s.doubleTapToPlay,
          onChanged: (v) => s.update(() => s.doubleTapToPlay = v),
        );
      case 'rules':
        return ListTile(
          leading: const Icon(Icons.rule),
          title: const Text('Regeln einstellen'),
          subtitle: Text(s.rules.summary),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(const RulesMenuScreen()),
        );
      case 'bots':
        return ListTile(
          leading: const Icon(Icons.smart_toy),
          title: const Text('Bots'),
          subtitle: Text('Schwierigkeit: ${s.bots.label}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(const BotSettingsScreen()),
        );
      case 'home':
        return ListTile(
          leading: const Icon(Icons.dashboard_customize),
          title: const Text('Hauptmenü anpassen'),
          subtitle: const Text('Kacheln ein- und ausblenden, Reihenfolge ändern'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(const HomeCustomizeScreen()),
        );
      case 'theme':
        return ListTile(
          title: const Text('Farbschema'),
          subtitle: SegmentedButton<ThemeMode>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.brightness_auto)),
              ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode)),
              ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode)),
            ],
            selected: {s.themeMode},
            onSelectionChanged: (v) => s.update(() => s.themeMode = v.first),
          ),
        );
      case 'table':
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Wrap(spacing: 10, runSpacing: 8, children: [
            for (var i = 0; i < tableColors.length; i++)
              ChoiceChip(
                avatar: CircleAvatar(backgroundColor: tableColors[i].$2),
                label: Text(tableColors[i].$1),
                selected: s.tableColor == i,
                onSelected: (_) => s.update(() => s.tableColor = i),
              ),
          ]),
        );
      case 'speed':
        return ListTile(
          title: const Text('Bot-Geschwindigkeit'),
          subtitle: SegmentedButton<int>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 0, label: Text('Schnell')),
              ButtonSegment(value: 1, label: Text('Normal')),
              ButtonSegment(value: 2, label: Text('Langsam')),
            ],
            selected: {s.botSpeed},
            onSelectionChanged: (v) => s.update(() => s.botSpeed = v.first),
          ),
        );
      case 'augen':
        return SwitchListTile(
          title: const Text('Augenzähler anzeigen'),
          subtitle: const Text('Zeigt die Augen deiner Partei in dieser Runde'),
          value: s.showAugen,
          onChanged: (v) => s.update(() => s.showAugen = v),
        );
      case 'tricks':
        return SwitchListTile(
          title: const Text('Stichzähler bei Gegnern'),
          value: s.showOpponentTricks,
          onChanged: (v) => s.update(() => s.showOpponentTricks = v),
        );
      case 'seatcol':
        return SwitchListTile(
          title: const Text('Spielerfarben'),
          subtitle: const Text('Jeder Spieler hat eine Farbe: Name und Rahmen der gespielten Karte'),
          value: s.seatColorsOn,
          onChanged: (v) => s.update(() => s.seatColorsOn = v),
        );
      case 'haptic':
        return SwitchListTile(
          title: const Text('Vibration'),
          value: s.haptics,
          onChanged: (v) => s.update(() => s.haptics = v),
        );
      case 'mode':
        return SwitchListTile(
          secondary: const Icon(Icons.tune),
          title: const Text('Experten-Modus'),
          subtitle: const Text('Zeigt alle Optionen. Aus: nur das Wichtigste.'),
          value: s.expert,
          onChanged: (v) => s.update(() => s.expert = v),
        );
      case 'data':
        return ListTile(
          leading: const Icon(Icons.import_export),
          title: const Text('Daten: Export, Import, Backup'),
          subtitle: const Text('Einstellungen als Code teilen, alles sichern und wiederherstellen'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(const DataScreen()),
        );
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final s = SettingsScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final changed = s.changed;
    final found = _q.trim().isEmpty ? [for (final i in settingItems) if (s.expert || !i.expert) i] : searchSettingItems(_q, expert: s.expert);
    final hiddenHits = (!s.expert && _q.trim().isNotEmpty) ? searchSettingItems(_q, expert: true).length - found.length : 0;

    final children = <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: TextField(
          controller: _search,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: 'Einstellungen durchsuchen',
            border: const OutlineInputBorder(),
            isDense: true,
            suffixIcon: _q.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () => setState(() {
                      _search.clear();
                      _q = '';
                    }),
                  ),
          ),
          onChanged: (v) => setState(() => _q = v),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
        child: Text('Ein farbiger Balken links zeigt: vom Standard abweichend.', style: Theme.of(context).textTheme.bodySmall),
      ),
    ];

    for (final cat in settingCategories) {
      final items = [for (final i in found) if (i.category == cat) i];
      if (items.isEmpty) continue;
      final catChanged = settingSpecs.any((sp) => sp.category == cat && !sp.keepOnReset && changed.contains(sp.key));
      children.add(Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 8, 2),
        child: Row(children: [
          Expanded(child: Text(cat, style: TextStyle(fontWeight: FontWeight.bold, color: scheme.primary))),
          if (catChanged)
            TextButton(
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text('„$cat“ zurücksetzen?'),
                    content: const Text('Alle Einstellungen dieses Bereichs gehen auf den Standard zurück. Eigene Regelvorlagen bleiben erhalten.'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
                      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Zurücksetzen')),
                    ],
                  ),
                );
                if (ok == true) s.resetCategory(cat);
              },
              child: const Text('Zurücksetzen'),
            ),
        ]),
      ));
      for (final it in items) {
        final isChanged = it.keys.any(changed.contains);
        children.add(Container(
          decoration: BoxDecoration(border: Border(left: BorderSide(color: isChanged ? scheme.primary : Colors.transparent, width: 4))),
          child: _item(it.id, s),
        ));
      }
    }

    if (found.isEmpty) {
      children.add(const Padding(padding: EdgeInsets.all(32), child: Center(child: Text('Nichts gefunden.'))));
    }
    if (hiddenHits > 0) {
      children.add(ListTile(
        leading: const Icon(Icons.tune),
        title: Text('$hiddenHits weitere${hiddenHits == 1 ? 'r Treffer' : ' Treffer'} im Experten-Modus'),
        trailing: TextButton(onPressed: () => s.update(() => s.expert = true), child: const Text('Einschalten')),
      ));
    }
    children.add(const SizedBox(height: 24));
    return Scaffold(appBar: AppBar(title: const Text('Einstellungen')), body: ListView(children: children));
  }
}
