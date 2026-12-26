import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

/// Satu lembar data. Setiap sel berupa teks; tanggal Excel menjadi YYYY-MM-DD.
class Sheet {
  const Sheet(this.name, this.rows);
  final String name;
  final List<List<String>> rows;
}

const maxRows = 5000;

List<Sheet> readSpreadsheet(String fileName, Uint8List bytes) =>
    fileName.toLowerCase().endsWith('.xlsx')
    ? readXlsx(bytes)
    : [Sheet(fileName, readCsv(utf8.decode(bytes, allowMalformed: true)))];

List<List<String>> readCsv(String text) {
  if (text.startsWith('\uFEFF')) text = text.substring(1);
  final first = text.split('\n').first;
  // Pemisah yang paling sering muncul di baris judul.
  var delimiter = ',';
  for (final candidate in [';', '\t']) {
    if (candidate.allMatches(first).length >
        delimiter.allMatches(first).length) {
      delimiter = candidate;
    }
  }
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  void endCell() {
    row.add(cell.toString().trim());
    cell.clear();
  }

  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (quoted) {
      if (c != '"') {
        cell.write(c);
      } else if (i + 1 < text.length && text[i + 1] == '"') {
        cell.write('"');
        i++;
      } else {
        quoted = false;
      }
    } else if (c == '"') {
      quoted = true;
    } else if (c == delimiter) {
      endCell();
    } else if (c == '\n') {
      endCell();
      rows.add(row);
      row = [];
    } else if (c != '\r') {
      cell.write(c);
    }
  }
  if (cell.isNotEmpty || row.isNotEmpty) {
    endCell();
    rows.add(row);
  }
  return rows;
}

Iterable<XmlElement> _all(XmlNode node, String name) =>
    node.findAllElements(name, namespace: '*');

/// Pembaca XLSX secukupnya: teks, angka, dan tanggal dari semua lembar.
List<Sheet> readXlsx(Uint8List bytes) {
  final zip = ZipDecoder().decodeBytes(bytes);
  XmlDocument? part(String path) {
    final file = zip.findFile(path);
    if (file == null) return null;
    if (file.size > 30 * 1024 * 1024) {
      throw const FormatException('File terlalu besar.');
    }
    return XmlDocument.parse(utf8.decode(file.content as List<int>));
  }

  final workbook = part('xl/workbook.xml');
  final relations = part('xl/_rels/workbook.xml.rels');
  if (workbook == null || relations == null) {
    throw const FormatException('Bukan file XLSX.');
  }
  final targets = {
    for (final r in _all(relations, 'Relationship'))
      r.getAttribute('Id'): r.getAttribute('Target')!,
  };
  final shared = [
    for (final item in _all(
      part('xl/sharedStrings.xml') ?? XmlDocument(),
      'si',
    ))
      _all(item, 't').map((t) => t.innerText).join(),
  ];
  final dateStyles = _dateStyles(part('xl/styles.xml'));
  final uses1904 = _all(
    workbook,
    'workbookPr',
  ).any((e) => const {'1', 'true'}.contains(e.getAttribute('date1904')));

  return [
    for (final sheet in _all(workbook, 'sheet'))
      () {
        final id = sheet.attributes
            .firstWhere((a) => a.name.local == 'id' && a.name.prefix != null)
            .value;
        var target = targets[id]!;
        target = target.startsWith('/') ? target.substring(1) : 'xl/$target';
        final rows = <List<String>>[];
        for (final row in _all(part(target)!, 'row')) {
          final index = int.tryParse(row.getAttribute('r') ?? '');
          if (index != null) {
            if (index > maxRows + 20) break;
            while (rows.length < index - 1) {
              rows.add([]);
            }
          }
          final cells = <String>[];
          for (final c in _all(row, 'c')) {
            final column = _column(c.getAttribute('r')) ?? cells.length;
            if (column > 100) continue;
            while (cells.length < column) {
              cells.add('');
            }
            final type = c.getAttribute('t');
            var value = _all(c, 'v').firstOrNull?.innerText ?? '';
            if (type == 's' && value.isNotEmpty) {
              value = shared[int.parse(value)];
            } else if (type == 'inlineStr') {
              value = _all(c, 't').map((t) => t.innerText).join();
            } else if ((type == null || type == 'n') &&
                dateStyles.contains(int.tryParse(c.getAttribute('s') ?? ''))) {
              final serial = double.tryParse(value);
              if (serial != null) value = excelDate(serial, uses1904);
            }
            cells.add(value.trim());
          }
          rows.add(cells);
        }
        return Sheet(sheet.getAttribute('name') ?? '', rows);
      }(),
  ];
}

String excelDate(double serial, [bool uses1904 = false]) {
  final start = uses1904
      ? DateTime.utc(1904, 1, 1)
      : DateTime.utc(1899, 12, 30);
  return start
      .add(Duration(days: serial.floor()))
      .toIso8601String()
      .substring(0, 10);
}

/// "C7" -> 2.
int? _column(String? reference) {
  if (reference == null) return null;
  var column = 0;
  for (final code in reference.codeUnits) {
    if (code < 65 || code > 90) break;
    column = column * 26 + code - 64;
  }
  return column == 0 ? null : column - 1;
}

Set<int> _dateStyles(XmlDocument? styles) {
  if (styles == null) return {};
  final dateFormats = <int>{14, 15, 16, 17, 22};
  for (final f in _all(styles, 'numFmt')) {
    final code = f
        .getAttribute('formatCode')!
        .replaceAll(RegExp(r'"[^"]*"|\[[^\]]*\]|\\.'), '')
        .toLowerCase();
    if (code.contains('y') || code.contains('d')) {
      dateFormats.add(int.parse(f.getAttribute('numFmtId')!));
    }
  }
  final xfs = _all(styles, 'cellXfs').firstOrNull;
  if (xfs == null) return {};
  final list = _all(xfs, 'xf').toList();
  return {
    for (var i = 0; i < list.length; i++)
      if (dateFormats.contains(
        int.tryParse(list[i].getAttribute('numFmtId') ?? ''),
      ))
        i,
  };
}
