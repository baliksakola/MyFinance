import 'package:drift_flutter/drift_flutter.dart';
import 'package:fintrack_data/fintrack_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'format.dart';

final databaseProvider = Provider<FinTrackDatabase>((ref) {
  final db = FinTrackDatabase(driftDatabase(name: 'fintrack'));
  ref.onDispose(db.close);
  return db;
});

final repositoryProvider = Provider(
  (ref) => LedgerRepository(ref.watch(databaseProvider)),
);

final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final snapshotProvider = StreamProvider<Snapshot>((ref) {
  final month = isoDate(ref.watch(clockProvider)()).substring(0, 7);
  return ref.watch(repositoryProvider).watchSnapshot(month);
});

final hideAmountsProvider = StateProvider<bool>((ref) => false);
