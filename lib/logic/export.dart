/// Export einer Punkteliste als Text oder CSV (Semikolon, öffnet sich direkt in deutschem Excel).
typedef ExportRow = (String desc, List<int> deltas);

List<int> _totals(int n, List<ExportRow> rows) {
  final t = List.filled(n, 0);
  for (final r in rows) {
    for (var i = 0; i < n && i < r.$2.length; i++) {
      t[i] += r.$2[i];
    }
  }
  return t;
}

String exportText(String title, List<String> names, List<ExportRow> rows) {
  final n = names.length;
  final w = [for (final x in names) x.length < 6 ? 6 : x.length];
  String cell(String t, int i) => t.padLeft(w[i]);
  final b = StringBuffer('$title\n\n');
  b.writeln(['Nr', for (final x in names) x].join('  '));
  for (var k = 0; k < rows.length; k++) {
    final r = rows[k];
    b.writeln('${k + 1}. ${r.$1}');
    b.writeln('    ${[for (var i = 0; i < n; i++) cell(i < r.$2.length ? '${r.$2[i]}' : '', i)].join('  ')}');
  }
  final t = _totals(n, rows);
  b.writeln('\nSumme');
  b.writeln('    ${[for (var i = 0; i < n; i++) cell('${t[i]}', i)].join('  ')}');
  b.writeln([for (var i = 0; i < n; i++) '${names[i]}: ${t[i]}'].join(' | '));
  return b.toString();
}

String _q(String s) => (s.contains(';') || s.contains('"') || s.contains('\n')) ? '"${s.replaceAll('"', '""')}"' : s;

String exportCsv(List<String> names, List<ExportRow> rows) {
  final n = names.length;
  final b = StringBuffer();
  b.writeln(['Nr', 'Spiel', ...names.map(_q)].join(';'));
  for (var k = 0; k < rows.length; k++) {
    final r = rows[k];
    b.writeln([
      '${k + 1}',
      _q(r.$1),
      for (var i = 0; i < n; i++) i < r.$2.length ? '${r.$2[i]}' : '',
    ].join(';'));
  }
  final t = _totals(n, rows);
  b.writeln(['', 'Summe', ...t.map((x) => '$x')].join(';'));
  return b.toString();
}
