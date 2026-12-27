import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'category_style.dart';
import 'format.dart';
import 'providers.dart';

/// Status memuat, gagal, dan berisi untuk semua halaman.
class SnapshotView extends ConsumerWidget {
  const SnapshotView({super.key, required this.builder});
  final Widget Function(BuildContext, Snapshot) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(snapshotProvider)
      .when(
        data: (data) => builder(context, data),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => Center(child: Text(context.t.loadError)),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Center(child: Text(message, textAlign: TextAlign.center)),
    ),
  );
}

Future<bool> confirm(BuildContext context, String message) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(context.t.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('OK'),
          ),
        ],
      ),
    ) ??
    false;

class TransactionTile extends ConsumerWidget {
  const TransactionTile(this.tx, this.data, {super.key});
  final TransactionRow tx;
  final Snapshot data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(hideAmountsProvider);
    final debit = data.names[tx.debitLedgerAccountId] ?? '';
    final credit = data.names[tx.creditLedgerAccountId] ?? '';
    final (icon, title, sign) = switch (tx.kind) {
      TxKind.income => (Icons.south_west, credit, '+'),
      TxKind.expense => (Icons.north_east, debit, '-'),
      TxKind.transfer => (Icons.swap_horiz, '$credit → $debit', ''),
      TxKind.openingBalance => (Icons.flag_outlined, debit, ''),
      TxKind.openingDebt => (Icons.handshake_outlined, credit, ''),
      TxKind.debtReceived => (Icons.handshake_outlined, credit, '+'),
      TxKind.debtPrincipalPayment => (Icons.handshake_outlined, debit, '-'),
      TxKind.loanGiven => (Icons.handshake_outlined, debit, '-'),
      TxKind.loanRepayment => (Icons.handshake_outlined, credit, '+'),
      TxKind.interestExpense => (Icons.percent, debit, '-'),
      TxKind.interestIncome => (Icons.percent, credit, '+'),
    };
    final label = tx.kind == TxKind.openingBalance
        ? context.t.openingBalance
        : statusLabel(context, tx.status);
    final inactive =
        tx.status != TxStatus.posted && tx.status != TxStatus.draft;
    final categoryId = switch (tx.kind) {
      TxKind.income => tx.creditLedgerAccountId,
      TxKind.expense => tx.debitLedgerAccountId,
      _ => null,
    };
    final category = data.categories
        .where((c) => c.category.ledgerAccountId == categoryId)
        .firstOrNull
        ?.category;
    return Card(
      child: ListTile(
        leading: Icon(
          categoryIcon(category, icon),
          color: categoryColor(category),
        ),
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          [
            DateFormat.yMMMd(context.localeName)
                .format(DateTime.parse(tx.date)),
            label,
            tx.description,
            for (final tag in data.tags[tx.id] ?? const <String>[]) '#$tag',
          ].where((s) => s.isNotEmpty).join(' · '),
        ),
        trailing: Text(
          '$sign${rupiah(context, tx.amount, hidden: hidden)}',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            decoration: inactive ? TextDecoration.lineThrough : null,
          ),
        ),
        onTap: () => _actions(context, ref),
      ),
    );
  }

  Future<void> _actions(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(repositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final failed = context.t.failed;
    final copied = context.t.duplicated;
    final action = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(statusLabel(context, tx.status)),
              subtitle: Text('${tx.date} · ${rupiah(context, tx.amount)}'),
            ),
            if (tx.status == TxStatus.draft) ...[
              ListTile(
                leading: const Icon(Icons.check),
                title: Text(context.t.post),
                onTap: () => Navigator.pop(sheet, 'post'),
              ),
              ListTile(
                leading: const Icon(Icons.close),
                title: Text(context.t.discardDraft),
                onTap: () => Navigator.pop(sheet, 'discard'),
              ),
            ],
            if (const {
              TxKind.income,
              TxKind.expense,
              TxKind.transfer,
            }.contains(tx.kind))
              ListTile(
                leading: const Icon(Icons.copy_outlined),
                title: Text(context.t.duplicate),
                onTap: () => Navigator.pop(sheet, 'duplicate'),
              ),
            if (tx.status == TxStatus.posted)
              ListTile(
                leading: const Icon(Icons.undo),
                title: Text(context.t.reverse),
                onTap: () => Navigator.pop(sheet, 'reverse'),
              ),
          ],
        ),
      ),
    );
    if (action == null || !context.mounted) return;
    if (action == 'post' && !await confirm(context, context.t.confirmPost)) {
      return;
    }
    if (!context.mounted) return;
    if (action == 'reverse' &&
        !await confirm(context, context.t.confirmReverse)) {
      return;
    }
    try {
      await switch (action) {
        'post' => repo.post(tx.id),
        'duplicate' =>
          repo
              .duplicateAsDraft(tx.id, date: isoDate(ref.read(clockProvider)()))
              .then(
                (_) => messenger.showSnackBar(SnackBar(content: Text(copied))),
              ),
        'discard' => repo.cancelDraft(tx.id),
        _ => repo.reverse(tx.id),
      };
    } on LedgerError catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$failed: ${e.message}')));
    }
  }
}
