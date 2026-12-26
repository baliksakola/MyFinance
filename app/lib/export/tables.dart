import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';

import '../l10n/gen/app_localizations.dart';

/// Satu lembar ekspor. Sel berupa [String] atau [int].
class ExportSheet {
  const ExportSheet(this.name, this.rows);
  final String name;
  final List<List<Object>> rows;
}

const csvHeader = [
  'tanggal',
  'jenis',
  'rekening',
  'rekening_tujuan',
  'nominal',
  'kategori',
  'keterangan',
];

/// Transaksi terposting, dengan kolom yang dikenali oleh import.
List<List<Object>> transactionRows(
  List<TransactionRow> transactions,
  Map<String, String> names,
) => [
  csvHeader,
  for (final t in transactions.reversed)
    if (t.status == TxStatus.posted)
      () {
        final debit = names[t.debitLedgerAccountId] ?? '';
        final credit = names[t.creditLedgerAccountId] ?? '';
        final (kind, account, target, category) = switch (t.kind) {
          TxKind.income => ('pemasukan', debit, '', credit),
          TxKind.expense => ('pengeluaran', credit, '', debit),
          TxKind.transfer => ('transfer', credit, debit, ''),
          TxKind.openingBalance => ('saldo awal', debit, '', ''),
          TxKind.interestExpense => ('pengeluaran', credit, '', debit),
          TxKind.interestIncome => ('pemasukan', debit, '', credit),
          // Utang dan piutang tidak bisa diimport ulang.
          TxKind.openingDebt => ('utang berjalan', credit, '', ''),
          TxKind.debtReceived => ('terima utang', debit, credit, ''),
          TxKind.debtPrincipalPayment => ('bayar utang', credit, debit, ''),
          TxKind.loanGiven => ('beri pinjaman', credit, debit, ''),
          TxKind.loanRepayment => ('terima piutang', debit, credit, ''),
        };
        return <Object>[
          t.time == null ? t.date : '${t.date} ${t.time}',
          kind,
          account,
          target,
          t.amount,
          category,
          t.description,
        ];
      }(),
];

/// Lembar ringkasan laporan; urutannya sama dengan di layar.
List<ExportSheet> reportSheets(Report r, AppLocalizations t, String period) => [
  ExportSheet(t.summary, [
    [t.period, period],
    [t.income, r.income],
    [t.expense, r.expense],
    [t.difference, r.income - r.expense],
    [t.expenseRatio, r.expenseRatio == null ? '-' : '${r.expenseRatio}%'],
    [t.moneyIn, r.cashIn],
    [t.moneyOut, r.cashOut],
    [t.netFlow, r.cashIn - r.cashOut],
    [t.assets, r.assets],
    [t.liabilities, r.liabilities],
    [t.netWorthTitle, r.netWorth],
  ]),
  ExportSheet(t.category, [
    [t.category, t.txType, t.amount],
    for (final (name, amount) in r.expenseByCategory) [name, t.expense, amount],
    for (final (name, amount) in r.incomeByCategory) [name, t.income, amount],
  ]),
  ExportSheet(t.accountReport, [
    [t.account, t.moneyIn, t.moneyOut, t.totalBalance],
    for (final a in r.accounts) [a.name, a.moneyIn, a.moneyOut, a.closing],
  ]),
];
