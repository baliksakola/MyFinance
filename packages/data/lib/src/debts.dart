import 'package:drift/drift.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:uuid/uuid.dart';

import 'database.dart';
import 'repository.dart';

/// [debt] = utang kita; [receivable] = piutang (orang berutang ke kita).
enum DebtType { debt, receivable }

enum DebtState { active, upcoming, overdue, partiallyPaid, paid }

const interestExpenseId = 'expense:interest';
const interestIncomeId = 'income:interest';

class Installment {
  const Installment(this.date, this.amount);
  final String date;
  final int amount;
}

/// Cicilan pokok bulanan dibagi rata; sisa pembagian masuk cicilan terakhir.
/// Tanggal yang tidak ada di suatu bulan dipindah ke akhir bulan.
List<Installment> installmentPlan(int principal, int count, String firstDue) {
  final first = DateTime.parse('${firstDue}T00:00:00Z');
  final each = principal ~/ count;
  return [
    for (var i = 0; i < count; i++)
      () {
        final lastDay = DateTime.utc(first.year, first.month + i + 1, 0).day;
        final date = DateTime.utc(
          first.year,
          first.month + i,
          first.day > lastDay ? lastDay : first.day,
        );
        return Installment(
          date.toIso8601String().substring(0, 10),
          i == count - 1 ? principal - each * (count - 1) : each,
        );
      }(),
  ];
}

class DebtStatus {
  const DebtStatus(this.debt, this.principal, this.remaining, this.history);
  final DebtRow debt;
  final int principal;
  final int remaining;

  /// Transaksi terkait, terbaru lebih dulu.
  final List<TransactionRow> history;

  int get paid => principal - remaining;

  List<Installment> get plan => debt.dueDate == null || principal <= 0
      ? const []
      : installmentPlan(principal, debt.installments, debt.dueDate!);

  /// Cicilan pertama yang belum tertutup pembayaran, beserta sisanya.
  Installment? get next {
    var covered = paid;
    for (final item in plan) {
      if (covered < item.amount) {
        return Installment(item.date, item.amount - covered);
      }
      covered -= item.amount;
    }
    return null;
  }

  DebtState state(String today) {
    if (remaining <= 0) return DebtState.paid;
    final due = next;
    if (due != null && due.date.compareTo(today) < 0) return DebtState.overdue;
    if (paid > 0) return DebtState.partiallyPaid;
    if (debt.startDate.compareTo(today) > 0) return DebtState.upcoming;
    return DebtState.active;
  }
}

extension LedgerDebts on LedgerRepository {
  Future<void> _link(String debtId, String transactionId) => db
      .into(db.debtEntries)
      .insert(
        DebtEntriesCompanion.insert(
          transactionId: transactionId,
          debtId: debtId,
        ),
      );

  Future<String> _postNew({
    required TxKind kind,
    required int amount,
    required String debit,
    required String credit,
    required String date,
    required String description,
  }) async {
    final id = await createDraft(
      kind: kind,
      amount: amount,
      debitLedgerAccountId: debit,
      creditLedgerAccountId: credit,
      date: date,
      description: description,
    );
    await post(id);
    return id;
  }

  /// [accountId] adalah akun ledger rekening tempat uang masuk atau keluar.
  /// Null untuk catatan yang sudah berjalan sebelum dicatat.
  Future<String> createDebt({
    required DebtType type,
    required String party,
    required int principal,
    required String startDate,
    String? accountId,
    String? dueDate,
    int installments = 1,
  }) => db.transaction(() async {
    if (party.trim().isEmpty) throw const LedgerError('Nama wajib diisi.');
    if (installments < 1 || installments > 360) {
      throw const LedgerError('Jumlah cicilan harus 1 sampai 360.');
    }
    final owe = type == DebtType.debt;
    final ledgerId = await createLedgerAccount(
      party.trim(),
      owe ? LedgerType.liability : LedgerType.asset,
    );
    final id = const Uuid().v4();
    await db
        .into(db.debts)
        .insert(
          DebtsCompanion.insert(
            id: id,
            type: type,
            party: party.trim(),
            ledgerAccountId: ledgerId,
            startDate: startDate,
            dueDate: Value(dueDate),
            installments: installments,
          ),
        );
    if (accountId == null) await ensureOpeningEquity();
    final (kind, debit, credit) = switch ((type, accountId)) {
      (DebtType.debt, null) => (TxKind.openingDebt, openingEquityId, ledgerId),
      (DebtType.debt, final account?) => (
        TxKind.debtReceived,
        account,
        ledgerId,
      ),
      (DebtType.receivable, null) => (
        TxKind.openingBalance,
        ledgerId,
        openingEquityId,
      ),
      (DebtType.receivable, final account?) => (
        TxKind.loanGiven,
        ledgerId,
        account,
      ),
    };
    await _link(
      id,
      await _postNew(
        kind: kind,
        amount: principal,
        debit: debit,
        credit: credit,
        date: startDate,
        description: party.trim(),
      ),
    );
    return id;
  });

  /// Pokok mengurangi utang/piutang; bunga dan biaya dicatat terpisah.
  Future<void> payDebt(
    String debtId, {
    required String accountId,
    required String date,
    int principal = 0,
    int interest = 0,
  }) => db.transaction(() async {
    if (principal <= 0 && interest <= 0) {
      throw const LedgerError('Isi pokok atau bunga.');
    }
    final debt = await (db.select(
      db.debts,
    )..where((d) => d.id.equals(debtId))).getSingle();
    final owe = debt.type == DebtType.debt;
    if (principal > 0) {
      await _link(
        debtId,
        await _postNew(
          kind: owe ? TxKind.debtPrincipalPayment : TxKind.loanRepayment,
          amount: principal,
          debit: owe ? debt.ledgerAccountId : accountId,
          credit: owe ? accountId : debt.ledgerAccountId,
          date: date,
          description: debt.party,
        ),
      );
    }
    if (interest > 0) {
      final interestId = owe ? interestExpenseId : interestIncomeId;
      await db
          .into(db.ledgerAccounts)
          .insert(
            LedgerAccountsCompanion.insert(
              id: interestId,
              name: owe ? 'Bunga & biaya' : 'Pendapatan bunga',
              type: owe ? LedgerType.expense : LedgerType.income,
            ),
            mode: InsertMode.insertOrIgnore,
          );
      await _link(
        debtId,
        await _postNew(
          kind: owe ? TxKind.interestExpense : TxKind.interestIncome,
          amount: interest,
          debit: owe ? interestId : accountId,
          credit: owe ? accountId : interestId,
          date: date,
          description: debt.party,
        ),
      );
    }
  });

  /// Untuk catatan yang salah: semua transaksinya dibalik lalu diarsipkan.
  Future<void> removeDebt(String debtId) => db.transaction(() async {
    final status = (await debtStatuses()).firstWhere(
      (s) => s.debt.id == debtId,
    );
    // Pembayaran dibalik lebih dulu, pencatatan awal terakhir.
    bool opening(TransactionRow t) => const {
      TxKind.debtReceived,
      TxKind.openingDebt,
      TxKind.loanGiven,
      TxKind.openingBalance,
    }.contains(t.kind);
    final posted = status.history.where((t) => t.status == TxStatus.posted);
    for (final t in [
      ...posted.where((t) => !opening(t)),
      ...posted.where(opening),
    ]) {
      await reverse(t.id);
    }
    await (db.update(db.debts)..where((d) => d.id.equals(debtId))).write(
      const DebtsCompanion(isArchived: Value(true)),
    );
  });

  Future<List<DebtStatus>> debtStatuses() async {
    final debts =
        await (db.select(db.debts)
              ..where((d) => d.isArchived.not())
              ..orderBy([(d) => OrderingTerm.desc(d.startDate)]))
            .get();
    final result = <DebtStatus>[];
    for (final debt in debts) {
      final query =
          db.select(db.transactions).join([
              innerJoin(
                db.debtEntries,
                db.debtEntries.transactionId.equalsExp(db.transactions.id),
              ),
            ])
            ..where(db.debtEntries.debtId.equals(debt.id))
            ..orderBy([
              OrderingTerm.desc(db.transactions.date),
              OrderingTerm.desc(db.transactions.createdAt),
            ]);
      final history = [
        for (final r in await query.get()) r.readTable(db.transactions),
      ];
      final principal = history
          .where(
            (t) =>
                t.status == TxStatus.posted &&
                const {
                  TxKind.debtReceived,
                  TxKind.openingDebt,
                  TxKind.loanGiven,
                  TxKind.openingBalance,
                }.contains(t.kind),
          )
          .fold(0, (sum, t) => checkedAdd(sum, t.amount));
      result.add(
        DebtStatus(
          debt,
          principal,
          await balance(debt.ledgerAccountId),
          history,
        ),
      );
    }
    return result;
  }
}
