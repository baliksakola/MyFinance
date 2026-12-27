import 'package:drift/native.dart';
import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FinTrackDatabase db;
  late LedgerRepository repo;

  setUp(() async {
    db = FinTrackDatabase(NativeDatabase.memory());
    repo = LedgerRepository(db);
    await repo.addCategory('Makanan', LedgerType.expense);
  });
  tearDown(() => db.close());

  Matcher fails() => throwsA(isA<LedgerError>());

  test('nama unik per jenis', () async {
    await expectLater(
      repo.addCategory(' makanan ', LedgerType.expense),
      fails(),
    );
    await expectLater(repo.addCategory('  ', LedgerType.expense), fails());
    await repo.addCategory('Makanan', LedgerType.income);
    expect(await repo.allCategories(), hasLength(2));
  });

  test('ganti nama ikut tampil di riwayat; arsip tidak menghapus', () async {
    final id = (await repo.allCategories()).single.category.id;
    await repo.renameCategory(id, 'Makan & Minum');
    var data = await repo.snapshot('2026-12');
    expect(data.names[id], 'Makan & Minum');
    await repo.renameCategory(id, 'makan & minum');

    await repo.setCategoryArchived(id, true);
    data = await repo.snapshot('2026-12');
    expect(data.categories, isEmpty);
    expect(data.names[id], 'makan & minum');
    await expectLater(
      repo.addCategory('Makan & Minum', LedgerType.expense),
      fails(),
    );
    await repo.setCategoryArchived(id, false);
    expect((await repo.snapshot('2026-12')).categories, hasLength(1));
  });
}
