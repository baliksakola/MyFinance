import 'package:drift/drift.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:uuid/uuid.dart';

import 'categories.dart';
import 'database.dart';
import 'repository.dart';

enum BudgetPeriod { daily, weekly, monthly, yearly, custom }

String _iso(DateTime d) => d.toIso8601String().substring(0, 10);
DateTime _utc(String d) => DateTime.parse('${d}T00:00:00Z');

/// Rentang periode (termasuk kedua ujung) yang memuat [date]. Minggu mulai
/// Senin. Untuk [BudgetPeriod.custom] rentang ditentukan pengguna.
(String, String) periodRange(BudgetPeriod period, String date) {
  final d = _utc(date);
  final (start, end) = switch (period) {
    BudgetPeriod.daily || BudgetPeriod.custom => (d, d),
    BudgetPeriod.weekly => (
      DateTime.utc(d.year, d.month, d.day - d.weekday + 1),
      DateTime.utc(d.year, d.month, d.day - d.weekday + 7),
    ),
    BudgetPeriod.monthly => (
      DateTime.utc(d.year, d.month),
      DateTime.utc(d.year, d.month + 1, 0),
    ),
    BudgetPeriod.yearly => (DateTime.utc(d.year), DateTime.utc(d.year, 12, 31)),
  };
  return (_iso(start), _iso(end));
}

/// Periode tepat setelah anggaran ini.
(String, String) nextRange(BudgetPeriod period, String start, String end) {
  final after = _utc(end).add(const Duration(days: 1));
  if (period != BudgetPeriod.custom) return periodRange(period, _iso(after));
  final length = _utc(end).difference(_utc(start));
  return (_iso(after), _iso(after.add(length)));
}

class BudgetStatus {
  const BudgetStatus(this.budget, this.name, this.spent);
  final BudgetRow budget;

  /// Null untuk anggaran keseluruhan.
  final String? name;
  final int spent;

  int get remaining => budget.amount - spent;
  int get percent => (spent * 100 / budget.amount).floor();
  bool get over => spent > budget.amount;
  bool get near => !over && percent >= 80;
}

extension LedgerBudgets on LedgerRepository {
  /// Menolak anggaran yang tumpang tindih untuk kategori yang sama, agar
  /// tidak ada hitungan ganda. Anggaran keseluruhan dihitung terpisah.
  Future<void> createBudget({
    required String? categoryId,
    required int amount,
    required BudgetPeriod period,
    required String start,
    required String end,
  }) => db.transaction(() async {
    checkAmount(amount);
    if (end.compareTo(start) < 0) {
      throw const LedgerError('Tanggal akhir sebelum tanggal mulai.');
    }
    final same = db.select(db.budgets)
      ..where(
        (b) =>
            (categoryId == null
                ? b.categoryId.isNull()
                : b.categoryId.equals(categoryId)) &
            b.startDate.isSmallerOrEqualValue(end) &
            b.endDate.isBiggerOrEqualValue(start),
      );
    if ((await same.get()).isNotEmpty) {
      throw const LedgerError(
        'Sudah ada anggaran untuk kategori ini pada periode tersebut.',
      );
    }
    await db
        .into(db.budgets)
        .insert(
          BudgetsCompanion.insert(
            id: const Uuid().v4(),
            categoryId: Value(categoryId),
            amount: amount,
            period: period,
            startDate: start,
            endDate: end,
          ),
        );
  });

  Future<void> copyBudget(BudgetRow budget) {
    final (start, end) = nextRange(
      budget.period,
      budget.startDate,
      budget.endDate,
    );
    return createBudget(
      categoryId: budget.categoryId,
      amount: budget.amount,
      period: budget.period,
      start: start,
      end: end,
    );
  }

  Future<void> deleteBudget(String id) =>
      (db.delete(db.budgets)..where((b) => b.id.equals(id))).go();

  /// Realisasi dihitung dari jurnal beban, sehingga transfer tidak terhitung
  /// dan reversal otomatis mengoreksi. Terbaru lebih dulu.
  Future<List<BudgetStatus>> budgetStatuses() async {
    final budgets = await (db.select(
      db.budgets,
    )..orderBy([(b) => OrderingTerm.desc(b.startDate)])).get();
    final accounts = {
      for (final a in await db.select(db.ledgerAccounts).get()) a.id: a,
    };
    // Anggaran kategori induk mencakup subkategorinya.
    final families = await categoryFamilies();
    final result = <BudgetStatus>[];
    for (final budget in budgets) {
      final rows =
          await (db.select(db.journalLines).join([
                innerJoin(
                  db.journalEntries,
                  db.journalEntries.id.equalsExp(db.journalLines.entryId),
                ),
              ])..where(
                db.journalEntries.date.isBetweenValues(
                  budget.startDate,
                  budget.endDate,
                ),
              ))
              .get();
      final spent = balanceOf(LedgerType.expense, [
        for (final row in rows)
          if (row.readTable(db.journalLines) case final line
              when (budget.categoryId == null
                  ? accounts[line.ledgerAccountId]!.type == LedgerType.expense
                  : (families[budget.categoryId] ?? {budget.categoryId!})
                        .contains(line.ledgerAccountId)))
            Line(line.ledgerAccountId, line.side, line.amount),
      ]);
      result.add(
        BudgetStatus(budget, accounts[budget.categoryId]?.name, spent),
      );
    }
    return result;
  }
}
