import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../providers.dart';
import 'service.dart';

final backupServiceProvider = Provider(
  (ref) => BackupService(
    ref.watch(databaseProvider),
    ref.watch(vaultProvider).store,
    () async =>
        Directory('${(await getApplicationDocumentsDirectory()).path}/backup'),
    clock: ref.watch(clockProvider),
  ),
);
