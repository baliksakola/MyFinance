import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../format.dart';
import '../providers.dart';
import '../security/pin_pad.dart';
import '../security/vault.dart';

class SecurityScreen extends ConsumerStatefulWidget {
  const SecurityScreen({super.key});

  @override
  ConsumerState<SecurityScreen> createState() => _SecurityScreenState();
}

enum _Step { menu, current, next, repeat }

class _SecurityScreenState extends ConsumerState<SecurityScreen> {
  var _step = _Step.menu;
  var _biometric = false;
  var _available = false;
  var _next = '';
  var _message = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final enabled = await ref.read(vaultProvider).biometricEnabled;
    final available = await ref.read(biometricsProvider).available();
    if (mounted) {
      setState(() {
        _biometric = enabled;
        _available = available;
      });
    }
  }

  Future<void> _toggle(bool value) async {
    // Mengaktifkan harus dibuktikan dulu dengan biometrik.
    if (value &&
        !await ref
            .read(biometricsProvider)
            .authenticate(context.t.unlockReason)) {
      return;
    }
    await ref.read(vaultProvider).setBiometric(value);
    if (mounted) setState(() => _biometric = value);
  }

  Future<void> _pin(String pin) async {
    final t = context.t;
    final vault = ref.read(vaultProvider);
    var step = _step;
    var message = '';
    if (step == _Step.current) {
      final result = await vault.checkPin(pin);
      if (result == PinResult.ok) {
        step = _Step.next;
      } else {
        message = result == PinResult.wrong
            ? t.pinWrong
            : t.pinBlocked((await vault.blockedFor()).inSeconds + 1);
      }
    } else if (step == _Step.next) {
      _next = pin;
      step = _Step.repeat;
    } else if (pin == _next) {
      await vault.setPin(pin);
      step = _Step.menu;
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(t.saved)));
      }
    } else {
      step = _Step.next;
      message = t.pinMismatch;
    }
    if (mounted) {
      setState(() {
        _step = step;
        _message = message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    if (_step != _Step.menu) {
      return Center(
        child: SingleChildScrollView(
          child: PinPad(
            key: ValueKey(_step),
            title: switch (_step) {
              _Step.current => t.currentPin,
              _Step.next => t.createPin,
              _ => t.repeatPin,
            },
            message: _message,
            onDone: _pin,
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(t.security, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 16),
        ListTile(
          leading: const Icon(Icons.pin_outlined),
          title: Text(t.changePin),
          onTap: () => setState(() => _step = _Step.current),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.fingerprint),
          title: Text(t.useBiometric),
          value: _biometric,
          onChanged: _available || _biometric ? _toggle : null,
        ),
      ],
    );
  }
}
