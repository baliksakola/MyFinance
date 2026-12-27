import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../format.dart';
import '../providers.dart';

/// Menampilkan panduan awal hanya untuk pengguna baru: belum pernah
/// menyelesaikannya dan belum punya rekening. PIN sudah dibuat oleh layar
/// kunci sebelum panduan ini terlihat.
class OnboardingGate extends ConsumerStatefulWidget {
  const OnboardingGate({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<OnboardingGate> createState() => _OnboardingGateState();
}

class _OnboardingGateState extends ConsumerState<OnboardingGate> {
  bool? _show;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    var show = false;
    try {
      final store = ref.read(vaultProvider).store;
      if (await store.read('onboarded') == null) {
        final db = ref.read(repositoryProvider).db;
        show = (await db.select(db.accounts).get()).isEmpty;
        // Pengguna lama tidak perlu dipandu.
        if (!show) await store.write('onboarded', '1');
      }
    } catch (e) {
      debugPrint('Panduan awal dilewati: $e');
    }
    if (mounted) setState(() => _show = show);
  }

  Future<void> _finish() async {
    await ref.read(vaultProvider).store.write('onboarded', '1');
    if (mounted) setState(() => _show = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_show == false) return widget.child;
    if (_show == null) {
      return const Material(child: Center(child: CircularProgressIndicator()));
    }
    // Navigator sendiri: isian dan menu pilihan memerlukan Overlay.
    return Navigator(
      onGenerateRoute: (_) =>
          MaterialPageRoute<void>(builder: (_) => _Flow(_finish)),
    );
  }
}

enum _Step { welcome, biometric, account, categories, budget, done }

class _Flow extends ConsumerStatefulWidget {
  const _Flow(this.onDone);
  final Future<void> Function() onDone;

  @override
  ConsumerState<_Flow> createState() => _FlowState();
}

class _FlowState extends ConsumerState<_Flow> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _opening = TextEditingController(text: '0');
  final _budget = TextEditingController();
  var _step = _Step.welcome;
  var _kind = AccountKind.bank;
  var _biometricAvailable = false;
  var _biometric = false;
  var _busy = false;
  var _message = '';

  @override
  void initState() {
    super.initState();
    ref
        .read(biometricsProvider)
        .available()
        .then((ok) {
          if (mounted) setState(() => _biometricAvailable = ok);
        })
        .catchError((Object _) {});
  }

  @override
  void dispose() {
    _name.dispose();
    _opening.dispose();
    _budget.dispose();
    super.dispose();
  }

  void _next() {
    var step = _Step.values[_step.index + 1];
    if (step == _Step.biometric && !_biometricAvailable) {
      step = _Step.account;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _step = step;
      _message = '';
    });
  }

  /// Menyimpan isian langkah ini lalu lanjut; gagal tetap di tempat.
  Future<void> _submit(Future<void> Function() save) async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await save();
      if (mounted) _next();
    } on LedgerError catch (e) {
      if (mounted) setState(() => _message = e.message);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _saveAccount() => ref
      .read(repositoryProvider)
      .createAccount(
        name: _name.text.trim(),
        kind: _kind,
        date: isoDate(ref.read(clockProvider)()),
        openingBalance: parseAmount(_opening.text)!,
      );

  Future<void> _saveBudget() {
    final (start, end) = periodRange(
      BudgetPeriod.monthly,
      isoDate(ref.read(clockProvider)()),
    );
    return ref
        .read(repositoryProvider)
        .createBudget(
          categoryId: null,
          amount: parseAmount(_budget.text)!,
          period: BudgetPeriod.monthly,
          start: start,
          end: end,
        );
  }

  Future<void> _toggleBiometric(bool value) async {
    if (value &&
        !await ref
            .read(biometricsProvider)
            .authenticate(context.t.unlockReason)) {
      return;
    }
    await ref.read(vaultProvider).setBiometric(value);
    if (mounted) setState(() => _biometric = value);
  }

  List<Widget> _content() {
    final t = context.t;
    final text = Theme.of(context).textTheme;
    Widget title(String value) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(value, style: text.headlineSmall),
    );
    Widget primary(String label, VoidCallback onPressed) => Padding(
      padding: const EdgeInsets.only(top: 24),
      child: FilledButton(
        onPressed: _busy ? null : onPressed,
        child: Text(label),
      ),
    );
    Widget skip() =>
        TextButton(onPressed: _busy ? null : _next, child: Text(t.skip));

    switch (_step) {
      case _Step.welcome:
        return [
          Icon(
            Icons.account_balance_wallet_outlined,
            size: 64,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 16),
          title(t.welcomeTitle),
          Text(t.welcomeBody),
          primary(t.start, _next),
          TextButton(onPressed: widget.onDone, child: Text(t.haveBackup)),
          Text(t.haveBackupHint, style: text.bodySmall),
        ];
      case _Step.biometric:
        return [
          title(t.useBiometric),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(t.useBiometric),
            value: _biometric,
            onChanged: _toggleBiometric,
          ),
          primary(t.next, _next),
        ];
      case _Step.account:
        return [
          title(t.firstAccount),
          Text(t.firstAccountHint),
          const SizedBox(height: 16),
          TextFormField(
            key: const Key('onboardAccountName'),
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
            key: const Key('onboardOpening'),
            controller: _opening,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: t.openingBalance,
              prefixText: 'Rp ',
            ),
            validator: (v) =>
                parseAmount(v ?? '') == null ? t.invalidAmount : null,
          ),
          primary(t.next, () => _submit(_saveAccount)),
          skip(),
        ];
      case _Step.categories:
        final categories = ref.watch(snapshotProvider).valueOrNull?.categories;
        return [
          title(t.category),
          Text(t.categoriesHint),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in categories ?? const <CategoryInfo>[])
                Chip(label: Text(c.category.name)),
            ],
          ),
          primary(t.next, _next),
        ];
      case _Step.budget:
        return [
          title(t.firstBudget),
          Text(t.firstBudgetHint),
          const SizedBox(height: 16),
          TextFormField(
            key: const Key('onboardBudget'),
            controller: _budget,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: t.amount, prefixText: 'Rp '),
            validator: (v) =>
                (parseAmount(v ?? '') ?? 0) > 0 ? null : t.invalidAmount,
          ),
          primary(t.next, () => _submit(_saveBudget)),
          skip(),
        ];
      case _Step.done:
        return [
          title(t.readyTitle),
          Text(t.readyBody),
          primary(t.openApp, widget.onDone),
        ];
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ..._content(),
                if (_message.isNotEmpty)
                  Text(
                    _message,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
