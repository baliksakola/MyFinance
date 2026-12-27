import 'package:drift/drift.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';

import 'categories.dart';
import 'database.dart';
import 'repository.dart';

class AccountFlow {
  const AccountFlow(this.name, this.moneyIn, this.moneyOut, this.closing);
  final String name;
  final int moneyIn;
  final int moneyOut;

  /// Saldo pada akhir periode.
  final int closing;
}

class Report {
  const Report({
    required this.income,
    required this.expense,
    required this.cashIn,
    required this.cashOut,
    required this.incomeByCategory,
    required this.expenseByCategory,
    required this.accounts,
    required this.assets,
    required this.liabilities,
  });

  final int income;
  final int expense;

  /// Uang yang masuk dan keluar dari seluruh rekening; transfer antar
  /// rekening sendiri tidak terhitung.
  final int cashIn;
  final int cashOut;

  /// Terbesar lebih dulu.
  final List<(String, int)> incomeByCategory;
  final List<(String, int)> expenseByCategory;
  final List<AccountFlow> accounts;

  /// Posisi pada akhir periode.
  final int assets;
  final int liabilities;

  int get netWorth => assets - liabilities;

  /// Null jika tidak ada pemasukan.
  int? get expenseRatio =>
      income <= 0 ? null : (expense * 100 / income).round();
}

extension LedgerReports on LedgerRepository {
  /// Dihitung dari jurnal, sehingga sama dengan angka di beranda.
  /// Filter rekening, kategori, dan jenis berlaku untuk pemasukan, pengeluaran,
  /// dan arus kas; posisi saldo selalu mencakup semuanya.
  Future<Report> report(
    String start,
    String end, {
    String? accountId,
    String? categoryId,
    TxKind? kind,
  }) => db.transaction(() async {
    final ledgers = {
      for (final l in await db.select(db.ledgerAccounts).get()) l.id: l,
    };
    final accounts = await db.select(db.accounts).get();
    final own = {for (final a in accounts) a.ledgerAccountId};
    final rows = await (db.select(db.journalLines).join([
      innerJoin(
        db.journalEntries,
        db.journalEntries.id.equalsExp(db.journalLines.entryId),
      ),
      innerJoin(
        db.transactions,
        db.transactions.id.equalsExp(db.journalEntries.transactionId),
      ),
    ])..where(db.journalEntries.date.isSmallerOrEqualValue(end))).get();

    // Filter kategori induk mencakup subkategorinya.
    final family = categoryId == null
        ? null
        : (await categoryFamilies())[categoryId] ?? {categoryId};
    final all = <String, List<Line>>{};
    final category = <String, List<Line>>{};
    final moved = <String, List<Line>>{};
    // Dijumlahkan per transaksi agar pembatalan saling meniadakan.
    final cash = <String, int>{};
    for (final row in rows) {
      final line = row.readTable(db.journalLines);
      final entry = row.readTable(db.journalEntries);
      final tx = row.readTable(db.transactions);
      final value = Line(line.ledgerAccountId, line.side, line.amount);
      (all[line.ledgerAccountId] ??= []).add(value);
      if (entry.date.compareTo(start) < 0) continue;
      final mine = own.contains(line.ledgerAccountId);
      if (mine) (moved[line.ledgerAccountId] ??= []).add(value);

      final sides = {tx.debitLedgerAccountId, tx.creditLedgerAccountId};
      if (accountId != null && !sides.contains(accountId)) continue;
      if (family != null && !sides.any(family.contains)) continue;
      if (kind != null && tx.kind != kind) continue;
      final type = ledgers[line.ledgerAccountId]!.type;
      if (type == LedgerType.income || type == LedgerType.expense) {
        (category[line.ledgerAccountId] ??= []).add(value);
      }
      if (mine && (accountId == null || line.ledgerAccountId == accountId)) {
        final change = line.side == Side.debit ? line.amount : -line.amount;
        cash[tx.id] = (cash[tx.id] ?? 0) + change;
      }
    }

    int balance(String id, Map<String, List<Line>> from) =>
        balanceOf(ledgers[id]!.type, from[id] ?? const []);
    List<(String, int)> breakdown(LedgerType type) => [
      for (final id in category.keys)
        if (ledgers[id]!.type == type && balance(id, category) != 0)
          (ledgers[id]!.name, balance(id, category)),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    int sum(Iterable<int> values) => values.fold(0, checkedAdd);
    int position(LedgerType type) => sum([
      for (final l in ledgers.values)
        if (l.type == type) balance(l.id, all),
    ]);

    final income = breakdown(LedgerType.income);
    final expense = breakdown(LedgerType.expense);
    final flows = <AccountFlow>[];
    for (final a in accounts) {
      var moneyIn = 0;
      var moneyOut = 0;
      for (final l in moved[a.ledgerAccountId] ?? const <Line>[]) {
        if (l.side == Side.debit) {
          moneyIn += l.amount;
        } else {
          moneyOut += l.amount;
        }
      }
      final closing = balance(a.ledgerAccountId, all);
      if (moneyIn != 0 || moneyOut != 0 || closing != 0) {
        flows.add(AccountFlow(a.name, moneyIn, moneyOut, closing));
      }
    }
    return Report(
      income: sum(income.map((e) => e.$2)),
      expense: sum(expense.map((e) => e.$2)),
      cashIn: sum(cash.values.where((v) => v > 0)),
      cashOut: -sum(cash.values.where((v) => v < 0)),
      incomeByCategory: income,
      expenseByCategory: expense,
      accounts: flows,
      assets: position(LedgerType.asset),
      liabilities: position(LedgerType.liability),
    );
  });
}
