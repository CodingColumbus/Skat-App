import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../logic/export.dart';

/// Zeigt eine Punkteliste als Text oder CSV und kopiert sie in die Zwischenablage.
Future<void> showExportDialog(
  BuildContext context, {
  required String title,
  required List<String> names,
  required List<ExportRow> rows,
}) {
  return showDialog(
    context: context,
    builder: (_) => _ExportDialog(title: title, names: names, rows: rows),
  );
}

class _ExportDialog extends StatefulWidget {
  const _ExportDialog({required this.title, required this.names, required this.rows});
  final String title;
  final List<String> names;
  final List<ExportRow> rows;
  @override
  State<_ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<_ExportDialog> {
  bool csv = false;
  bool copied = false;

  String get text => csv ? exportCsv(widget.names, widget.rows) : exportText(widget.title, widget.names, widget.rows);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Exportieren'),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('Text')),
              ButtonSegment(value: true, label: Text('CSV (Excel)')),
            ],
            selected: {csv},
            onSelectionChanged: (s) => setState(() {
              csv = s.first;
              copied = false;
            }),
          ),
          const SizedBox(height: 10),
          Flexible(
            child: SingleChildScrollView(
              child: SelectableText(text, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
            ),
          ),
        ]),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: text));
            if (mounted) setState(() => copied = true);
          },
          child: Text(copied ? 'Kopiert ✓' : 'Kopieren'),
        ),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Schließen')),
      ],
    );
  }
}
