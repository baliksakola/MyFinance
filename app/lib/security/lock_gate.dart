import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../format.dart';
import '../providers.dart';
import 'pin_pad.dart';
import 'vault.dart';

const autoLockAfter = Duration(seconds: 30);

/// Menutup seluruh aplikasi sampai PIN atau biometrik berhasil.
class LockGate extends ConsumerStatefulWidget {
  const LockGate({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<LockGate> createState() => _LockGateState();
}

class _LockGateState extends ConsumerState<LockGate>
    with WidgetsBindingObserver {
  bool? _hasPin;
  var _locked = true;
  var _covered = false;
  var _biometric = false;
  String? _firstPin;
  var _message = '';
  DateTime? _leftAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _load() async {
    final vault = ref.read(vaultProvider);
    final hasPin = await vault.hasPin;
    final biometric = hasPin && await vault.biometricEnabled;
    if (!mounted) return;
    setState(() {
      _hasPin = hasPin;
      _biometric = biometric;
    });
    if (biometric) await _unlockWithBiometric();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final clock = ref.read(clockProvider);
    if (state == AppLifecycleState.resumed) {
      final left = _leftAt;
      _leftAt = null;
      final lock = left != null && clock().difference(left) >= autoLockAfter;
      setState(() {
        _covered = false;
        if (lock) _locked = true;
      });
      if (lock) _load();
    } else {
      if (state != AppLifecycleState.inactive) _leftAt ??= clock();
      setState(() => _covered = true);
    }
  }

  Future<void> _unlockWithBiometric() async {
    final ok = await ref
        .read(biometricsProvider)
        .authenticate(context.t.unlockReason);
    if (ok && mounted) setState(() => _locked = false);
  }

  Future<void> _create(String pin) async {
    final t = context.t;
    if (_firstPin == null) {
      setState(() {
        _firstPin = pin;
        _message = '';
      });
    } else if (_firstPin != pin) {
      setState(() {
        _firstPin = null;
        _message = t.pinMismatch;
      });
    } else {
      await ref.read(vaultProvider).setPin(pin);
      if (!mounted) return;
      setState(() {
        _hasPin = true;
        _locked = false;
        _firstPin = null;
        _message = '';
      });
    }
  }

  Future<void> _check(String pin) async {
    final t = context.t;
    final vault = ref.read(vaultProvider);
    final result = await vault.checkPin(pin);
    final wait = (await vault.blockedFor()).inSeconds + 1;
    if (!mounted) return;
    setState(() {
      _locked = result != PinResult.ok;
      _message = switch (result) {
        PinResult.ok => '',
        PinResult.wrong => t.pinWrong,
        _ => t.pinBlocked(wait),
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final show = _locked || _covered;
    return Stack(
      children: [
        // Tetap terpasang agar isian tidak hilang, tetapi tidak terlihat.
        Offstage(
          offstage: show,
          child: ExcludeFocus(excluding: show, child: widget.child),
        ),
        if (show)
          Positioned.fill(
            child: Material(
              color: Theme.of(context).colorScheme.surface,
              child: _covered || _hasPin == null
                  ? const Center(child: Icon(Icons.lock_outline, size: 48))
                  : SafeArea(
                      child: Center(
                        child: SingleChildScrollView(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_hasPin!)
                                PinPad(
                                  key: const ValueKey('unlock'),
                                  title: t.enterPin,
                                  message: _message,
                                  onDone: _check,
                                )
                              else ...[
                                PinPad(
                                  key: ValueKey('create-${_firstPin == null}'),
                                  title: _firstPin == null
                                      ? t.createPin
                                      : t.repeatPin,
                                  message: _message,
                                  onDone: _create,
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Text(
                                    t.pinNoRecovery,
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ],
                              if (_biometric)
                                TextButton.icon(
                                  onPressed: _unlockWithBiometric,
                                  icon: const Icon(Icons.fingerprint),
                                  label: Text(t.useBiometric),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
            ),
          ),
      ],
    );
  }
}
