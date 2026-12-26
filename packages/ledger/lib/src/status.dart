import 'money.dart';

enum TxStatus {
  draft,
  posted,
  reversed,
  replaced,
  cancelled;

  bool canBecome(TxStatus next) => switch (this) {
    draft => next == posted || next == cancelled,
    posted => next == reversed || next == replaced,
    reversed || replaced || cancelled => false,
  };
}

void checkTransition(TxStatus from, TxStatus to) {
  if (!from.canBecome(to)) {
    throw LedgerError('Status ${from.name} tidak bisa menjadi ${to.name}.');
  }
}
