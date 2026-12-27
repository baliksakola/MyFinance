import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:fintrack/app.dart';
import 'package:fintrack/onboarding/onboarding.dart';
import 'package:fintrack/providers.dart';
import 'package:fintrack/security/vault.dart';
import 'package:fintrack_data/fintrack_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'security_test.dart' show MemoryStore, NoBiometrics;

Future<(FinTrackDatabase, MemoryStore)> start(
  WidgetTester tester, {
  bool withAccount = false,
}) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final db = FinTrackDatabase(
    DatabaseConnection(
      NativeDatabase.memory(),
      closeStreamsSynchronously: true,
    ),
  );
  if (withAccount) {
    await LedgerRepository(
      db,
    ).createAccount(name: 'Lama', kind: AccountKind.bank, date: '2026-12-01');
  }
  final store = MemoryStore();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(() => DateTime(2026, 12, 26)),
        vaultProvider.overrideWithValue(Vault(store)),
        biometricsProvider.overrideWithValue(NoBiometrics()),
      ],
      child: FinTrackApp(
        locale: const Locale('id'),
        gate: (child) => OnboardingGate(child: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (db, store);
}

Future<void> stop(WidgetTester tester, FinTrackDatabase db) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
  await db.close();
}

Future<void> press(WidgetTester tester, String text) async {
  final finder = find.text(text).last;
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('pengguna baru membuat rekening dan anggaran', (tester) async {
    final (db, store) = await start(tester);
    await press(tester, 'Mulai');
    await tester.enterText(find.byKey(const Key('onboardAccountName')), 'BCA');
    await tester.enterText(find.byKey(const Key('onboardOpening')), '750000');
    await press(tester, 'Lanjut');
    expect(find.text('Makanan'), findsOneWidget);
    await press(tester, 'Lanjut');
    await tester.enterText(find.byKey(const Key('onboardBudget')), '500000');
    await press(tester, 'Lanjut');
    await press(tester, 'Buka FinTrack');

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(store.values['onboarded'], '1');
    final repo = LedgerRepository(db);
    final account = (await db.select(db.accounts).get()).single;
    expect(await repo.balance(account.ledgerAccountId), 750000);
    expect((await repo.budgetStatuses()).single.budget.amount, 500000);
    await stop(tester, db);
  });

  testWidgets('pengguna lama langsung masuk', (tester) async {
    final (db, store) = await start(tester, withAccount: true);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(store.values['onboarded'], '1');
    await stop(tester, db);
  });
}
