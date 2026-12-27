import 'package:drift/drift.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:uuid/uuid.dart';

import 'database.dart';
import 'repository.dart';

const maxTags = 10;
const maxTagLength = 30;

/// "liburan, #Kerja" menjadi ['liburan', 'Kerja']; kembar tanpa membedakan
/// huruf besar hanya dipakai sekali.
List<String> parseTags(String text) {
  final found = <String, String>{};
  for (final part in text.split(',')) {
    final name = part
        .trim()
        .replaceFirst(RegExp('^#+'), '')
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ');
    if (name.isNotEmpty) found.putIfAbsent(name.toLowerCase(), () => name);
  }
  return found.values.toList();
}

/// Tag hanya keterangan tambahan; jurnal dan saldo tidak terpengaruh.
extension LedgerTags on LedgerRepository {
  /// Mengganti seluruh tag transaksi [transactionId].
  Future<void> setTags(String transactionId, List<String> names) =>
      db.transaction(() async {
        final clean = parseTags(names.join(','));
        if (clean.length > maxTags) {
          throw const LedgerError('Paling banyak 10 tag per transaksi.');
        }
        if (clean.any((n) => n.length > maxTagLength)) {
          throw const LedgerError('Tag paling panjang 30 huruf.');
        }
        await (db.delete(
          db.transactionTags,
        )..where((t) => t.transactionId.equals(transactionId))).go();
        final known = {
          for (final t in await db.select(db.tags).get())
            t.name.toLowerCase(): t.id,
        };
        for (final name in clean) {
          var id = known[name.toLowerCase()];
          if (id == null) {
            id = const Uuid().v4();
            await db
                .into(db.tags)
                .insert(TagsCompanion.insert(id: id, name: name));
          }
          await db
              .into(db.transactionTags)
              .insert(
                TransactionTagsCompanion.insert(
                  transactionId: transactionId,
                  tagId: id,
                ),
              );
        }
      });

  /// Nama tag per id transaksi, urut abjad.
  Future<Map<String, List<String>>> tagsByTransaction() async {
    final rows = await (db.select(db.transactionTags).join([
      innerJoin(db.tags, db.tags.id.equalsExp(db.transactionTags.tagId)),
    ])..orderBy([OrderingTerm.asc(db.tags.name)])).get();
    final result = <String, List<String>>{};
    for (final row in rows) {
      result
          .putIfAbsent(
            row.readTable(db.transactionTags).transactionId,
            () => [],
          )
          .add(row.readTable(db.tags).name);
    }
    return result;
  }

  Future<void> copyTags(String from, String to) async =>
      setTags(to, (await tagsByTransaction())[from] ?? const []);
}
