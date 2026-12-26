import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:fintrack/app.dart';
import 'package:fintrack/providers.dart';
import 'package:fintrack/security/biometrics.dart';
import 'package:fintrack/security/encrypted_database.dart';
import 'package:fintrack/security/lock_gate.dart';
import 'package:fintrack/security/vault.dart';
import 'package:fintrack_data/fintrack_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class MemoryStore implements SecretStore {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
}

class NoBiometrics implements Biometrics {
  @override
  Future<bool> available() async => false;
  @override
  Future<bool> authenticate(String reason) async => false;
}

Future<void> enter(WidgetTester tester, String pin) async {
  for (final digit in pin.split('')) {
    await tester.tap(find.widgetWithText(TextButton, digit));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  test('PBKDF2 cocok dengan vektor uji', () {
    final hex = pbkdf2(
      utf8.encode('password'),
      utf8.encode('salt'),
      1,
    ).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    expect(
      hex,
      '120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b',
    );
  });

  test('PIN tidak disimpan polos dan percobaan dibatasi', () async {
    var now = DateTime(2026, 12, 26, 12);
    final store = MemoryStore();
    final vault = Vault(store, iterations: 2, clock: () => now);
    await vault.setPin('123456');
    expect(store.values.values.join(), isNot(contains('123456')));
    for (var i = 0; i < 4; i++) {
      expect(await vault.checkPin('000000'), PinResult.wrong);
    }
    expect(await vault.checkPin('000000'), PinResult.blocked);
    expect(await vault.checkPin('123456'), PinResult.blocked);
    now = now.add(const Duration(seconds: 31));
    expect(await vault.checkPin('123456'), PinResult.ok);
  });

  test('kunci database acak dan tetap', () async {
    final vault = Vault(MemoryStore());
    final key = await vault.databaseKey();
    expect(key, matches(RegExp(r'^[0-9a-f]{64}$')));
    expect(await vault.databaseKey(), key);
    expect(await Vault(MemoryStore()).databaseKey(), isNot(key));
  });

  test('file database terenkripsi', () async {
    final dir = await Directory.systemTemp.createTemp('fintrack');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/uji.sqlite');
    FinTrackDatabase open(String key) => FinTrackDatabase(
      NativeDatabase(file, setup: (db) => applyKey(db, key)),
    );

    var db = open('kunci-benar');
    await LedgerRepository(db).createAccount(
      name: 'REKENING-RAHASIA',
      kind: AccountKind.bank,
      date: '2026-12-26',
      openingBalance: 1000,
    );
    await db.close();

    final raw = latin1.decode(await file.readAsBytes());
    expect(raw, isNot(startsWith('SQLite format 3')));
    expect(raw, isNot(contains('REKENING-RAHASIA')));

    db = open('kunci-salah');
    await expectLater(db.select(db.accounts).get(), throwsA(anything));
    await db.close();

    db = open('kunci-benar');
    expect(
      (await db.select(db.accounts).get()).single.name,
      'REKENING-RAHASIA',
    );
    await db.close();
  });

  testWidgets('buat PIN, terkunci otomatis, lalu buka', (tester) async {
    var now = DateTime(2026, 12, 26, 12);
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
          clockProvider.overrideWithValue(() => now),
          vaultProvider.overrideWithValue(Vault(MemoryStore(), iterations: 2)),
          biometricsProvider.overrideWithValue(NoBiometrics()),
        ],
        child: FinTrackApp(
          locale: const Locale('id'),
          gate: (child) => LockGate(child: child),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Beranda'), findsNothing);
    await enter(tester, '123456');
    await enter(tester, '123456');
    expect(find.text('Beranda'), findsOneWidget);

    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    now = now.add(const Duration(minutes: 1));
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(find.text('Masukkan PIN'), findsOneWidget);
    expect(find.text('Beranda'), findsNothing);

    await enter(tester, '999999');
    expect(find.text('PIN salah'), findsOneWidget);
    await enter(tester, '123456');
    expect(find.text('Beranda'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    await db.close();
  });
}
