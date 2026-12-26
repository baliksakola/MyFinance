import 'journal.dart';
import 'money.dart';

/// Jenis posting. Setiap jenis menetapkan akun yang didebit dan dikredit.
enum TxKind {
  income(debit: LedgerType.asset, credit: LedgerType.income),
  expense(debit: LedgerType.expense, credit: LedgerType.asset),
  transfer(debit: LedgerType.asset, credit: LedgerType.asset),
  openingBalance(debit: LedgerType.asset, credit: LedgerType.equity),
  openingDebt(debit: LedgerType.equity, credit: LedgerType.liability),
  debtReceived(debit: LedgerType.asset, credit: LedgerType.liability),
  debtPrincipalPayment(debit: LedgerType.liability, credit: LedgerType.asset),
  interestExpense(debit: LedgerType.expense, credit: LedgerType.asset),
  loanGiven(debit: LedgerType.asset, credit: LedgerType.asset),
  loanRepayment(debit: LedgerType.asset, credit: LedgerType.asset),
  interestIncome(debit: LedgerType.asset, credit: LedgerType.income);

  const TxKind({required this.debit, required this.credit});
  final LedgerType debit;
  final LedgerType credit;
}

/// Menyusun jurnal dua baris. [debit] dan [credit] adalah akun ledger tujuan.
List<Line> buildLines({
  required TxKind kind,
  required int amount,
  required LedgerRef debit,
  required LedgerRef credit,
}) {
  checkAmount(amount);
  if (debit.id == credit.id) {
    throw const LedgerError('Akun debit dan kredit tidak boleh sama.');
  }
  if (debit.type != kind.debit || credit.type != kind.credit) {
    throw LedgerError(
      '${kind.name} membutuhkan debit ${kind.debit.name} dan kredit '
      '${kind.credit.name}, bukan ${debit.type.name}/${credit.type.name}.',
    );
  }
  final lines = [
    Line(debit.id, Side.debit, amount),
    Line(credit.id, Side.credit, amount),
  ];
  checkBalanced(lines);
  return lines;
}
