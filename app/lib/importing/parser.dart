import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';

enum Field {
  date,
  kind,
  amount,
  income,
  expense,
  account,
  category,
  target,
  description,
}

const _headers = {
  Field.date: ['tanggal', 'tgl', 'date', 'tanggal transaksi'],
  Field.kind: ['jenis', 'tipe', 'type', 'jenis transaksi'],
  Field.amount: ['nominal', 'jumlah', 'amount', 'nilai'],
  Field.income: ['pemasukan', 'masuk', 'income', 'uang masuk', 'kredit'],
  Field.expense: ['pengeluaran', 'keluar', 'expense', 'uang keluar', 'debit'],
  Field.account: ['rekening', 'akun', 'account', 'dompet', 'sumber'],
  Field.category: ['kategori', 'category'],
  Field.target: ['rekening tujuan', 'tujuan', 'ke rekening', 'to account'],
  Field.description: [
    'deskripsi',
    'keterangan',
    'catatan',
    'description',
    'uraian',
  ],
};

String _clean(String s) =>
    s.trim().toLowerCase().replaceAll(RegExp(r'[\s_]+'), ' ');

/// Menebak kolom dari judulnya.
Map<Field, int> guessMapping(List<String> header) {
  final names = header.map(_clean).toList();
  return {
    for (final e in _headers.entries)
      if (names.indexWhere(e.value.contains) case final i when i >= 0) e.key: i,
  };
}

/// Baris judul: baris pertama (dari 10) dengan minimal dua kolom dikenali.
int findHeader(List<List<String>> rows) {
  for (var i = 0; i < rows.length && i < 10; i++) {
    if (guessMapping(rows[i]).length >= 2) return i;
  }
  return 0;
}

const _months = {
  'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'mei': 5, 'may': 5, 'jun': 6, //
  'jul': 7, 'agu': 8, 'agt': 8, 'aug': 8, 'sep': 9, 'okt': 10, 'oct': 10,
  'nov': 11, 'des': 12, 'dec': 12,
};

/// Menerima 2026-12-26, 26/12/2026, 26-12-26, dan "26 Desember 2026".
/// Angka selalu dibaca hari lalu bulan.
String? parseDate(String text) {
  final s = _clean(text).split(RegExp(r'[t ]\d{1,2}:')).first;
  int y, m, d;
  var match = RegExp(r'^(\d{4})[-/](\d{1,2})[-/](\d{1,2})$').firstMatch(s);
  if (match != null) {
    y = int.parse(match[1]!);
    m = int.parse(match[2]!);
    d = int.parse(match[3]!);
  } else {
    match = RegExp(r'^(\d{1,2})([-/. ])([a-z]+|\d{1,2})\2(\d{2}|\d{4})$')
        .firstMatch(s);
    if (match == null) return null;
    d = int.parse(match[1]!);
    final month = match[3]!;
    m =
        int.tryParse(month) ??
        (month.length >= 3 ? _months[month.substring(0, 3)] ?? 0 : 0);
    y = int.parse(match[4]!);
    if (y < 100) y += 2000;
  }
  final date = DateTime.utc(y, m, d);
  if (y < 1990 || y > 2100 || date.month != m || date.day != d) return null;
  return date.toIso8601String().substring(0, 10);
}

/// Jam dari "2026-12-26 14:28:53" menjadi "14:28".
String? parseTime(String text) {
  final match = RegExp(r'[T ]([01]?\d|2[0-3])[:.]([0-5]\d)').firstMatch(text);
  if (match == null) return null;
  return '${match[1]!.padLeft(2, '0')}:${match[2]}';
}

/// Perubahan saldo per rekening (kunci huruf kecil) dari baris-baris ini.
Map<String, int> netChange(Iterable<ImportRow> rows) {
  final net = <String, int>{};
  void add(String name, int amount) =>
      net.update(_clean(name), (v) => v + amount, ifAbsent: () => amount);
  for (final row in rows) {
    if (row.kind == TxKind.expense) {
      add(row.account, -row.amount);
    } else if (row.kind == TxKind.transfer) {
      add(row.account, -row.amount);
      add(row.target, row.amount);
    } else {
      add(row.account, row.amount);
    }
  }
  return net;
}

/// Baris saldo awal agar saldo akhir sama dengan [current]. Rekening yang
/// sudah punya baris saldo awal dilewati. [negative] berisi rekening yang
/// saldo awalnya akan minus, artinya ada transaksi yang belum tercatat.
({List<ImportRow> rows, List<String> negative}) openingRows(
  List<ImportRow> rows,
  Map<String, int> current,
) {
  final result = <ImportRow>[];
  final negative = <String>[];
  if (rows.isEmpty) return (rows: result, negative: negative);
  final net = netChange(rows);
  final first = rows
      .map((r) => r.date)
      .reduce((a, b) => a.compareTo(b) <= 0 ? a : b);
  final done = {
    for (final r in rows)
      if (r.kind == TxKind.openingBalance) _clean(r.account),
  };
  for (final e in current.entries) {
    if (done.contains(_clean(e.key))) continue;
    final opening = e.value - (net[_clean(e.key)] ?? 0);
    if (opening < 0) {
      negative.add(e.key);
    } else if (opening > 0) {
      result.add(
        ImportRow(
          line: -result.length - 1,
          date: first,
          time: '00:00',
          kind: TxKind.openingBalance,
          amount: opening,
          account: e.key,
        ),
      );
    }
  }
  return (rows: result, negative: negative);
}

/// Rupiah bulat, boleh bertanda. "Rp 1.500.000", "1,500,000", "50.000,00".
int? parseMoney(String text) {
  var s = text.replaceAll(RegExp(r'rp|idr|\s', caseSensitive: false), '');
  var negative = false;
  if (s.startsWith('(') && s.endsWith(')')) {
    negative = true;
    s = s.substring(1, s.length - 1);
  }
  if (s.startsWith('-')) {
    negative = !negative;
    s = s.substring(1);
  }
  // Bagian sen hanya boleh nol. Angka mentah Excel bisa berbentuk "50000.0".
  s = s.replaceFirst(RegExp(r'[.,]0{1,2}$|,-$'), '');
  final grouped = RegExp(r'^\d{1,3}([.,])\d{3}(\1\d{3})*$');
  if (!RegExp(r'^\d+$').hasMatch(s) && !grouped.hasMatch(s)) return null;
  final value = int.tryParse(s.replaceAll(RegExp(r'[.,]'), ''));
  if (value == null || value > maxAmount) return null;
  return negative ? -value : value;
}

TxKind? parseKind(String text) => switch (_clean(text)) {
  'pemasukan' || 'masuk' || 'income' => TxKind.income,
  'pengeluaran' || 'keluar' || 'expense' => TxKind.expense,
  'transfer' || 'pindah' => TxKind.transfer,
  'saldo awal' || 'opening balance' => TxKind.openingBalance,
  _ => null,
};

enum RowProblem { date, amount, kind, account, category, target }

class Parsed {
  const Parsed(this.rows, this.problems);
  final List<ImportRow> rows;

  /// Nomor baris di file beserta masalahnya.
  final List<(int, RowProblem)> problems;
}

Parsed parseRows(
  List<List<String>> sheet,
  int header,
  Map<Field, int> mapping, {
  required String defaultAccount,
  required String otherIncome,
  required String otherExpense,
}) {
  final rows = <ImportRow>[];
  final problems = <(int, RowProblem)>[];
  for (var i = header + 1; i < sheet.length; i++) {
    final cells = sheet[i];
    if (cells.every((c) => c.trim().isEmpty)) continue;
    String cell(Field f) {
      final column = mapping[f];
      return column == null || column >= cells.length
          ? ''
          : cells[column].trim();
    }

    void problem(RowProblem p) => problems.add((i + 1, p));

    final date = parseDate(cell(Field.date));
    if (date == null) {
      problem(RowProblem.date);
      continue;
    }

    var kind = parseKind(cell(Field.kind));
    if (cell(Field.kind).isNotEmpty && kind == null) {
      problem(RowProblem.kind);
      continue;
    }

    int? amount;
    if (cell(Field.amount).isNotEmpty) {
      amount = parseMoney(cell(Field.amount));
      // Tanpa kolom jenis, tanda menentukan arah.
      if (amount != null && kind == null) {
        kind = amount < 0 ? TxKind.expense : TxKind.income;
        amount = amount.abs();
      }
    } else {
      final income = parseMoney(cell(Field.income)) ?? 0;
      final expense = parseMoney(cell(Field.expense)) ?? 0;
      if ((income != 0) != (expense != 0)) {
        amount = income != 0 ? income : expense;
        kind ??= income != 0 ? TxKind.income : TxKind.expense;
      }
    }
    if (amount == null || amount <= 0 || kind == null) {
      problem(RowProblem.amount);
      continue;
    }

    final account = cell(Field.account).isEmpty
        ? defaultAccount
        : cell(Field.account);
    if (account.isEmpty) {
      problem(RowProblem.account);
      continue;
    }
    var category = '';
    var target = '';
    if (kind == TxKind.transfer) {
      target = cell(Field.target);
      if (target.isEmpty || _clean(target) == _clean(account)) {
        problem(RowProblem.target);
        continue;
      }
    } else if (kind != TxKind.openingBalance) {
      category = cell(Field.category);
      if (category.isEmpty) {
        category = kind == TxKind.income ? otherIncome : otherExpense;
      }
    }
    rows.add(
      ImportRow(
        line: i + 1,
        date: date,
        time: parseTime(cell(Field.date)),
        kind: kind,
        amount: amount,
        account: account,
        category: category,
        target: target,
        description: cell(Field.description),
      ),
    );
  }
  return Parsed(rows, problems);
}
