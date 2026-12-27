import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:fintrack/app.dart';
import 'package:fintrack/format.dart';
import 'package:fintrack/providers.dart';
import 'package:fintrack/security/vault.dart';
import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'security_test.dart' show MemoryStore;

Future<FinTrackDatabase> start(
  WidgetTester tester, {
  ThemeMode mode = ThemeMode.light,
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
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        vaultProvider.overrideWithValue(Vault(MemoryStore())),
        clockProvider.overrideWithValue(() => DateTime(2026, 12, 26)),
      ],
      child: FinTrackApp(locale: const Locale('id'), themeMode: mode),
    ),
  );
  await tester.pumpAndSettle();
  return db;
}

Future<void> stop(WidgetTester tester, FinTrackDatabase db) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
  await db.close();
}

Future<void> tapText(WidgetTester tester, String text) async {
  final finder = find.text(text).last;
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> choose(WidgetTester tester, Key key, String option) async {
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
  await tapText(tester, option);
}

Future<void> addAccount(WidgetTester tester) async {
  await tapText(tester, 'Rekening');
  await tapText(tester, 'Tambah rekening');
  await tester.enterText(find.byKey(const Key('accountName')), 'BCA');
  await tester.enterText(find.byKey(const Key('openingBalance')), '5.000.000');
  await tapText(tester, 'Simpan');
}

Future<void> addExpense(WidgetTester tester) async {
  await tapText(tester, 'Tambah');
  await tester.enterText(find.byKey(const Key('amount')), '50000');
  await choose(tester, const Key('account'), 'BCA');
  await choose(tester, const Key('other-expense'), 'Makanan');
  await tapText(tester, 'Posting');
  await tapText(tester, 'OK');
}

Future<void> addBills(FinTrackDatabase db) async {
  final repo = LedgerRepository(db);
  final bank = (await db.select(db.accounts).get()).single.ledgerAccountId;
  final category = (await db.select(db.categories).get())
      .firstWhere((c) => c.name == 'Makanan')
      .ledgerAccountId;
  Future<void> bill(String name, int amount, String start, [String? end]) =>
      repo.saveRule(
        name: name,
        kind: TxKind.expense,
        accountId: bank,
        otherId: category,
        frequency: Frequency.monthly,
        startDate: start,
        endDate: end,
        amount: amount,
      );
  await bill('Cicilan HP', 500000, '2026-12-20', '2027-05-20');
  await bill('Netflix', 65000, '2026-12-28');
}

Future<void> loadFonts() async {
  final font = FontLoader('PlusJakartaSans')
    ..addFont(rootBundle.load('assets/fonts/PlusJakartaSans.ttf'));
  await font.load();
  final icons = FontLoader('MaterialIcons')
    ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
  await icons.load();
}

void main() {
  setUpAll(loadFonts);

  test('nominal hanya menerima angka positif', () {
    expect(parseAmount('50.000'), 50000);
    expect(parseAmount('-1'), isNull);
    expect(parseAmount('abc'), isNull);
    expect(parseAmount(''), isNull);
  });

  testWidgets('buat rekening, catat pengeluaran, lalu balikkan', (
    tester,
  ) async {
    final db = await start(tester);
    await addAccount(tester);
    expect(find.text('Rp5.000.000'), findsWidgets);

    await addExpense(tester);
    await tapText(tester, 'Beranda');
    Finder within(String key, String amount) =>
        find.descendant(of: find.byKey(Key(key)), matching: find.text(amount));
    expect(within('totalBalance', 'Rp4.950.000'), findsOneWidget);
    expect(within('expenseMonth', 'Rp50.000'), findsOneWidget);

    await tapText(tester, 'Aktivitas');
    await tapText(tester, 'Makanan');
    await tapText(tester, 'Balikkan transaksi');
    await tapText(tester, 'OK');
    await tapText(tester, 'Beranda');
    expect(within('totalBalance', 'Rp5.000.000'), findsOneWidget);
    // Pemasukan dan pengeluaran bulan ini kembali nol.
    expect(within('incomeMonth', 'Rp0'), findsOneWidget);
    expect(within('expenseMonth', 'Rp0'), findsOneWidget);
    await stop(tester, db);
  });

  testWidgets('tagihan: total bulan ini, bayar, dan per cicilan', (
    tester,
  ) async {
    final db = await start(tester);
    await addAccount(tester);
    await addBills(db);
    await tapText(tester, 'Lainnya');
    await tapText(tester, 'Tagihan');
    Finder due(String amount) =>
        find.descendant(of: find.byType(Card), matching: find.text(amount));
    expect(due('Rp565.000'), findsWidgets);
    expect(find.text('Terlambat 6 hari'), findsOneWidget);

    await tester.tap(find.text('Netflix').first);
    await tester.pumpAndSettle();
    await tapText(tester, 'Bayar');
    await tapText(tester, 'Bayar');
    expect(
      tester.widget<Text>(find.byKey(const Key('bills-due'))).data,
      'Rp500.000',
    );

    await tapText(tester, 'Per cicilan');
    expect(find.text('Rp3.000.000'), findsOneWidget);
    expect(find.text('Sisa Rp3.000.000'), findsOneWidget);
    await stop(tester, db);
  });

  testWidgets('tag diisi saat mencatat dan tampil di aktivitas', (
    tester,
  ) async {
    final db = await start(tester);
    await addAccount(tester);
    await tapText(tester, 'Tambah');
    await tester.enterText(find.byKey(const Key('amount')), '50000');
    await choose(tester, const Key('account'), 'BCA');
    await choose(tester, const Key('other-expense'), 'Makanan');
    await tester.enterText(find.byKey(const Key('tags')), '#jajan, kantor');
    await tapText(tester, 'Posting');
    await tapText(tester, 'OK');
    await tapText(tester, 'Aktivitas');
    expect(find.textContaining('#jajan'), findsOneWidget);
    await stop(tester, db);
  });

  testWidgets('ubah rekening, jadikan default, dan lihat riwayat', (
    tester,
  ) async {
    final db = await start(tester);
    await addAccount(tester);
    final name = (await db.select(db.accounts).get()).single.name;
    await tapText(tester, name);
    await tapText(tester, 'Ubah rekening');
    await tester.enterText(find.byKey(const Key('accountName')), 'Dompet');
    await tapText(tester, 'Simpan');
    await tapText(tester, 'Dompet');
    await tapText(tester, 'Jadikan rekening default');
    expect(find.textContaining('Default'), findsOneWidget);
    await tapText(tester, 'Dompet');
    await tapText(tester, 'Riwayat');
    expect(find.textContaining('Saldo awal'), findsWidgets);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tapText(tester, 'Tambah');
    expect(find.text('Dompet'), findsOneWidget);
    await stop(tester, db);
  });

  testWidgets('template mengisi formulir dan transaksi bisa diduplikasi', (
    tester,
  ) async {
    final db = await start(tester);
    await addAccount(tester);
    await addExpense(tester);
    await tapText(tester, 'Tambah');
    await tester.enterText(find.byKey(const Key('amount')), '7000');
    await choose(tester, const Key('account'), 'BCA');
    await choose(tester, const Key('other-expense'), 'Makanan');
    await tapText(tester, 'Simpan sebagai template');
    await tester.enterText(find.byKey(const Key('template-name')), 'Kopi');
    await tapText(tester, 'Simpan');
    await tester.enterText(find.byKey(const Key('amount')), '');
    await tapText(tester, 'Kopi');
    await tapText(tester, 'Posting');
    await tapText(tester, 'OK');

    await tapText(tester, 'Aktivitas');
    await tapText(tester, 'Makanan');
    await tapText(tester, 'Duplikat sebagai draft');
    final rows = await db.select(db.transactions).get();
    expect(rows.where((t) => t.amount == 7000), isNotEmpty);
    expect(rows.where((t) => t.status == TxStatus.draft), hasLength(1));
    await stop(tester, db);
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('tangkapan layar ${mode.name}', (tester) async {
      final db = await start(tester, mode: mode);
      await addAccount(tester);
      await addExpense(tester);
      ScaffoldMessenger.of(tester.element(find.byType(NavigationBar)))
          .removeCurrentSnackBar();
      for (final (label, file) in const [
        ('Beranda', 'home'),
        ('Tambah', 'add'),
        ('Rekening', 'accounts'),
      ]) {
        await tapText(tester, label);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('shots/$file-${mode.name}.png'),
        );
      }
      await tapText(tester, 'Lainnya');
      await tapText(tester, 'Insight keuangan');
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('shots/insights-${mode.name}.png'),
      );
      await tapText(tester, 'Lainnya');
      await tapText(tester, 'Kelola kategori');
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('shots/categories-${mode.name}.png'),
      );
      await tester.tap(find.byTooltip('Ikon dan warna').first);
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('shots/icons-${mode.name}.png'),
      );
      await tapText(tester, 'Pakai bawaan');
      await tapText(tester, 'Aktivitas');
      await tester.enterText(find.byKey(const Key('search')), 'makanan');
      await tester.pumpAndSettle();
      await tapText(tester, 'Simpan filter');
      await tester.enterText(find.byKey(const Key('filter-name')), 'Jajan');
      await tapText(tester, 'Simpan');
      expect(find.widgetWithText(InputChip, 'Jajan'), findsOneWidget);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('shots/activity-${mode.name}.png'),
      );
      await addBills(db);
      await tapText(tester, 'Lainnya');
      await tapText(tester, 'Tagihan');
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('shots/bills-${mode.name}.png'),
      );
      await stop(tester, db);
    }, tags: 'shots');
  }
}
