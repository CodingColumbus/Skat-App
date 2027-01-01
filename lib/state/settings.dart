import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../logic/bot_config.dart';
import '../logic/home_layout.dart';
import '../logic/house_rules.dart';
import '../logic/settings_spec.dart';
import '../ui/suit_shapes.dart';

const tableColors = <(String, Color)>[
  ('Spielgrün', Color(0xFF1B6B3A)),
  ('Königsblau', Color(0xFF1F4E8C)),
  ('Burgund', Color(0xFF7A1F2B)),
  ('Anthrazit', Color(0xFF30343B)),
  ('Holz', Color(0xFF7B5530)),
];

class Settings extends ChangeNotifier {
  String playerName = 'Spieler';
  CardStyle cardStyle = CardStyle.french;
  ThemeMode themeMode = ThemeMode.system;
  int tableColor = 0;
  int botSpeed = 1; // 0 schnell, 1 normal, 2 langsam
  double cardScale = 1.0;
  bool showLegalHint = true;
  bool doubleTapToPlay = false;
  bool showAugen = true;
  bool haptics = true;
  bool showOpponentTricks = true;
  bool seatColorsOn = true;
  bool expert = false; // Experten-Modus: zeigt alle Optionen
  SkatRules rules = const SkatRules();
  BotConfig bots = const BotConfig();
  Map<String, SkatRules> presets = {}; // eigene Regelvorlagen
  List<String> homeOrder = List.of(homeTileIds); // Reihenfolge der Hauptmenü-Kacheln
  Set<String> homeHidden = Set.of(defaultHomeHidden); // ausgeblendete Kacheln

  Duration get botDelay => const [Duration(milliseconds: 350), Duration(milliseconds: 750), Duration(milliseconds: 1300)][botSpeed];
  Duration get trickDelay => const [Duration(milliseconds: 800), Duration(milliseconds: 1400), Duration(milliseconds: 2200)][botSpeed];
  Color get table => tableColors[tableColor].$2;

  /// Alle Einstellungen als Liste (Schlüssel siehe [settingSpecs]).
  Map<String, Object> toMap() => {
        's_name': playerName,
        's_deck': cardStyle.index,
        's_scale': cardScale,
        's_hint': showLegalHint,
        's_dtap': doubleTapToPlay,
        's_rules': rules.encode(),
        's_bots': bots.encode(),
        's_presets': jsonEncode({for (final e in presets.entries) e.key: e.value.toJson()}),
        's_theme': themeMode.index,
        's_table': tableColor,
        's_speed': botSpeed,
        's_augen': showAugen,
        's_tricks': showOpponentTricks,
        's_seatcol': seatColorsOn,
        's_haptic': haptics,
        's_homeorder': homeOrder.join(','),
        's_homehidden': homeHidden.join(','),
        's_expert': expert,
      };

  /// Übernimmt geprüfte Werte (siehe [normalizeSettings]); fehlende Schlüssel bleiben unverändert.
  void applyMap(Map<String, Object> m) {
    T? g<T>(String k) => m[k] as T?;
    playerName = g<String>('s_name') ?? playerName;
    cardStyle = CardStyle.values[g<int>('s_deck') ?? cardStyle.index];
    cardScale = g<double>('s_scale') ?? cardScale;
    showLegalHint = g<bool>('s_hint') ?? showLegalHint;
    doubleTapToPlay = g<bool>('s_dtap') ?? doubleTapToPlay;
    if (m.containsKey('s_rules')) rules = SkatRules.decode(m['s_rules'] as String);
    if (m.containsKey('s_bots')) bots = BotConfig.decode(m['s_bots'] as String);
    if (m.containsKey('s_presets')) {
      presets = {
        for (final e in (jsonDecode(m['s_presets'] as String) as Map).entries)
          e.key as String: SkatRules.fromJson((e.value as Map).cast<String, dynamic>())
      };
    }
    themeMode = ThemeMode.values[g<int>('s_theme') ?? themeMode.index];
    tableColor = g<int>('s_table') ?? tableColor;
    botSpeed = g<int>('s_speed') ?? botSpeed;
    showAugen = g<bool>('s_augen') ?? showAugen;
    showOpponentTricks = g<bool>('s_tricks') ?? showOpponentTricks;
    seatColorsOn = g<bool>('s_seatcol') ?? seatColorsOn;
    haptics = g<bool>('s_haptic') ?? haptics;
    if (m.containsKey('s_homeorder')) homeOrder = normalizeHomeOrder((m['s_homeorder'] as String).split(','));
    if (m.containsKey('s_homehidden')) homeHidden = (m['s_homehidden'] as String).split(',').where((e) => e.isNotEmpty).toSet();
    expert = g<bool>('s_expert') ?? expert;
  }

  /// Schlüssel, die vom Standard abweichen (für die „Geändert“-Markierung).
  Set<String> get changed => changedKeys(toMap());

  /// Setzt einen Bereich auf die Standardwerte zurück (eigene Vorlagen bleiben).
  void resetCategory(String category) => update(() => applyMap(resetValuesFor(category)));

  /// Übernimmt eine Liste aus Import oder Rohmodus. Gibt die Anzahl übernommener Werte zurück.
  int applyImport(Map<dynamic, dynamic> raw) {
    final r = normalizeSettings(raw);
    update(() => applyMap(r.clean));
    return r.clean.length;
  }

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = <String, Object?>{for (final sp in settingSpecs) sp.key: p.get(sp.key)}..removeWhere((k, v) => v == null);
      applyMap(normalizeSettings(raw).clean);
    } catch (_) {}
    notifyListeners();
  }

  Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      final m = toMap();
      for (final sp in settingSpecs) {
        final v = m[sp.key]!;
        switch (sp.type) {
          case SType.boolean:
            await p.setBool(sp.key, v as bool);
          case SType.integer:
            await p.setInt(sp.key, v as int);
          case SType.decimal:
            await p.setDouble(sp.key, v as double);
          case SType.text:
            await p.setString(sp.key, v as String);
        }
      }
    } catch (_) {}
  }

  void update(VoidCallback f) {
    f();
    notifyListeners();
    _save();
  }
}

class SettingsScope extends InheritedNotifier<Settings> {
  const SettingsScope({super.key, required Settings settings, required super.child}) : super(notifier: settings);
  static Settings of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<SettingsScope>()!.notifier!;
}
