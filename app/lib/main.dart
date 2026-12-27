import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'backup/auto_backup.dart';
import 'notify/service.dart';
import 'onboarding/onboarding.dart';
import 'providers.dart';
import 'security/encrypted_database.dart';
import 'security/lock_gate.dart';
import 'security/vault.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final vault = Vault(DeviceSecretStore());

  // Keychain iOS bertahan setelah aplikasi dihapus. Tanpa file database,
  // PIN dan kunci lama tidak berguna, jadi dibersihkan.
  final directory = await getApplicationDocumentsDirectory();
  if (!await File('${directory.path}/$databaseName.sqlite').exists()) {
    await vault.reset();
  }
  final key = await vault.databaseKey();

  runApp(
    ProviderScope(
      overrides: [
        vaultProvider.overrideWithValue(vault),
        databaseProvider.overrideWith((ref) {
          final db = openEncryptedDatabase(key);
          ref.onDispose(db.close);
          return db;
        }),
      ],
      child: FinTrackApp(
        gate: (child) => AutoBackupRunner(
          child: NotificationRunner(
            child: LockGate(child: OnboardingGate(child: child)),
          ),
        ),
      ),
    ),
  );
}
