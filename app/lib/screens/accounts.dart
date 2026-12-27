import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../default_account.dart';
import '../format.dart';
import '../providers.dart';
import '../widgets.dart';

final _archivedProvider = FutureProvider.autoDispose<List<AccountRow>>((ref) {
  ref.watch(snapshotProvider);
  return ref.watch(repositoryProvider).archivedAccounts();
});

void _openForm(BuildContext context, [AccountRow? current]) =>
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (_) => _AccountForm(current),
    );

Future<void> _actions(
  BuildContext context,
  WidgetRef ref,
  AccountRow account,
) async {
  final t = context.t;
  final messenger = ScaffoldMessenger.of(context);
  final repo = ref.read(repositoryProvider);
  final store = ref.read(vaultProvider).store;
  final action = await showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    builder: (sheet) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(title: Text(account.name)),
          for (final (value, icon, label) in [
            ('history', Icons.history, t.accountHistory),
            ('edit', Icons.edit_outlined, t.editAccount),
            ('default', Icons.star_outline, t.makeDefault),
            ('archive', Icons.archive_outlined, t.archive),
          ])
            ListTile(
              leading: Icon(icon),
              title: Text(label),
              onTap: () => Navigator.pop(sheet, value),
            ),
        ],
      ),
    ),
  );
  if (!context.mounted) return;
  switch (action) {
    case 'history':
      await showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        builder: (_) => _History(account),
      );
    case 'edit':
      _openForm(context, account);
    case 'default':
      await store.write('defaultAccount', account.ledgerAccountId);
      ref.invalidate(defaultAccountProvider);
    case 'archive':
      if (!await confirm(context, t.archiveAccountConfirm)) return;
      try {
        await repo.setAccountArchived(account.id, true);
      } on LedgerError catch (e) {
        messenger.showSnackBar(SnackBar(content: Text(e.message)));
      }
  }
}

class _History extends ConsumerWidget {
  const _History(this.account);
  final AccountRow account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(snapshotProvider).valueOrNull;
    final items = [
      for (final tx in data?.transactions ?? const <TransactionRow>[])
        if (tx.debitLedgerAccountId == account.ledgerAccountId ||
            tx.creditLedgerAccountId == account.ledgerAccountId)
          tx,
    ];
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.75,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: items.length + 1,
        itemBuilder: (context, i) {
          if (i > 0) return TransactionTile(items[i - 1], data!);
          return Column(
            children: [
              Text(account.name, style: Theme.of(context).textTheme.titleLarge),
              if (items.isEmpty) EmptyState(context.t.noTransactions),
            ],
          );
        },
      ),
    );
  }
}

class AccountsScreen extends ConsumerWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    final hidden = ref.watch(hideAmountsProvider);
    final preferred = ref.watch(defaultAccountProvider).valueOrNull;
    final archived = ref.watch(_archivedProvider).valueOrNull ?? const [];
    return SnapshotView(
      builder: (context, data) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(t.totalBalance),
          Text(
            rupiah(context, data.totalBalance, hidden: hidden),
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 16),
          if (data.accounts.isEmpty) EmptyState(t.noAccounts),
          for (final item in data.accounts) ...[
            Card(
              child: ListTile(
                leading: const Icon(Icons.account_balance_wallet_outlined),
                title: Text(item.account.name),
                subtitle: Text(
                  [
                    accountKindLabel(context, item.account.kind),
                    if (item.account.ledgerAccountId == preferred)
                      t.defaultLabel,
                    if (item.account.isArchived) t.archived,
                  ].join(' · '),
                ),
                trailing: Text(rupiah(context, item.balance, hidden: hidden)),
                onTap: () => _actions(context, ref, item.account),
              ),
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: () => _openForm(context),
            icon: const Icon(Icons.add),
            label: Text(t.addAccount),
          ),
          if (archived.isNotEmpty) ...[
            const Divider(),
            ListTile(title: Text(t.archived)),
            for (final account in archived)
              ListTile(
                title: Text(account.name),
                trailing: IconButton(
                  tooltip: t.restoreItem,
                  icon: const Icon(Icons.unarchive_outlined),
                  onPressed: () => ref
                      .read(repositoryProvider)
                      .setAccountArchived(account.id, false),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _AccountForm extends ConsumerStatefulWidget {
  const _AccountForm(this.current);

  /// Null berarti rekening baru.
  final AccountRow? current;

  @override
  ConsumerState<_AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends ConsumerState<_AccountForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.current?.name);
  final _opening = TextEditingController(text: '0');
  late var _kind = widget.current?.kind ?? AccountKind.bank;
  var _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _opening.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final repo = ref.read(repositoryProvider);
      final current = widget.current;
      if (current == null) {
        await repo.createAccount(
          name: _name.text.trim(),
          kind: _kind,
          date: isoDate(ref.read(clockProvider)()),
          openingBalance: parseAmount(_opening.text)!,
        );
      } else {
        await repo.editAccount(current.id, name: _name.text, kind: _kind);
      }
      if (mounted) Navigator.pop(context);
    } on LedgerError catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        24,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                key: const Key('accountName'),
                controller: _name,
                decoration: InputDecoration(labelText: t.accountName),
                validator: (v) => (v ?? '').trim().isEmpty ? t.required : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<AccountKind>(
                initialValue: _kind,
                decoration: InputDecoration(labelText: t.accountType),
                items: [
                  for (final kind in AccountKind.values)
                    DropdownMenuItem(
                      value: kind,
                      child: Text(accountKindLabel(context, kind)),
                    ),
                ],
                onChanged: (v) => _kind = v!,
              ),
              if (widget.current == null) ...[
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('openingBalance'),
                  controller: _opening,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: t.openingBalance,
                    prefixText: 'Rp ',
                  ),
                  validator: (v) =>
                      parseAmount(v ?? '') == null ? t.invalidAmount : null,
                ),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(onPressed: _save, child: Text(t.save)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
