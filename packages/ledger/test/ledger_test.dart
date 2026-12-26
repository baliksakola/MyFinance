import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:test/test.dart';

const bank = LedgerRef('bank', LedgerType.asset);
const wallet = LedgerRef('wallet', LedgerType.asset);
const salary = LedgerRef('salary', LedgerType.income);
const food = LedgerRef('food', LedgerType.expense);
const opening = LedgerRef('opening', LedgerType.equity);
const loan = LedgerRef('loan', LedgerType.liability);

void main() {
  final throwsLedgerError = throwsA(isA<LedgerError>());

  List<Line> post(TxKind kind, int amount, LedgerRef d, LedgerRef c) =>
      buildLines(kind: kind, amount: amount, debit: d, credit: c);

  test('contoh PRD: gaji, belanja, transfer', () {
    final lines = [
      ...post(TxKind.income, 6000000, bank, salary),
      ...post(TxKind.expense, 50000, food, bank),
      ...post(TxKind.transfer, 500000, wallet, bank),
    ];
    int of(LedgerRef ref) => balanceOf(
      ref.type,
      lines.where((line) => line.ledgerAccountId == ref.id),
    );

    expect(of(bank), 5450000);
    expect(of(wallet), 500000);
    expect(of(salary), 6000000);
    expect(of(food), 50000);
  });

  test('saldo awal bukan pendapatan', () {
    final lines = post(TxKind.openingBalance, 100000, bank, opening);
    expect(lines.map((l) => l.ledgerAccountId), ['bank', 'opening']);
    expect(
      () => post(TxKind.openingBalance, 100000, bank, salary),
      throwsLedgerError,
    );
  });

  test('utang menambah aset dan kewajiban sama besar', () {
    final lines = post(TxKind.debtReceived, 1000000, bank, loan);
    expect(balanceOf(LedgerType.liability, [lines.last]), 1000000);
  });

  test('utang yang sudah berjalan tidak menambah uang', () {
    final lines = post(TxKind.openingDebt, 1000, opening, loan);
    expect(lines.map((l) => l.ledgerAccountId), ['opening', 'loan']);
  });

  test('menolak nominal nol, negatif, dan terlalu besar', () {
    for (final amount in [0, -1, maxAmount + 1]) {
      expect(
        () => post(TxKind.income, amount, bank, salary),
        throwsLedgerError,
        reason: '$amount',
      );
    }
  });

  test('menolak akun yang salah jenis atau sama', () {
    expect(() => post(TxKind.transfer, 1000, bank, bank), throwsLedgerError);
    expect(() => post(TxKind.expense, 1000, bank, food), throwsLedgerError);
    expect(() => post(TxKind.transfer, 1000, bank, salary), throwsLedgerError);
  });

  test('menolak jurnal tidak seimbang', () {
    expect(
      () => checkBalanced(const [
        Line('a', Side.debit, 100),
        Line('b', Side.credit, 99),
      ]),
      throwsLedgerError,
    );
    expect(() => checkBalanced(const []), throwsLedgerError);
  });

  test('reversal mengembalikan saldo ke nol', () {
    final lines = post(TxKind.expense, 75000, food, bank);
    final all = [...lines, ...reverseLines(lines)];
    checkBalanced(all);
    for (final id in ['food', 'bank']) {
      expect(
        balanceOf(LedgerType.asset, all.where((l) => l.ledgerAccountId == id)),
        0,
      );
    }
  });

  test('transisi status', () {
    checkTransition(TxStatus.draft, TxStatus.posted);
    checkTransition(TxStatus.posted, TxStatus.reversed);
    expect(
      () => checkTransition(TxStatus.reversed, TxStatus.reversed),
      throwsLedgerError,
    );
    expect(
      () => checkTransition(TxStatus.posted, TxStatus.cancelled),
      throwsLedgerError,
    );
    expect(
      () => checkTransition(TxStatus.posted, TxStatus.posted),
      throwsLedgerError,
    );
  });

  test('penjumlahan menolak overflow', () {
    expect(() => checkedAdd(9223372036854775807, 1), throwsLedgerError);
  });
}
