import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'l10n/gen/app_localizations.dart';

extension ContextText on BuildContext {
  AppLocalizations get t => AppLocalizations.of(this);
  String get localeName => Localizations.localeOf(this).toLanguageTag();
}

String rupiah(BuildContext context, int amount, {bool hidden = false}) {
  if (hidden) return 'Rp••••••';
  final digits = NumberFormat.decimalPattern(context.localeName)
      .format(amount.abs());
  return '${amount < 0 ? '-' : ''}Rp$digits';
}

/// Menerima "50000" atau "50.000". Null jika bukan nominal yang sah.
int? parseAmount(String text) {
  final digits = text.replaceAll(RegExp(r'[.,\s]'), '');
  if (!RegExp(r'^\d{1,16}$').hasMatch(digits)) return null;
  final value = int.parse(digits);
  return value > maxAmount ? null : value;
}

String isoDate(DateTime date) => DateFormat('yyyy-MM-dd', 'en').format(date);

String accountKindLabel(BuildContext c, AccountKind kind) => switch (kind) {
  AccountKind.cash => c.t.cash,
  AccountKind.bank => c.t.bank,
  AccountKind.eWallet => c.t.eWallet,
  AccountKind.savings => c.t.savings,
  AccountKind.other => c.t.other,
};

String statusLabel(BuildContext c, TxStatus status) => switch (status) {
  TxStatus.draft => c.t.statusDraft,
  TxStatus.posted => c.t.statusPosted,
  TxStatus.reversed => c.t.statusReversed,
  TxStatus.replaced => c.t.statusReplaced,
  TxStatus.cancelled => c.t.statusCancelled,
};
