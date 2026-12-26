import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Item 9 (1.0.30+31): balança o campo quando o código de retirada
/// está errado — sem dependência nova. Cada toque no contador
/// (`shakeCount`) roda uma oscilação de ~400ms que some sozinha.
///
/// Uso: envolva o TextFormField do código e incremente o contador
/// no erro; combine com `errorText` no campo (borda vermelha).
class ShakeField extends StatelessWidget {
  final int shakeCount;
  final Widget child;

  const ShakeField({
    super.key,
    required this.shakeCount,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: shakeCount.toDouble()),
      duration: const Duration(milliseconds: 400),
      builder: (context, value, child) {
        final frac = value - value.floor();
        final offset = math.sin(frac * 4 * math.pi) * (1 - frac) * 8;
        return Transform.translate(
          offset: Offset(offset, 0),
          child: child,
        );
      },
      child: child,
    );
  }
}
