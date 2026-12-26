import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../format.dart';
import '../providers.dart';
import '../widgets.dart';

class AccountsScreen extends ConsumerWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    final hidden = ref.watch(hideAmountsProvider);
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
                subtitle: Text(accountKindLabel(context, item.account.kind)),
                trailing: Text(rupiah(context, item.balance, hidden: hidden)),
              ),
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              useRootNavigator: true,
              isScrollControlled: true,
              builder: (_) => const _AccountForm(),
            ),
            icon: const Icon(Icons.add),
            label: Text(t.addAccount),
          ),
        ],
      ),
    );
  }
}

class _AccountForm extends ConsumerStatefulWidget {
  const _AccountForm();

  @override
  ConsumerState<_AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends ConsumerState<_AccountForm> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _opening = TextEditingController(text: '0');
  var _kind = AccountKind.bank;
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
      await ref
          .read(repositoryProvider)
          .createAccount(
            name: _name.text.trim(),
            kind: _kind,
            date: isoDate(ref.read(clockProvider)()),
            openingBalance: parseAmount(_opening.text)!,
          );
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
