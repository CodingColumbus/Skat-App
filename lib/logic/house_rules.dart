import 'dart:convert';

/// Spielvarianten (Hausregeln). Standardmäßig ist alles aus (klassische Skatordnung).
class SkatRules {
  /// Passen alle, wird Ramsch gespielt (statt neu zu geben).
  final bool ramsch;

  /// Ramsch-Wertung: true = fester Wert für den Verlierer, false = Augen als Minuspunkte.
  final bool ramschFixed;

  /// Fester Ramsch-Wert (Minuspunkte für den Verlierer, Pluspunkte für einen Durchmarsch).
  final int ramschPenalty;

  /// Jungfrau (ein Spieler ohne Stich) verdoppelt den Verlust.
  final bool ramschJungfrau;

  /// 0 = kein Kontra, 2 = Kontra + Re, 4 = zusätzlich Supra und Hirsch.
  final int kontraMax;

  /// Bockrunden: Das Spiel zählt doppelt, wenn ein Auslöser eingetreten ist.
  final bool bock;
  final bool bockOnLost; // Alleinspieler verliert
  final bool bockOnKontra; // Kontra (oder höher) wurde gesagt
  final bool bockOnRamsch; // Ramsch mit Durchmarsch oder Jungfrau
  final bool bockStack; // Auslöser während einer Bockrunde verlängern sie

  /// Anzahl Bockspiele pro Auslöser (z. B. 3).
  final int bockLength;

  /// Seeger-Fabian-Wertung (Gewinner +50, Verlierer −50, Gegner +40 bei Verlust).
  final bool seeger;

  const SkatRules({
    this.ramsch = false,
    this.ramschFixed = true,
    this.ramschPenalty = 23,
    this.ramschJungfrau = false,
    this.kontraMax = 0,
    this.bock = false,
    this.bockOnLost = false,
    this.bockOnKontra = true,
    this.bockOnRamsch = false,
    this.bockStack = true,
    this.bockLength = 3,
    this.seeger = false,
  });

  /// Hausregeln: Ramsch fest −23, Kontra/Re, Kontra löst automatisch drei Böcke aus.
  static const hausregeln = SkatRules(ramsch: true, kontraMax: 2, bock: true);

  bool get kontraOn => kontraMax > 0;
  bool get anyVariant => ramsch || kontraOn || bock || seeger;

  SkatRules copyWith({
    bool? ramsch,
    bool? ramschFixed,
    int? ramschPenalty,
    bool? ramschJungfrau,
    int? kontraMax,
    bool? bock,
    bool? bockOnLost,
    bool? bockOnKontra,
    bool? bockOnRamsch,
    bool? bockStack,
    int? bockLength,
    bool? seeger,
  }) =>
      SkatRules(
        ramsch: ramsch ?? this.ramsch,
        ramschFixed: ramschFixed ?? this.ramschFixed,
        ramschPenalty: ramschPenalty ?? this.ramschPenalty,
        ramschJungfrau: ramschJungfrau ?? this.ramschJungfrau,
        kontraMax: kontraMax ?? this.kontraMax,
        bock: bock ?? this.bock,
        bockOnLost: bockOnLost ?? this.bockOnLost,
        bockOnKontra: bockOnKontra ?? this.bockOnKontra,
        bockOnRamsch: bockOnRamsch ?? this.bockOnRamsch,
        bockStack: bockStack ?? this.bockStack,
        bockLength: bockLength ?? this.bockLength,
        seeger: seeger ?? this.seeger,
      );

  Map<String, dynamic> toJson() => {
        'r': ramsch,
        'rf': ramschFixed,
        'rp': ramschPenalty,
        'rj': ramschJungfrau,
        'k': kontraMax,
        'b': bock,
        'bl': bockOnLost,
        'bk': bockOnKontra,
        'br': bockOnRamsch,
        'bs': bockStack,
        'bn': bockLength,
        'sf': seeger,
      };

  factory SkatRules.fromJson(Map<String, dynamic> j) => SkatRules(
        ramsch: j['r'] as bool? ?? false,
        ramschFixed: j['rf'] as bool? ?? true,
        ramschPenalty: ((j['rp'] as int?) ?? 23).clamp(1, 240),
        ramschJungfrau: j['rj'] as bool? ?? false,
        kontraMax: ((j['k'] as int?) ?? 0).clamp(0, 4),
        bock: j['b'] as bool? ?? false,
        bockOnLost: j['bl'] as bool? ?? false,
        bockOnKontra: j['bk'] as bool? ?? true,
        bockOnRamsch: j['br'] as bool? ?? false,
        bockStack: j['bs'] as bool? ?? true,
        bockLength: ((j['bn'] as int?) ?? 3).clamp(1, 12),
        seeger: j['sf'] as bool? ?? false,
      );

  String encode() => jsonEncode(toJson());
  static SkatRules decode(String? s) {
    if (s == null) return const SkatRules();
    try {
      return SkatRules.fromJson(jsonDecode(s) as Map<String, dynamic>);
    } catch (_) {
      return const SkatRules();
    }
  }

  @override
  bool operator ==(Object o) => o is SkatRules && o.encode() == encode();
  @override
  int get hashCode => encode().hashCode;

  /// Kurzbeschreibung für die Oberfläche.
  String get summary {
    final p = <String>[];
    if (ramsch) p.add(ramschFixed ? 'Ramsch −$ramschPenalty' : 'Ramsch (Augen)');
    if (kontraMax == 2) p.add('Kontra/Re');
    if (kontraMax == 4) p.add('Kontra bis Hirsch');
    if (bock) p.add('Bock ×$bockLength');
    if (seeger) p.add('Seeger-Fabian');
    return p.isEmpty ? 'Klassische Regeln' : p.join(' · ');
  }
}

/// Name der Stufe in der Kontra-Kette.
String kontraName(int level) => switch (level) {
      1 => 'Kontra',
      2 => 'Re',
      3 => 'Supra',
      4 => 'Hirsch',
      _ => '',
    };
