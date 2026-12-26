import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'format.dart';
import 'security/biometrics.dart';
import 'security/vault.dart';

/// Diisi di main() setelah kunci enkripsi dibaca.
final databaseProvider = Provider<FinTrackDatabase>(
  (ref) => throw UnimplementedError('Database belum dibuka.'),
);

final vaultProvider = Provider((ref) => Vault(DeviceSecretStore()));

final biometricsProvider = Provider<Biometrics>((ref) => DeviceBiometrics());

final repositoryProvider = Provider(
  (ref) => LedgerRepository(ref.watch(databaseProvider)),
);

final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final snapshotProvider = StreamProvider<Snapshot>((ref) {
  final month = isoDate(ref.watch(clockProvider)()).substring(0, 7);
  return ref.watch(repositoryProvider).watchSnapshot(month);
});

final hideAmountsProvider = StateProvider<bool>((ref) => false);

typedef ReportQuery = ({
  String start,
  String end,
  String? accountId,
  String? categoryId,
  TxKind? kind,
});

final reportProvider = FutureProvider.autoDispose.family<Report, ReportQuery>((
  ref,
  q,
) {
  // Dihitung ulang setiap kali data berubah.
  ref.watch(snapshotProvider);
  return ref
      .watch(repositoryProvider)
      .report(
        q.start,
        q.end,
        accountId: q.accountId,
        categoryId: q.categoryId,
        kind: q.kind,
      );
});
