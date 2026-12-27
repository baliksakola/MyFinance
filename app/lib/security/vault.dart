import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Penyimpanan rahasia. Di perangkat memakai Keystore/Keychain.
abstract class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class DeviceSecretStore implements SecretStore {
  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  @override
  Future<String?> read(String key) => _storage.read(key: key);
  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// PBKDF2-HMAC-SHA256, satu blok (32 byte).
Uint8List pbkdf2(List<int> password, List<int> salt, int iterations) {
  final hmac = Hmac(sha256, password);
  var u = hmac.convert([...salt, 0, 0, 0, 1]).bytes;
  final out = Uint8List.fromList(u);
  for (var i = 1; i < iterations; i++) {
    u = hmac.convert(u).bytes;
    for (var j = 0; j < out.length; j++) {
      out[j] ^= u[j];
    }
  }
  return out;
}

const pinLength = 6;

enum PinResult { ok, wrong, blocked }

/// Kunci database, PIN, dan pembatasan percobaan.
class Vault {
  Vault(this.store, {this.iterations = 100000, DateTime Function()? clock})
    : _now = clock ?? DateTime.now;

  final SecretStore store;
  final int iterations;
  final DateTime Function() _now;

  static const _keys = [
    'dbKey', 'pin', 'fails', 'blockedUntil', 'biometric', //
    'backupKey',
    'autoBackup',
    'lastBackup',
    'lastAuto',
    'backupFailed',
    'notify',
    'notified',
    'dashboard',
    'onboarded',
    'insights',
    'search',
    'defaultAccount',
  ];

  List<int> _random(int length) {
    final random = Random.secure();
    return [for (var i = 0; i < length; i++) random.nextInt(256)];
  }

  Future<void> reset() async {
    for (final key in _keys) {
      await store.delete(key);
    }
  }

  /// Kunci acak 256-bit; dibuat sekali. Tidak diturunkan dari PIN.
  Future<String> databaseKey() async {
    final existing = await store.read('dbKey');
    if (existing != null) return existing;
    final key = [
      for (final b in _random(32)) b.toRadixString(16).padLeft(2, '0'),
    ].join();
    await store.write('dbKey', key);
    return key;
  }

  Future<bool> get hasPin async => await store.read('pin') != null;

  Future<void> setPin(String pin) async {
    if (!RegExp('^\\d{$pinLength}\$').hasMatch(pin)) {
      throw ArgumentError('PIN harus $pinLength angka.');
    }
    final salt = _random(16);
    final hash = pbkdf2(utf8.encode(pin), salt, iterations);
    await store.write('pin', '${base64Encode(salt)}:${base64Encode(hash)}');
    await store.delete('fails');
    await store.delete('blockedUntil');
  }

  /// Sisa waktu tunggu setelah terlalu banyak percobaan salah.
  Future<Duration> blockedFor() async {
    final until = int.tryParse(await store.read('blockedUntil') ?? '');
    if (until == null) return Duration.zero;
    final left = DateTime.fromMillisecondsSinceEpoch(until).difference(_now());
    return left.isNegative ? Duration.zero : left;
  }

  /// Setelah 5 kali salah: tunggu 30 detik, lalu berlipat (maksimum 1 jam).
  Future<PinResult> checkPin(String pin) async {
    if (await blockedFor() > Duration.zero) return PinResult.blocked;
    final parts = (await store.read('pin'))!.split(':');
    final expected = base64Decode(parts[1]);
    final actual = pbkdf2(utf8.encode(pin), base64Decode(parts[0]), iterations);
    var difference = 0;
    for (var i = 0; i < expected.length; i++) {
      difference |= expected[i] ^ actual[i];
    }
    if (difference == 0) {
      await store.delete('fails');
      await store.delete('blockedUntil');
      return PinResult.ok;
    }
    final fails = (int.tryParse(await store.read('fails') ?? '') ?? 0) + 1;
    await store.write('fails', '$fails');
    if (fails < 5) return PinResult.wrong;
    final seconds = min(3600, 30 * (1 << min(fails - 5, 7)));
    await store.write(
      'blockedUntil',
      '${_now().add(Duration(seconds: seconds)).millisecondsSinceEpoch}',
    );
    return PinResult.blocked;
  }

  Future<bool> get biometricEnabled async =>
      await store.read('biometric') == '1';
  Future<void> setBiometric(bool enabled) =>
      store.write('biometric', enabled ? '1' : '0');
}
