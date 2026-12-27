import 'package:drift/drift.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';

import 'budgets.dart';
import 'categories.dart';
import 'database.dart';
import 'debts.dart';
import 'recurring.dart';
import 'reports.dart';
import 'repository.dart';
import 'tags.dart';

class AccountBalance {
  const AccountBalance(this.account, this.balance);
  final AccountRow account;
  final int balance;
}

class CategoryInfo {
  const CategoryInfo(this.category, this.type);
  final CategoryRow category;
  final LedgerType type;
}

/// Ringkasan untuk tampilan. Semua angka dihitung dari jurnal.
class Snapshot {
  const Snapshot({
    required this.accounts,
    required this.categories,
    required this.transactions,
    required this.names,
    required this.income,
    required this.expense,
    required this.budgets,
    required this.debts,
    required this.recurring,
    required this.families,
    required this.cashFlow,
    required this.netWorth,
    this.tags = const {},
  });

  /// Nama tag per id transaksi.
  final Map<String, List<String>> tags;

  final List<DebtStatus> debts;
  final List<RecurringStatus> recurring;

  /// Akun ledger kategori beserta subkategorinya.
  final Map<String, Set<String>> families;

  /// Enam bulan terakhir, bulan berjalan di akhir.
  final List<MonthFlow> cashFlow;
  final int netWorth;

  final List<BudgetStatus> budgets;

  final List<AccountBalance> accounts;
  final List<CategoryInfo> categories;

  /// Terbaru lebih dulu.
  final List<TransactionRow> transactions;

  /// Nama per akun ledger.
  final Map<String, String> names;
  final int income;
  final int expense;

  int get totalBalance =>
      accounts.fold(0, (sum, a) => checkedAdd(sum, a.balance));
}

extension LedgerQueries on LedgerRepository {
  Future<void> createCategory(String name, LedgerType type) =>
      db.transaction(() async {
        if (type != LedgerType.income && type != LedgerType.expense) {
          throw const LedgerError('Kategori harus pemasukan atau pengeluaran.');
        }
        final ledgerId = await createLedgerAccount(name, type);
        await db
            .into(db.categories)
            .insert(
              CategoriesCompanion.insert(
                id: ledgerId,
                name: name,
                ledgerAccountId: ledgerId,
              ),
            );
      });

  /// Mengisi kategori bawaan hanya saat belum ada kategori sama sekali.
  Future<void> seedCategories({
    required List<String> income,
    required List<String> expense,
  }) => db.transaction(() async {
    if ((await db.select(db.categories).get()).isNotEmpty) return;
    for (final name in income) {
      await createCategory(name, LedgerType.income);
    }
    for (final name in expense) {
      await createCategory(name, LedgerType.expense);
    }
  });

  /// Memancarkan ringkasan baru setiap kali data berubah.
  /// [month] berformat YYYY-MM.
  Stream<Snapshot> watchSnapshot(String month) => db
      .customSelect(
        'SELECT 1',
        readsFrom: {
          db.ledgerAccounts,
          db.accounts,
          db.categories,
          db.transactions,
          db.journalEntries,
          db.journalLines,
          db.budgets,
          db.debts,
          db.debtEntries,
          db.recurringRules,
          db.recurringOccurrences,
          db.tags,
          db.transactionTags,
        },
      )
      .watch()
      .asyncMap((_) => snapshot(month));

  Future<Snapshot> snapshot(String month) => db.transaction(() async {
    final ledgers = await db.select(db.ledgerAccounts).get();
    final types = {for (final l in ledgers) l.id: l.type};

    final accounts = <AccountBalance>[];
    for (final a in await db.select(db.accounts).get()) {
      final amount = await balance(a.ledgerAccountId);
      // Rekening arsip yang bersaldo lagi ditampilkan agar uangnya terlihat.
      if (!a.isArchived || amount != 0) {
        accounts.add(AccountBalance(a, amount));
      }
    }

    final categories = [
      for (final c in await (db.select(
        db.categories,
      )..where((c) => c.isArchived.not())).get())
        CategoryInfo(c, types[c.ledgerAccountId]!),
    ];

    final rows = await (db.select(db.journalLines).join([
      innerJoin(
        db.journalEntries,
        db.journalEntries.id.equalsExp(db.journalLines.entryId),
      ),
    ])..where(db.journalEntries.date.like('$month-%'))).get();
    final lines = [for (final row in rows) row.readTable(db.journalLines)];
    int total(LedgerType type) => balanceOf(type, [
      for (final l in lines)
        if (types[l.ledgerAccountId] == type)
          Line(l.ledgerAccountId, l.side, l.amount),
    ]);

    return Snapshot(
      accounts: accounts,
      categories: categories,
      transactions:
          await (db.select(db.transactions)..orderBy([
                (t) => OrderingTerm.desc(t.date),
                (t) => OrderingTerm.desc(t.time),
                (t) => OrderingTerm.desc(t.createdAt),
              ]))
              .get(),
      names: {for (final l in ledgers) l.id: l.name},
      income: total(LedgerType.income),
      expense: total(LedgerType.expense),
      budgets: await budgetStatuses(),
      debts: await debtStatuses(),
      recurring: await recurringStatuses(),
      families: await categoryFamilies(),
      cashFlow: await monthlyCashFlow(month, 6),
      netWorth: await netWorth(),
      tags: await tagsByTransaction(),
    );
  });
}
