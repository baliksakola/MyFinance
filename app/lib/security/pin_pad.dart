import 'package:flutter/material.dart';

import 'vault.dart';

/// Papan angka sendiri, tanpa keyboard sistem.
class PinPad extends StatefulWidget {
  const PinPad({
    super.key,
    required this.title,
    required this.onDone,
    this.message = '',
    this.enabled = true,
  });
  final String title;
  final String message;
  final bool enabled;
  final Future<void> Function(String pin) onDone;

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> {
  var _pin = '';
  var _busy = false;

  Future<void> _press(String digit) async {
    if (_busy || !widget.enabled || _pin.length >= pinLength) return;
    setState(() => _pin += digit);
    if (_pin.length < pinLength) return;
    _busy = true;
    await widget.onDone(_pin);
    if (mounted) {
      setState(() {
        _pin = '';
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget key(Widget child, VoidCallback? onTap) => SizedBox(
      width: 80,
      height: 64,
      child: TextButton(onPressed: onTap, child: child),
    );
    Widget digit(String d) =>
        key(Text(d, style: theme.textTheme.headlineSmall), () => _press(d));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(widget.title, style: theme.textTheme.titleLarge),
        const SizedBox(height: 16),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < pinLength; i++)
              Padding(
                padding: const EdgeInsets.all(6),
                child: Icon(
                  i < _pin.length ? Icons.circle : Icons.circle_outlined,
                  size: 16,
                  color: theme.colorScheme.primary,
                ),
              ),
          ],
        ),
        SizedBox(
          height: 48,
          child: Center(
            child: Text(
              widget.message,
              textAlign: TextAlign.center,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        ),
        for (final row in const ['123', '456', '789'])
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [for (final d in row.split('')) digit(d)],
          ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(width: 80),
            digit('0'),
            key(const Icon(Icons.backspace_outlined), () {
              if (_pin.isNotEmpty && !_busy) {
                setState(() => _pin = _pin.substring(0, _pin.length - 1));
              }
            }),
          ],
        ),
      ],
    );
  }
}
