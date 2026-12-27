import 'package:drift/drift.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';

import 'budgets.dart' show BudgetPeriod;
import 'debts.dart' show DebtType;
import 'recurring.dart' show Frequency;

part 'database.g.dart';

@DataClassName('BudgetRow')
class Budgets extends Table {
  TextColumn get id => text()();

  /// Akun ledger kategori; null berarti semua pengeluaran.
  TextColumn get categoryId =>
      text().nullable().references(LedgerAccounts, #id)();
  IntColumn get amount =>
      integer().check(const CustomExpression<bool>('amount > 0'))();
  TextColumn get period => textEnum<BudgetPeriod>()();
  TextColumn get startDate => text()();
  TextColumn get endDate => text()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Bagan akun internal. Terpisah dari rekening yang dilihat pengguna.
@DataClassName('LedgerAccountRow')
class LedgerAccounts extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get type => textEnum<LedgerType>()();

  @override
  Set<Column> get primaryKey => {id};
}

enum AccountKind { cash, bank, eWallet, savings, other }

/// Rekening pengguna (BCA, tunai, DANA, ...).
@DataClassName('AccountRow')
class Accounts extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get kind => textEnum<AccountKind>()();
  TextColumn get ledgerAccountId =>
      text().unique().references(LedgerAccounts, #id)();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('CategoryRow')
class Categories extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get parentId => text().nullable().references(Categories, #id)();

  /// Kunci ikon dan indeks warna pilihan pengguna; null berarti bawaan.
  TextColumn get icon => text().nullable()();
  IntColumn get color => integer().nullable()();
  TextColumn get ledgerAccountId =>
      text().unique().references(LedgerAccounts, #id)();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('TransactionRow')
class Transactions extends Table {
  TextColumn get id => text()();
  TextColumn get kind => textEnum<TxKind>()();
  TextColumn get status => textEnum<TxStatus>()();
  IntColumn get amount =>
      integer().check(const CustomExpression<bool>('amount > 0'))();
  TextColumn get debitLedgerAccountId =>
      text().references(LedgerAccounts, #id)();
  TextColumn get creditLedgerAccountId =>
      text().references(LedgerAccounts, #id)();

  /// Tanggal kalender (YYYY-MM-DD), dibedakan dari timestamp.
  TextColumn get date => text()();

  /// Jam kejadian (HH:MM), jika diketahui.
  TextColumn get time => text().nullable()();
  TextColumn get description => text().withDefault(const Constant(''))();

  /// Diisi pada transaksi pengganti.
  TextColumn get replacesId =>
      text().nullable().unique().references(Transactions, #id)();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('JournalEntryRow')
class JournalEntries extends Table {
  TextColumn get id => text()();
  TextColumn get transactionId => text().references(Transactions, #id)();

  /// Unik: satu jurnal tidak bisa direversal dua kali.
  TextColumn get reversesEntryId =>
      text().nullable().unique().references(JournalEntries, #id)();
  TextColumn get date => text()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('JournalLineRow')
class JournalLines extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get entryId => text().references(JournalEntries, #id)();
  TextColumn get ledgerAccountId => text().references(LedgerAccounts, #id)();
  TextColumn get side => textEnum<Side>()();
  IntColumn get amount =>
      integer().check(const CustomExpression<bool>('amount > 0'))();
}

@DataClassName('ImportBatchRow')
class ImportBatches extends Table {
  TextColumn get id => text()();
  TextColumn get fileName => text()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Transaksi yang berasal dari suatu batch impor.
@DataClassName('ImportItemRow')
class ImportItems extends Table {
  TextColumn get transactionId => text().references(Transactions, #id)();
  TextColumn get batchId => text().references(ImportBatches, #id)();

  @override
  Set<Column> get primaryKey => {transactionId};
}

@DataClassName('DebtRow')
class Debts extends Table {
  TextColumn get id => text()();
  TextColumn get type => textEnum<DebtType>()();
  TextColumn get party => text()();
  TextColumn get ledgerAccountId =>
      text().unique().references(LedgerAccounts, #id)();
  TextColumn get startDate => text()();

  /// Jatuh tempo pertama (atau satu-satunya).
  TextColumn get dueDate => text().nullable()();
  IntColumn get installments => integer()();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Transaksi milik suatu utang atau piutang, termasuk bunganya.
@DataClassName('DebtEntryRow')
class DebtEntries extends Table {
  TextColumn get transactionId => text().references(Transactions, #id)();
  TextColumn get debtId => text().references(Debts, #id)();

  @override
  Set<Column> get primaryKey => {transactionId};
}

@DataClassName('RecurringRuleRow')
class RecurringRules extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get kind => textEnum<TxKind>()();

  /// Null berarti nominal berubah-ubah dan diisi saat konfirmasi.
  IntColumn get amount => integer().nullable()();
  BoolColumn get allowOverride => boolean()();
  TextColumn get accountId => text().references(LedgerAccounts, #id)();

  /// Kategori, atau rekening tujuan untuk transfer.
  TextColumn get otherId => text().references(LedgerAccounts, #id)();
  TextColumn get frequency => textEnum<Frequency>()();
  IntColumn get interval => integer()();
  TextColumn get startDate => text()();

  /// Jadwal terakhir yang mungkin; null berarti tanpa batas.
  TextColumn get endDate => text().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Hanya occurrence yang sudah ditindak (diposting, dilewati, atau ditunda).
@DataClassName('OccurrenceRow')
class RecurringOccurrences extends Table {
  TextColumn get ruleId => text().references(RecurringRules, #id)();
  TextColumn get dueDate => text()();
  TextColumn get movedTo => text().nullable()();
  BoolColumn get skipped => boolean()();
  TextColumn get transactionId =>
      text().nullable().unique().references(Transactions, #id)();

  @override
  Set<Column> get primaryKey => {ruleId, dueDate};
}

/// Template transaksi favorit; hanya mengisi formulir.
@DataClassName('TemplateRow')
class TransactionTemplates extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get kind => textEnum<TxKind>()();
  IntColumn get amount => integer().nullable()();
  TextColumn get accountId =>
      text().nullable().references(LedgerAccounts, #id)();

  /// Kategori, atau rekening tujuan untuk transfer.
  TextColumn get otherId => text().nullable().references(LedgerAccounts, #id)();
  TextColumn get description => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('TagRow')
class Tags extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().unique()();

  @override
  Set<Column> get primaryKey => {id};
}

class TransactionTags extends Table {
  TextColumn get transactionId =>
      text().references(Transactions, #id, onDelete: KeyAction.cascade)();
  TextColumn get tagId => text().references(Tags, #id)();

  @override
  Set<Column> get primaryKey => {transactionId, tagId};
}

@DriftDatabase(
  tables: [
    LedgerAccounts,
    Accounts,
    Categories,
    Transactions,
    JournalEntries,
    JournalLines,
    ImportBatches,
    ImportItems,
    Budgets,
    Debts,
    DebtEntries,
    RecurringRules,
    RecurringOccurrences,
    TransactionTemplates,
    Tags,
    TransactionTags,
  ],
)
class FinTrackDatabase extends _$FinTrackDatabase {
  FinTrackDatabase(super.executor);

  @override
  int get schemaVersion => 9;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await customStatement('CREATE INDEX idx_tx_date ON transactions (date)');
      await customStatement(
        'CREATE INDEX idx_tx_status ON transactions (status)',
      );
      await customStatement(
        'CREATE INDEX idx_line_account ON journal_lines (ledger_account_id)',
      );
      await customStatement(
        'CREATE INDEX idx_line_entry ON journal_lines (entry_id)',
      );
      // Jurnal tidak boleh diubah atau dihapus.
      for (final table in ['journal_entries', 'journal_lines']) {
        for (final action in ['UPDATE', 'DELETE']) {
          await customStatement(
            'CREATE TRIGGER ${table}_no_${action.toLowerCase()} '
            'BEFORE $action ON $table '
            "BEGIN SELECT RAISE(ABORT, 'jurnal tidak boleh diubah'); END",
          );
        }
      }
    },
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.createTable(importBatches);
        await m.createTable(importItems);
      }
      if (from < 3) {
        await m.addColumn(transactions, transactions.time);
        await m.createTable(budgets);
      }
      if (from < 4) {
        await m.createTable(debts);
        await m.createTable(debtEntries);
      }
      if (from < 5) {
        await m.createTable(recurringRules);
        await m.createTable(recurringOccurrences);
      }
      if (from < 6) {
        await m.addColumn(categories, categories.icon);
        await m.addColumn(categories, categories.color);
      }
      if (from < 7) {
        await m.createTable(transactionTemplates);
      }
      // Sebelum versi 5 tabelnya baru dibuat di atas, sudah lengkap.
      if (from >= 5 && from < 8) {
        await m.addColumn(recurringRules, recurringRules.endDate);
      }
      if (from < 9) {
        await m.createTable(tags);
        await m.createTable(transactionTags);
      }
    },
    beforeOpen: (_) => customStatement('PRAGMA foreign_keys = ON'),
  );
}
