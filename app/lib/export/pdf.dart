import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'tables.dart';

/// [font] adalah file TTF yang disertakan aplikasi.
Future<Uint8List> writePdf(
  String title,
  List<ExportSheet> sheets,
  ByteData font,
  String locale,
) {
  final number = NumberFormat.decimalPattern(locale);
  String cell(Object v) =>
      v is int ? '${v < 0 ? '-' : ''}Rp${number.format(v.abs())}' : '$v';
  final face = pw.Font.ttf(font);
  final document = pw.Document(
    theme: pw.ThemeData.withFont(base: face, bold: face),
  );
  document.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      maxPages: 100,
      build: (context) => [
        pw.Text(title, style: const pw.TextStyle(fontSize: 18)),
        for (final sheet in sheets) ...[
          pw.SizedBox(height: 16),
          pw.Text(sheet.name, style: const pw.TextStyle(fontSize: 13)),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headerCount: 0,
            cellStyle: const pw.TextStyle(fontSize: 9),
            data: [
              for (final row in sheet.rows) [for (final v in row) cell(v)],
            ],
          ),
        ],
      ],
    ),
  );
  return document.save();
}
