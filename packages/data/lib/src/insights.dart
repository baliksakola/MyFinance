import 'reports.dart';
import 'repository.dart';

/// Kategori ditandai jika naik minimal sekian persen.
const spendingIncreasePercent = 20;

class CategoryIncrease {
  const CategoryIncrease(this.name, this.previous, this.current);
  final String name;
  final int previous;
  final int current;

  int get percent => ((current - previous) * 100 / previous).floor();
}

class SpendingInsight {
  const SpendingInsight({
    required this.start,
    required this.end,
    required this.previousStart,
    required this.previousEnd,
    required this.current,
    required this.previous,
    required this.increases,
  });

  final String start;
  final String end;
  final String previousStart;
  final String previousEnd;

  /// Total pengeluaran kedua periode.
  final int current;
  final int previous;

  /// Kenaikan nominal terbesar lebih dulu. Kategori tanpa pengeluaran pada
  /// periode pembanding tidak dihitung persentasenya.
  final List<CategoryIncrease> increases;

  /// Tanpa pengeluaran pembanding tidak ada yang bisa disimpulkan.
  bool get hasEnoughData => previous > 0;
}

extension LedgerInsights on LedgerRepository {
  /// Membandingkan tanggal 1 sampai [today] (YYYY-MM-DD) dengan rentang yang
  /// sama bulan lalu. Pada hari terakhir bulan, bulan lalu dihitung penuh.
  Future<SpendingInsight> spendingInsight(String today) => db.transaction(
    () async {
      final d = DateTime.parse('${today}T00:00:00Z');
      String iso(DateTime v) => v.toIso8601String().substring(0, 10);
      final start = DateTime.utc(d.year, d.month);
      final previousStart = DateTime.utc(d.year, d.month - 1);
      final previousLast = DateTime.utc(d.year, d.month, 0).day;
      final monthEnd = DateTime.utc(d.year, d.month + 1, 0).day == d.day;
      final previousEnd = DateTime.utc(
        d.year,
        d.month - 1,
        monthEnd || d.day > previousLast ? previousLast : d.day,
      );

      final now = await report(iso(start), today);
      final before = await report(iso(previousStart), iso(previousEnd));
      final old = {
        for (final (name, amount) in before.expenseByCategory) name: amount,
      };
      final increases =
          [
            for (final (name, amount) in now.expenseByCategory)
              if ((old[name] ?? 0) > 0 &&
                  amount * 100 >= old[name]! * (100 + spendingIncreasePercent))
                CategoryIncrease(name, old[name]!, amount),
          ]..sort(
            (a, b) =>
                (b.current - b.previous).compareTo(a.current - a.previous),
          );
      return SpendingInsight(
        start: iso(start),
        end: today,
        previousStart: iso(previousStart),
        previousEnd: iso(previousEnd),
        current: now.expense,
        previous: before.expense,
        increases: increases,
      );
    },
  );
}
