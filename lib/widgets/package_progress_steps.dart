import 'package:flutter/material.dart';
import 'package:icons_d2/vadivam.dart';

import '../config/app_theme.dart';

/// Gradiente de meta (item 9): o progresso da encomenda em 3 passos
/// — recebida → avisada → entregue — em vez de só um selo de status.
/// O passo atual em destaque, os próximos apagados; entregue = 3/3.
/// Widget compartilhado pelo card e pela folha de detalhes.
class PackageProgressSteps extends StatelessWidget {
  final bool notified;
  final bool delivered;

  const PackageProgressSteps({
    super.key,
    required this.notified,
    required this.delivered,
  });

  /// Passo atual (0 recebida, 1 avisada, 2 entregue); -1 = tudo feito.
  int get _current => delivered ? -1 : (notified ? 2 : 1);

  bool _done(int i) => _current == -1 || i < _current;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    const labels = ['Recebida', 'Avisada', 'Entregue'];
    final current = _current;

    Widget dot(int i) {
      final done = _done(i);
      final isCurrent = i == current;
      return Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: done
              ? AppColors.azul
              : colorScheme.surfaceContainerHighest,
          border: isCurrent
              ? Border.all(color: AppColors.azul, width: 2)
              : null,
        ),
        child: Center(
          child: done
              ? const VadivamIcon(VadivamIcons.check, size: 16, color: Colors.white)
              : Text(
                  '${i + 1}',
                  style: textTheme.labelMedium?.copyWith(
                    color: isCurrent
                        ? AppColors.azul
                        : colorScheme.onSurfaceVariant,
                    fontWeight:
                        isCurrent ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
        ),
      );
    }

    Widget line(int i) {
      // O trecho antes do passo i: azul quando o passo anterior já
      // foi feito (ou tudo feito).
      final filled = current == -1 || i <= current;
      return Expanded(
        child: Container(
          height: 2,
          color: filled ? AppColors.azul : colorScheme.outlineVariant,
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [dot(0), line(1), dot(1), line(2), dot(2)],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            for (var i = 0; i < 3; i++)
              Expanded(
                child: Text(
                  labels[i],
                  textAlign: TextAlign.center,
                  style: textTheme.labelSmall?.copyWith(
                    color: _done(i) || i == current
                        ? colorScheme.onSurface
                        : colorScheme.onSurfaceVariant,
                    fontWeight:
                        i == current ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
