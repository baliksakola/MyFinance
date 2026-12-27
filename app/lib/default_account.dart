import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers.dart';

/// Akun ledger rekening yang dipilih otomatis saat mencatat transaksi.
final defaultAccountProvider = FutureProvider<String?>((ref) async {
  try {
    return await ref.watch(vaultProvider).store.read('defaultAccount');
  } catch (_) {
    return null;
  }
});
