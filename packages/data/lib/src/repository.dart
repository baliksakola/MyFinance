import 'package:drift/drift.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:uuid/uuid.dart';

import 'database.dart';
import 'tags.dart';

const openingEquityId = 'equity:opening-balance';

/// Satu-satunya pintu untuk menulis ke ledger. Setiap operasi atomik.
class LedgerRepository {
  LedgerRepository(this.db, {DateTime Function()? clock})
    : _now = clock ?? (() => DateTime.now().toUtc());

  final FinTrackDatabase db;
  final DateTime Function() _now;
  static const _uuid = Uuid();

  Future<String> createLedgerAccount(String name, LedgerType type) async {
    final id = _uuid.v4();
    await db
        .into(db.ledgerAccounts)
        .insert(LedgerAccountsCompanion.insert(id: id, name: name, type: type));
    return id;
  }

  /// Membuat rekening beserta jurnal saldo awalnya (jika ada).
  Future<AccountRow> createAccount({
    required String name,
    required AccountKind kind,
    required String date,
    int openingBalance = 0,
  }) => db.transaction(() async {
    if (openingBalance < 0) {
      throw const LedgerError('Saldo awal tidak boleh negatif.');
    }
    final ledgerId = await createLedgerAccount(name, LedgerType.asset);
    final id = _uuid.v4();
    await db
        .into(db.accounts)
        .insert(
          AccountsCompanion.insert(
            id: id,
            name: name,
            kind: kind,
            ledgerAccountId: ledgerId,
          ),
        );
    if (openingBalance > 0) {
      await ensureOpeningEquity();
      final txId = await createDraft(
        kind: TxKind.openingBalance,
        amount: openingBalance,
        debitLedgerAccountId: ledgerId,
        creditLedgerAccountId: openingEquityId,
        date: date,
      );
      await post(txId);
    }
    return (db.select(db.accounts)..where((a) => a.id.equals(id))).getSingle();
  });

  Future<void> ensureOpeningEquity() => db
      .into(db.ledgerAccounts)
      .insert(
        LedgerAccountsCompanion.insert(
          id: openingEquityId,
          name: 'Saldo awal',
          type: LedgerType.equity,
        ),
        mode: InsertMode.insertOrIgnore,
      );

  Future<String> createDraft({
    required TxKind kind,
    required int amount,
    required String debitLedgerAccountId,
    required String creditLedgerAccountId,
    required String date,
    String? time,
    String description = '',
    String? replacesId,
  }) => db.transaction(() async {
    _checkDate(date);
    // Validasi akun dan nominal sejak draft.
    await _lines(kind, amount, debitLedgerAccountId, creditLedgerAccountId);
    final id = _uuid.v4();
    final now = _now();
    await db
        .into(db.transactions)
        .insert(
          TransactionsCompanion.insert(
            id: id,
            kind: kind,
            status: TxStatus.draft,
            amount: amount,
            debitLedgerAccountId: debitLedgerAccountId,
            creditLedgerAccountId: creditLedgerAccountId,
            date: date,
            time: Value(time),
            description: Value(description),
            replacesId: Value(replacesId),
            createdAt: now,
            updatedAt: now,
          ),
        );
    return id;
  });

  Future<void> cancelDraft(String id) => db.transaction(() async {
    final tx = await transaction(id);
    await _setStatus(tx, TxStatus.cancelled);
  });

  Future<void> post(String id) => db.transaction(() async {
    final tx = await transaction(id);
    if (tx.replacesId != null) {
      throw const LedgerError('Transaksi pengganti diposting lewat replace.');
    }
    await _post(tx);
  });

  /// Membalik dampak transaksi posted.
  Future<void> reverse(String id) => db.transaction(() async {
    await _reverse(await transaction(id), TxStatus.reversed);
  });

  /// Koreksi: reversal transaksi lama dan posting penggantinya sekaligus.
  Future<String> replace(
    String id, {
    required int amount,
    required String debitLedgerAccountId,
    required String creditLedgerAccountId,
    required String date,
    String description = '',
  }) => db.transaction(() async {
    final old = await transaction(id);
    await _reverse(old, TxStatus.replaced);
    final newId = await createDraft(
      kind: old.kind,
      amount: amount,
      debitLedgerAccountId: debitLedgerAccountId,
      creditLedgerAccountId: creditLedgerAccountId,
      date: date,
      time: old.time,
      description: description,
      replacesId: id,
    );
    await copyTags(id, newId);
    await _post(await transaction(newId));
    return newId;
  });

  Future<TransactionRow> transaction(String id) =>
      (db.select(db.transactions)..where((t) => t.id.equals(id))).getSingle();

  /// Saldo selalu dihitung dari jurnal.
  Future<int> balance(String ledgerAccountId) async {
    final account = await _ledgerAccount(ledgerAccountId);
    final rows = await (db.select(
      db.journalLines,
    )..where((l) => l.ledgerAccountId.equals(ledgerAccountId))).get();
    return balanceOf(
      account.type,
      rows.map((r) => Line(r.ledgerAccountId, r.side, r.amount)),
    );
  }

  /// Aset (termasuk piutang) dikurangi kewajiban.
  Future<int> netWorth() async {
    var total = 0;
    for (final account in await db.select(db.ledgerAccounts).get()) {
      if (account.type == LedgerType.asset) {
        total = checkedAdd(total, await balance(account.id));
      } else if (account.type == LedgerType.liability) {
        total = checkedAdd(total, -await balance(account.id));
      }
    }
    return total;
  }

  Future<LedgerAccountRow> _ledgerAccount(String id) async {
    final row = await (db.select(
      db.ledgerAccounts,
    )..where((a) => a.id.equals(id))).getSingleOrNull();
    if (row == null) throw const LedgerError('Akun ledger tidak ditemukan.');
    return row;
  }

  Future<List<Line>> _lines(
    TxKind kind,
    int amount,
    String debitId,
    String creditId,
  ) async {
    final debit = await _ledgerAccount(debitId);
    final credit = await _ledgerAccount(creditId);
    return buildLines(
      kind: kind,
      amount: amount,
      debit: LedgerRef(debit.id, debit.type),
      credit: LedgerRef(credit.id, credit.type),
    );
  }

  Future<void> _post(TransactionRow tx) async {
    await _setStatus(tx, TxStatus.posted);
    final lines = await _lines(
      tx.kind,
      tx.amount,
      tx.debitLedgerAccountId,
      tx.creditLedgerAccountId,
    );
    await _writeEntry(tx.id, tx.date, lines);
    await _checkDebtBalances(tx);
  }

  /// Sisa utang atau piutang tidak boleh minus, baik karena bayar berlebih
  /// maupun karena pencatatan awal dibalik setelah ada pembayaran.
  Future<void> _checkDebtBalances(TransactionRow tx) async {
    for (final id in [tx.debitLedgerAccountId, tx.creditLedgerAccountId]) {
      final account = await _ledgerAccount(id);
      final isDebt =
          account.type == LedgerType.liability ||
          (await (db.select(
            db.debts,
          )..where((d) => d.ledgerAccountId.equals(id))).get()).isNotEmpty;
      if (isDebt && await balance(id) < 0) {
        throw const LedgerError('Pembayaran melebihi sisa utang atau piutang.');
      }
    }
  }

  Future<void> _reverse(TransactionRow tx, TxStatus next) async {
    await _setStatus(tx, next);
    final entry =
        await (db.select(db.journalEntries)..where(
              (e) => e.transactionId.equals(tx.id) & e.reversesEntryId.isNull(),
            ))
            .getSingle();
    final rows = await (db.select(
      db.journalLines,
    )..where((l) => l.entryId.equals(entry.id))).get();
    // Tanggal jurnal asal dipakai agar laporan periode itu ikut terkoreksi.
    await _writeEntry(
      tx.id,
      entry.date,
      reverseLines([
        for (final r in rows) Line(r.ledgerAccountId, r.side, r.amount),
      ]),
      reverses: entry.id,
    );
    await _checkDebtBalances(tx);
  }

  Future<void> _writeEntry(
    String txId,
    String date,
    List<Line> lines, {
    String? reverses,
  }) async {
    checkBalanced(lines);
    final entryId = _uuid.v4();
    await db
        .into(db.journalEntries)
        .insert(
          JournalEntriesCompanion.insert(
            id: entryId,
            transactionId: txId,
            reversesEntryId: Value(reverses),
            date: date,
            createdAt: _now(),
          ),
        );
    for (final line in lines) {
      await db
          .into(db.journalLines)
          .insert(
            JournalLinesCompanion.insert(
              entryId: entryId,
              ledgerAccountId: line.ledgerAccountId,
              side: line.side,
              amount: line.amount,
            ),
          );
    }
  }

  Future<void> _setStatus(TransactionRow tx, TxStatus next) async {
    checkTransition(tx.status, next);
    await (db.update(db.transactions)..where((t) => t.id.equals(tx.id))).write(
      TransactionsCompanion(status: Value(next), updatedAt: Value(_now())),
    );
  }

  void _checkDate(String date) {
    final parsed = DateTime.tryParse('${date}T00:00:00Z');
    if (parsed == null || !parsed.toIso8601String().startsWith(date)) {
      throw const LedgerError('Tanggal harus berformat YYYY-MM-DD.');
    }
  }
}
