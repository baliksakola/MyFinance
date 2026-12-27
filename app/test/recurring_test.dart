import 'package:drift/native.dart';
import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FinTrackDatabase db;
  late LedgerRepository repo;
  late AccountRow bank;
  const today = '2026-12-26';

  setUp(() async {
    db = FinTrackDatabase(NativeDatabase.memory());
    repo = LedgerRepository(db);
    bank = await repo.createAccount(
      name: 'Bank',
      kind: AccountKind.bank,
      date: today,
      openingBalance: 1000000,
    );
    await repo.createCategory('Tagihan', LedgerType.expense);
  });
  tearDown(() => db.close());

  Future<int> money() => repo.balance(bank.ledgerAccountId);
  Future<RecurringStatus> only() async =>
      (await repo.recurringStatuses()).single;
  Future<String> category() async =>
      (await db.select(db.categories).get()).single.ledgerAccountId;

  Future<String> rule({
    int? amount = 100000,
    bool allowOverride = true,
    String start = '2026-10-31',
  }) async => repo.saveRule(
    name: 'Listrik',
    kind: TxKind.expense,
    accountId: bank.ledgerAccountId,
    otherId: await category(),
    frequency: Frequency.monthly,
    startDate: start,
    amount: amount,
    allowOverride: allowOverride,
  );

  test('jadwal: akhir bulan, kabisat, dan jarak hari', () {
    String at(Frequency f, String start, int i, [int interval = 1]) =>
        scheduleDate(start, f, interval, i);
    expect(at(Frequency.monthly, '2027-01-31', 1), '2027-02-28');
    expect(at(Frequency.monthly, '2027-01-31', 2), '2027-03-31');
    expect(at(Frequency.yearly, '2028-02-29', 1), '2029-02-28');
    expect(at(Frequency.weekly, today, 1), '2027-01-02');
    expect(at(Frequency.custom, today, 2, 10), '2027-01-15');
  });

  test('tidak ada posting otomatis; satu jadwal satu transaksi', () async {
    final id = await rule();
    expect(await money(), 1000000);
    expect((await only()).pending(today).map((o) => o.date), [
      '2026-10-31',
      '2026-11-30',
      '2026-12-31',
    ]);

    final tx = await repo.confirmOccurrence(id, '2026-10-31', date: today);
    expect(await money(), 900000);
    await expectLater(
      repo.confirmOccurrence(id, '2026-10-31', date: today),
      throwsA(isA<LedgerError>()),
    );
    await expectLater(
      repo.confirmOccurrence(id, '2026-11-29', date: today),
      throwsA(isA<LedgerError>()),
    );
    expect((await only()).pending(today).first.date, '2026-11-30');

    // Reversal membuat jadwalnya menunggu lagi dan bisa dikonfirmasi ulang.
    await repo.reverse(tx);
    expect((await only()).pending(today).first.date, '2026-10-31');
    await repo.confirmOccurrence(id, '2026-10-31', date: today, amount: 120000);
    expect(await money(), 880000);
  });

  test('lewati, tunda, nonaktifkan', () async {
    final id = await rule();
    await repo.skipOccurrence(id, '2026-10-31');
    await repo.postponeOccurrence(id, '2026-11-30', '2027-01-05');
    expect((await only()).pending(today).map((o) => o.date), [
      '2026-12-31',
      '2027-01-05',
    ]);
    expect(await money(), 1000000);

    await repo.setRuleActive(id, false);
    expect((await only()).pending(today), isEmpty);
    await expectLater(
      repo.confirmOccurrence(id, '2026-12-31', date: today),
      throwsA(isA<LedgerError>()),
    );
  });

  test('nominal berubah-ubah wajib diisi, nominal tetap terkunci', () async {
    final flexible = await rule(amount: null, start: today);
    await expectLater(
      repo.confirmOccurrence(flexible, today, date: today),
      throwsA(isA<LedgerError>()),
    );
    await repo.confirmOccurrence(flexible, today, date: today, amount: 5000);
    expect(await money(), 995000);

    final locked = await rule(allowOverride: false, start: today);
    await expectLater(
      repo.confirmOccurrence(locked, today, date: today, amount: 1),
      throwsA(isA<LedgerError>()),
    );
    expect(await money(), 995000);
  });

  test('backup membawa aturan dan riwayatnya', () async {
    final id = await rule();
    await repo.confirmOccurrence(id, '2026-10-31', date: today);
    final data = await db.exportData();
    final other = FinTrackDatabase(NativeDatabase.memory());
    addTearDown(other.close);
    await other.importData(data);
    final restored = (await LedgerRepository(other).recurringStatuses()).single;
    expect(restored.pending(today).first.date, '2026-11-30');
  });

  test('cicilan berbatas: berhenti, bisa dibayar dari rekening lain', () async {
    final cash = await repo.createAccount(
      name: 'Dompet',
      kind: AccountKind.cash,
      date: today,
      openingBalance: 500000,
    );
    final id = await repo.saveRule(
      name: 'Cicilan HP',
      kind: TxKind.expense,
      accountId: bank.ledgerAccountId,
      otherId: await category(),
      frequency: Frequency.monthly,
      startDate: '2027-01-05',
      endDate: '2027-03-05',
      amount: 100000,
    );
    expect((await only()).pending(today).map((o) => o.date), [
      '2027-01-05',
      '2027-02-05',
      '2027-03-05',
    ]);
    await expectLater(
      repo.confirmOccurrence(id, '2027-04-05', date: today),
      throwsA(isA<LedgerError>()),
    );

    await repo.confirmOccurrence(
      id,
      '2027-01-05',
      date: today,
      accountId: cash.ledgerAccountId,
    );
    expect(await money(), 1000000);
    expect(await repo.balance(cash.ledgerAccountId), 400000);
    final status = await only();
    expect((status.paidCount, status.allDates.length), (1, 3));

    // Yang sudah dibayar tidak boleh dihapus atau digeser jadwalnya.
    await expectLater(repo.deleteRule(id), throwsA(isA<LedgerError>()));
    await expectLater(
      repo.saveRule(
        id: id,
        name: 'Cicilan HP',
        kind: TxKind.expense,
        accountId: bank.ledgerAccountId,
        otherId: await category(),
        frequency: Frequency.monthly,
        startDate: '2027-01-10',
        endDate: '2027-03-10',
        amount: 100000,
      ),
      throwsA(isA<LedgerError>()),
    );
  });

  test('sekali bayar: satu jadwal, bisa dihapus jika belum dibayar', () async {
    final id = await repo.saveRule(
      name: 'Pajak motor',
      kind: TxKind.expense,
      accountId: bank.ledgerAccountId,
      otherId: await category(),
      frequency: Frequency.once,
      startDate: '2027-02-01',
      amount: 250000,
    );
    expect((await only()).pending(today).map((o) => o.date), ['2027-02-01']);
    await repo.deleteRule(id);
    expect(await repo.recurringStatuses(), isEmpty);
  });
}
