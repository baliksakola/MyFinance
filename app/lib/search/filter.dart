import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';

import '../format.dart';

enum Period { all, today, week, month, lastMonth, year, lastYear, custom }

/// Rentang (termasuk kedua ujung). Minggu mulai Senin. [Period.all] dan
/// [Period.custom] tanpa pilihan mencakup semua tanggal.
(String, String) periodDates(
  Period period,
  DateTime today, [
  (String, String)? custom,
]) {
  final y = today.year, m = today.month, d = today.day;
  final (start, end) = switch (period) {
    Period.today => (today, today),
    Period.week => (
      DateTime(y, m, d - today.weekday + 1),
      DateTime(y, m, d - today.weekday + 7),
    ),
    Period.month => (DateTime(y, m), DateTime(y, m + 1, 0)),
    Period.lastMonth => (DateTime(y, m - 1), DateTime(y, m, 0)),
    Period.year => (DateTime(y), DateTime(y, 12, 31)),
    Period.lastYear => (DateTime(y - 1), DateTime(y - 1, 12, 31)),
    Period.all || Period.custom => (DateTime(1900), DateTime(9999, 12, 31)),
  };
  if (period == Period.custom && custom != null) return custom;
  return (isoDate(start), isoDate(end));
}

class TxFilter {
  const TxFilter({
    this.query = '',
    this.period = Period.all,
    this.custom,
    this.accountId,
    this.categoryId,
    this.kind,
  });

  final String query;
  final Period period;
  final (String, String)? custom;
  final String? accountId;
  final String? categoryId;
  final TxKind? kind;

  /// Jumlah filter aktif di luar kata kunci.
  int get count => [
    period != Period.all,
    accountId != null,
    categoryId != null,
    kind != null,
  ].where((on) => on).length;

  TxFilter withQuery(String text) => TxFilter(
    query: text,
    period: period,
    custom: custom,
    accountId: accountId,
    categoryId: categoryId,
    kind: kind,
  );
}

/// Setiap kata harus cocok dengan catatan, nama rekening atau kategori, tag,
/// atau nominal. Titik pemisah ribuan diabaikan.
List<TransactionRow> filterTransactions(
  List<TransactionRow> transactions,
  Map<String, String> names,
  TxFilter filter,
  DateTime today, {
  Map<String, Set<String>> families = const {},
  Map<String, List<String>> tags = const {},
}) {
  final category = filter.categoryId;
  final family = category == null ? null : families[category] ?? {category};
  final (start, end) = periodDates(filter.period, today, filter.custom);
  final words = [
    for (final word in filter.query.toLowerCase().split(RegExp(r'\s+')))
      if (word.isNotEmpty)
        RegExp(r'^(rp)?[\d.,]+$').hasMatch(word)
            ? word.replaceAll(RegExp(r'rp|[.,]'), '')
            : word,
  ];
  return [
    for (final t in transactions)
      if (t.date.compareTo(start) >= 0 &&
          t.date.compareTo(end) <= 0 &&
          (filter.kind == null || t.kind == filter.kind) &&
          (filter.accountId == null ||
              t.debitLedgerAccountId == filter.accountId ||
              t.creditLedgerAccountId == filter.accountId) &&
          (family == null ||
              family.contains(t.debitLedgerAccountId) ||
              family.contains(t.creditLedgerAccountId)) &&
          words.every(
            [
              t.description,
              names[t.debitLedgerAccountId] ?? '',
              names[t.creditLedgerAccountId] ?? '',
              '${t.amount}',
              for (final tag in tags[t.id] ?? const <String>[]) '#$tag',
            ].join('\n').toLowerCase().contains,
          ))
        t,
  ];
}
