import 'package:flutter/material.dart';

/// Entrada em cascata sutil (item 6): fade + subida de 10dp.
/// O atraso vem da duração maior por índice, limitado aos 10
/// primeiros — sem controller próprio, sem dependência nova, e sem
/// replay quando a lista recarrega (o tween é constante).
/// Widget compartilhado pelo Rastreio e pela Home; cada tela mantém
/// o seu tempo exato (base/passo/curva próprios).
class StaggerIn extends StatelessWidget {
  final int index;
  final Widget child;

  /// Duração base em ms (Rastreio: 160; Home: 150).
  final int baseMs;

  /// Ms somados por índice (Rastreio: 30; Home: 35).
  final int stepMs;
  final Curve curve;

  const StaggerIn({
    super.key,
    required this.index,
    required this.child,
    this.baseMs = 160,
    this.stepMs = 30,
    this.curve = Curves.easeOut,
  });

  @override
  Widget build(BuildContext context) {
    // clamp manual: int.clamp devolve num e Duration exige int.
    final step = index > 9 ? 9 : index;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: baseMs + step * stepMs),
      curve: curve,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 10 * (1 - value)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}
