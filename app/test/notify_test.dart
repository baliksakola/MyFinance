import 'package:drift/native.dart';
import 'package:fintrack/l10n/gen/app_localizations.dart';
import 'package:fintrack/notify/notifier.dart';
import 'package:fintrack/notify/planner.dart';
import 'package:fintrack/notify/service.dart';
import 'package:fintrack/security/vault.dart';
import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

class _Store implements SecretStore {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
}

class _FakeNotifier implements LocalNotifier {
  var scheduled = <Reminder>[];
  final shown = <String>[];
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<void> replaceScheduled(List<Reminder> reminders) async =>
      scheduled = reminders;
  @override
  Future<void> showNow(int id, String title, String body) async =>
      shown.add(body);
}

void main() {
  late FinTrackDatabase db;
  late LedgerRepository repo;
  late AccountRow bank;
  final now = DateTime(2026, 12, 26, 12);
  final t = lookupAppLocalizations(const Locale('id'));

  setUpAll(() => initializeDateFormatting('id'));

  setUp(() async {
    db = FinTrackDatabase(NativeDatabase.memory());
    repo = LedgerRepository(db);
    bank = await repo.createAccount(
      name: 'Bank',
      kind: AccountKind.bank,
      date: '2026-12-26',
      openingBalance: 1000000,
    );
    await repo.createCategory('Tagihan', LedgerType.expense);
    final category = (await db.select(db.categories).get()).single;
    await repo.saveRule(
      name: 'Listrik',
      kind: TxKind.expense,
      accountId: bank.ledgerAccountId,
      otherId: category.ledgerAccountId,
      frequency: Frequency.monthly,
      startDate: '2027-01-05',
      amount: 150000,
    );
    await repo.createDebt(
      type: DebtType.debt,
      party: 'PayLater',
      principal: 200000,
      startDate: '2026-12-26',
      dueDate: '2027-01-10',
      installments: 2,
    );
    await repo.createBudget(
      categoryId: null,
      amount: 100000,
      period: BudgetPeriod.monthly,
      start: '2026-12-01',
      end: '2026-12-31',
    );
    final id = await repo.createDraft(
      kind: TxKind.expense,
      amount: 90000,
      debitLedgerAccountId: category.ledgerAccountId,
      creditLedgerAccountId: bank.ledgerAccountId,
      date: '2026-12-26',
    );
    await repo.post(id);
  });
  tearDown(() => db.close());

  Future<Snapshot> data() => repo.snapshot('2026-12');
  const on = NotifySettings(bills: true, debts: true, budgets: true);

  test('jadwal H-1, tanpa nama dan nominal secara bawaan', () async {
    final plan = planReminders(await data(), on, now, t);
    expect(plan.first.at, DateTime(2027, 1, 4, 9));
    expect(plan[1].at, DateTime(2027, 1, 5, 9)); // hari jatuh tempo tagihan
    expect(plan[2].at, DateTime(2027, 1, 9, 9));
    expect(plan.length, 8);
    for (final r in plan) {
      expect(r.body, isNot(contains('Listrik')));
      expect(r.body, isNot(contains('PayLater')));
      expect(r.body, isNot(contains('Rp')));
    }
    final detailed = planReminders(
      await data(),
      on.copyWith(details: true),
      now,
      t,
    );
    expect(detailed.first.body, contains('Listrik'));
    expect(detailed.first.body, contains('Rp150.000'));
  });

  test('mati semua: tidak ada jadwal atau peringatan', () async {
    const off = NotifySettings();
    expect(planReminders(await data(), off, now, t), isEmpty);
    expect(budgetAlerts(await data(), off, now, t), isEmpty);
  });

  test('peringatan anggaran tidak diulang', () async {
    final store = _Store();
    final notifier = _FakeNotifier();
    await store.write('notify', on.encode());
    await syncNotifications(notifier, store, await data(), now, t);
    await syncNotifications(notifier, store, await data(), now, t);
    expect(notifier.shown, hasLength(1));
    expect(notifier.scheduled, hasLength(8));
  });
}
