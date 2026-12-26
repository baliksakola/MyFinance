import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:fintrack_data/fintrack_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../format.dart';
import '../widgets.dart';
import 'pdf.dart';
import 'tables.dart';
import 'writers.dart';

enum _Format { xlsx, pdf, csv }

/// Menyimpan laporan yang sedang tampil. [transactions] sudah difilter.
Future<void> exportReport(
  BuildContext context, {
  required Report report,
  required String period,
  required List<TransactionRow> transactions,
  required Map<String, String> names,
}) async {
  final t = context.t;
  final locale = context.localeName;
  final messenger = ScaffoldMessenger.of(context);
  final format = await showModalBottomSheet<_Format>(
    context: context,
    useRootNavigator: true,
    builder: (sheet) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (value, icon, label) in [
            (_Format.xlsx, Icons.table_chart_outlined, t.exportExcel),
            (_Format.pdf, Icons.picture_as_pdf_outlined, t.exportPdf),
            (_Format.csv, Icons.description_outlined, t.exportCsv),
          ])
            ListTile(
              leading: Icon(icon),
              title: Text(label),
              onTap: () => Navigator.pop(sheet, value),
            ),
        ],
      ),
    ),
  );
  if (format == null || !context.mounted) return;
  if (!await confirm(context, t.exportWarning)) return;

  try {
    final sheets = reportSheets(report, t, period);
    final rows = transactionRows(transactions, names);
    final Uint8List bytes = switch (format) {
      _Format.xlsx => writeXlsx([...sheets, ExportSheet(t.activity, rows)]),
      _Format.pdf => await writePdf(
        '${t.reports} FinTrack',
        sheets,
        await rootBundle.load('assets/fonts/PlusJakartaSans.ttf'),
        locale,
      ),
      _Format.csv => writeCsv(rows),
    };
    final path = await FilePicker.platform.saveFile(
      fileName: 'fintrack-${isoDate(DateTime.now())}.${format.name}',
      bytes: bytes,
    );
    if (path != null) messenger.showSnackBar(SnackBar(content: Text(t.saved)));
  } catch (e) {
    debugPrint('Ekspor gagal: $e');
    messenger.showSnackBar(SnackBar(content: Text(t.failed)));
  }
}
