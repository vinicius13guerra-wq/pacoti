import 'dart:ui';

import 'package:flutter/material.dart';

import '../config/app_theme.dart';

/// Selo em pílula (padding 10/4, raio 20): fundo + texto com as
/// cores recebidas. Usado pelo selo de status do card e pelos
/// selos de contagem do grupo no Rastreio.
class StatusBadge extends StatelessWidget {
  final Color backgroundColor;
  final Color foregroundColor;
  final String label;

  /// Números tabulares: a contagem do selo muda sem "dançar" a
  /// largura do texto (selos de contagem do grupo).
  final bool tabularFigures;

  const StatusBadge({
    super.key,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.label,
    this.tabularFigures = false,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: textTheme.labelMedium?.copyWith(
          color: foregroundColor,
          fontFeatures:
              tabularFigures ? const [FontFeature.tabularFigures()] : null,
        ),
      ),
    );
  }
}

/// Selo âmbar "Não avisada" (padding 10/4, raio 20, ícone +
/// texto): encomenda que ainda não recebeu o aviso no WhatsApp.
/// Vale para todos os status — uma entregue que nunca foi avisada
/// continua aqui.
class NotNotifiedBadge extends StatelessWidget {
  const NotNotifiedBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pendingBg = isDark
        ? AppColors.darkPendingContainer
        : AppColors.pendingContainer;
    final pendingFg =
        isDark ? AppColors.darkPending : AppColors.pending;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: pendingBg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.notification_important_rounded,
              size: 14, color: pendingFg),
          const SizedBox(width: 4),
          Text(
            'Não avisada',
            style: textTheme.labelMedium?.copyWith(
              color: pendingFg,
            ),
          ),
        ],
      ),
    );
  }
}
