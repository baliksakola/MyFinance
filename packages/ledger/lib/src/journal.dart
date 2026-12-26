import 'money.dart';

enum LedgerType {
  asset,
  liability,
  equity,
  income,
  expense;

  /// Aset dan beban bertambah di debit; sisanya bertambah di kredit.
  bool get isDebitNormal => this == asset || this == expense;
}

enum Side {
  debit,
  credit;

  Side get opposite => this == debit ? credit : debit;
}

class LedgerRef {
  const LedgerRef(this.id, this.type);
  final String id;
  final LedgerType type;
}

class Line {
  const Line(this.ledgerAccountId, this.side, this.amount);
  final String ledgerAccountId;
  final Side side;
  final int amount;

  Line reversed() => Line(ledgerAccountId, side.opposite, amount);

  @override
  bool operator ==(Object other) =>
      other is Line &&
      other.ledgerAccountId == ledgerAccountId &&
      other.side == side &&
      other.amount == amount;

  @override
  int get hashCode => Object.hash(ledgerAccountId, side, amount);

  @override
  String toString() => '${side.name} $ledgerAccountId $amount';
}

/// Melempar [LedgerError] jika jurnal tidak sah atau tidak seimbang.
void checkBalanced(List<Line> lines) {
  if (lines.length < 2) {
    throw const LedgerError('Jurnal minimal terdiri dari dua baris.');
  }
  var debit = 0;
  var credit = 0;
  for (final line in lines) {
    checkAmount(line.amount);
    if (line.side == Side.debit) {
      debit = checkedAdd(debit, line.amount);
    } else {
      credit = checkedAdd(credit, line.amount);
    }
  }
  if (debit != credit) {
    throw LedgerError('Jurnal tidak seimbang: debit $debit, kredit $credit.');
  }
}

List<Line> reverseLines(List<Line> lines) => [
  for (final line in lines) line.reversed(),
];

/// Saldo menurut saldo normal jenis akun.
int balanceOf(LedgerType type, Iterable<Line> lines) {
  var total = 0;
  for (final line in lines) {
    final increases = (line.side == Side.debit) == type.isDebitNormal;
    total = checkedAdd(total, increases ? line.amount : -line.amount);
  }
  return total;
}
