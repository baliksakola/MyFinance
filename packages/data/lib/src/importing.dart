import 'package:drift/drift.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:uuid/uuid.dart';

import 'database.dart';
import 'queries.dart';
import 'repository.dart';

class ImportRow {
  const ImportRow({
    required this.line,
    required this.date,
    this.time,
    required this.kind,
    required this.amount,
    required this.account,
    this.category = '',
    this.target = '',
    this.description = '',
  });
  final int line;
  final String date;
  final String? time;

  /// income, expense, transfer, atau openingBalance.
  final TxKind kind;
  final int amount;
  final String account;
  final String category;
  final String target;
  final String description;
}

class ImportCheck {
  const ImportCheck(this.duplicates, this.newAccounts, this.newCategories);

  /// Nomor baris yang mirip transaksi lain.
  final Set<int> duplicates;
  final List<String> newAccounts;
  final List<String> newCategories;
}

class BatchInfo {
  const BatchInfo(this.batch, this.drafts, this.posted, this.total);
  final ImportBatchRow batch;
  final int drafts;
  final int posted;
  final int total;
}

/// Tebakan jenis rekening dari namanya.
AccountKind guessAccountKind(String name) {
  final n = name.toLowerCase();
  bool has(List<String> words) => words.any(n.contains);
  if (has(['pay', 'gopay', 'ovo', 'dana', 'linkaja']))
    return AccountKind.eWallet;
  if (has(['dompet', 'tunai', 'cash'])) return AccountKind.cash;
  if (has(['tabung'])) return AccountKind.savings;
  if (has([
    'bank', 'bca', 'bri', 'bni', 'mandiri', 'bjb', 'bsi', 'btn', 'cimb', //
    'krom', 'jago', 'jenius', 'wondr', 'wonder', 'neo', 'blu',
  ])) {
    return AccountKind.bank;
  }
  return AccountKind.other;
}

String _norm(String s) => s.trim().toLowerCase();

extension LedgerImport on LedgerRepository {
  Future<Map<String, String>> _accountIds() async => {
    for (final a in await db.select(db.accounts).get())
      _norm(a.name): a.ledgerAccountId,
  };

  /// Kunci: "jenis|nama".
  Future<Map<String, String>> _categoryIds() async {
    final types = {
      for (final l in await db.select(db.ledgerAccounts).get()) l.id: l.type,
    };
    return {
      for (final c in await db.select(db.categories).get())
        '${types[c.ledgerAccountId]!.name}|${_norm(c.name)}': c.ledgerAccountId,
    };
  }

  /// Duplikat: tanggal, jenis, nominal, akun, dan deskripsi sama, baik dengan
  /// transaksi yang masih berlaku maupun baris sebelumnya di file.
  Future<ImportCheck> checkImport(List<ImportRow> rows) async {
    final names = {
      for (final l in await db.select(db.ledgerAccounts).get()) l.id: l.name,
    };
    String key(
      String date,
      TxKind kind,
      int amount,
      String debit,
      String credit,
      String description,
    ) => [
      date,
      kind.name,
      amount,
      _norm(debit),
      _norm(credit),
      _norm(description),
    ].join('|');

    // Jam yang berbeda membedakan dua transaksi yang sama persis.
    final seen = <String, List<String?>>{};
    for (final t in await db.select(db.transactions).get()) {
      if (t.status != TxStatus.draft && t.status != TxStatus.posted) continue;
      seen
          .putIfAbsent(
            key(
              t.date,
              t.kind,
              t.amount,
              names[t.debitLedgerAccountId]!,
              names[t.creditLedgerAccountId]!,
              t.description,
            ),
            () => [],
          )
          .add(t.time);
    }
    final accounts = await _accountIds();
    final categories = await _categoryIds();
    final newAccounts = <String, String>{};
    final newCategories = <String, String>{};
    final duplicates = <int>{};

    for (final row in rows) {
      for (final name in [row.account, row.target]) {
        if (name.isNotEmpty && !accounts.containsKey(_norm(name))) {
          newAccounts.putIfAbsent(_norm(name), () => name.trim());
        }
      }
      if (row.category.isNotEmpty) {
        final id = '${row.kind.name}|${_norm(row.category)}';
        if (!categories.containsKey(id)) {
          newCategories.putIfAbsent(id, () => row.category.trim());
        }
      }
      final (debit, credit) = switch (row.kind) {
        TxKind.income => (row.account, row.category),
        TxKind.expense => (row.category, row.account),
        TxKind.transfer => (row.target, row.account),
        _ => (row.account, 'Saldo awal'),
      };
      final times = seen.putIfAbsent(
        key(row.date, row.kind, row.amount, debit, credit, row.description),
        () => [],
      );
      if (times.any((t) => t == null || row.time == null || t == row.time)) {
        duplicates.add(row.line);
      }
      times.add(row.time);
    }
    return ImportCheck(
      duplicates,
      newAccounts.values.toList(),
      newCategories.values.toList(),
    );
  }

  /// Menyimpan semua baris sebagai draft dalam satu batch. Atomik.
  Future<String> importDrafts(
    String fileName,
    List<ImportRow> rows,
  ) => db.transaction(() async {
    if (rows.isEmpty) throw const LedgerError('Tidak ada baris.');
    final check = await checkImport(rows);
    for (final name in check.newAccounts) {
      await createAccount(
        name: name,
        kind: guessAccountKind(name),
        date: rows.first.date,
      );
    }
    final categories = await _categoryIds();
    for (final row in rows) {
      if (row.category.isEmpty) continue;
      final id = '${row.kind.name}|${_norm(row.category)}';
      if (categories.containsKey(id)) continue;
      await createCategory(
        row.category.trim(),
        row.kind == TxKind.income ? LedgerType.income : LedgerType.expense,
      );
      categories[id] = (await _categoryIds())[id]!;
    }
    final accounts = await _accountIds();
    if (rows.any((r) => r.kind == TxKind.openingBalance)) {
      await ensureOpeningEquity();
    }

    final batchId = const Uuid().v4();
    await db
        .into(db.importBatches)
        .insert(
          ImportBatchesCompanion.insert(
            id: batchId,
            fileName: fileName,
            createdAt: DateTime.now().toUtc(),
          ),
        );
    for (final row in rows) {
      final account = accounts[_norm(row.account)]!;
      final category = categories['${row.kind.name}|${_norm(row.category)}'];
      final (debit, credit) = switch (row.kind) {
        TxKind.income => (account, category!),
        TxKind.expense => (category!, account),
        TxKind.transfer => (accounts[_norm(row.target)]!, account),
        TxKind.openingBalance => (account, openingEquityId),
        _ => throw const LedgerError('Jenis tidak bisa diimpor.'),
      };
      final id = await createDraft(
        kind: row.kind,
        amount: row.amount,
        debitLedgerAccountId: debit,
        creditLedgerAccountId: credit,
        date: row.date,
        time: row.time,
        description: row.description,
      );
      await db
          .into(db.importItems)
          .insert(
            ImportItemsCompanion.insert(transactionId: id, batchId: batchId),
          );
    }
    return batchId;
  });

  Future<List<TransactionRow>> _batchTransactions(String batchId) async {
    final query = db.select(db.transactions).join([
      innerJoin(
        db.importItems,
        db.importItems.transactionId.equalsExp(db.transactions.id),
      ),
    ])..where(db.importItems.batchId.equals(batchId));
    return [for (final r in await query.get()) r.readTable(db.transactions)];
  }

  Future<void> postBatch(String batchId) => db.transaction(() async {
    for (final t in await _batchTransactions(batchId)) {
      if (t.status == TxStatus.draft) await post(t.id);
    }
  });

  /// Draft dibatalkan; yang sudah diposting dibalik lewat reversal.
  Future<void> cancelBatch(String batchId) => db.transaction(() async {
    for (final t in await _batchTransactions(batchId)) {
      if (t.status == TxStatus.draft) await cancelDraft(t.id);
      if (t.status == TxStatus.posted) await reverse(t.id);
    }
  });

  /// Terbaru lebih dulu.
  Future<List<BatchInfo>> importBatches() async {
    final batches = await (db.select(
      db.importBatches,
    )..orderBy([(b) => OrderingTerm.desc(b.createdAt)])).get();
    return [
      for (final batch in batches)
        await () async {
          final rows = await _batchTransactions(batch.id);
          int count(TxStatus s) => rows.where((t) => t.status == s).length;
          return BatchInfo(
            batch,
            count(TxStatus.draft),
            count(TxStatus.posted),
            rows.length,
          );
        }(),
    ];
  }
}
