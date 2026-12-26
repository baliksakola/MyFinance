import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'tables.dart';

/// CSV dengan pemisah titik koma dan BOM agar terbaca benar di Excel.
Uint8List writeCsv(List<List<Object>> rows) {
  String cell(Object value) {
    var s = '$value';
    // Cegah teks dijalankan sebagai rumus oleh aplikasi spreadsheet.
    if (value is String && s.startsWith(RegExp(r'[=+\-@\t\r]')) && s != '-') {
      s = "'$s";
    }
    return s.contains(RegExp('[;"\n\r]')) ? '"${s.replaceAll('"', '""')}"' : s;
  }

  return utf8.encode(
    '\uFEFF${rows.map((r) => r.map(cell).join(';')).join('\r\n')}\r\n',
  );
}

String _xml(String s) => s
    // Karakter kendali tidak sah di XML.
    .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// Nama lembar Excel: paling panjang 31 huruf tanpa karakter terlarang.
String _sheetName(String name) {
  final clean = name.replaceAll(RegExp(r'[\[\]:*?/\\]'), ' ');
  return clean.length > 31 ? clean.substring(0, 31) : clean;
}

/// XLSX sederhana: angka tetap angka, teks disimpan langsung di sel.
Uint8List writeXlsx(List<ExportSheet> sheets) {
  const head = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
  const main = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
  const rel =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  const package =
      'http://schemas.openxmlformats.org/package/2006/relationships';
  const type = 'application/vnd.openxmlformats-officedocument.spreadsheetml';
  final zip = Archive();
  void add(String path, String content) {
    final bytes = utf8.encode('$head$content');
    zip.addFile(ArchiveFile(path, bytes.length, bytes));
  }

  final ids = [for (var i = 1; i <= sheets.length; i++) i];
  add(
    '[Content_Types].xml',
    '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="$type.sheet.main+xml"/>'
        '${ids.map((i) => '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="$type.worksheet+xml"/>').join()}'
        '</Types>',
  );
  add(
    '_rels/.rels',
    '<Relationships xmlns="$package">'
        '<Relationship Id="rId1" Type="$rel/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>',
  );
  add(
    'xl/workbook.xml',
    '<workbook xmlns="$main" xmlns:r="$rel"><sheets>'
        '${ids.map((i) => '<sheet name="${_xml(_sheetName(sheets[i - 1].name))}" sheetId="$i" r:id="rId$i"/>').join()}'
        '</sheets></workbook>',
  );
  add(
    'xl/_rels/workbook.xml.rels',
    '<Relationships xmlns="$package">'
        '${ids.map((i) => '<Relationship Id="rId$i" Type="$rel/worksheet" Target="worksheets/sheet$i.xml"/>').join()}'
        '</Relationships>',
  );
  for (final i in ids) {
    final rows = sheets[i - 1].rows
        .map(
          (row) =>
              '<row>${row.map((v) => v is int ? '<c><v>$v</v></c>' : '<c t="inlineStr"><is><t xml:space="preserve">${_xml('$v')}</t></is></c>').join()}</row>',
        )
        .join();
    add(
      'xl/worksheets/sheet$i.xml',
      '<worksheet xmlns="$main">'
          '<cols><col min="1" max="7" width="22" customWidth="1"/></cols>'
          '<sheetData>$rows</sheetData></worksheet>',
    );
  }
  return Uint8List.fromList(ZipEncoder().encode(zip));
}
