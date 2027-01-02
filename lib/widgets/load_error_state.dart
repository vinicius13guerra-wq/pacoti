import 'package:flutter/material.dart';
import 'package:icons_d2/vadivam.dart';

import '../config/app_theme.dart';

/// Estado de erro de carregamento (R5): quando a rede falha, a tela
/// mostra uma mensagem clara e um botão "Tentar novamente" em vez
/// de uma lista vazia que parece não ter dados. Usado na Home, no
/// Rastreio e em Moradores.
class LoadErrorState extends StatelessWidget {
  const LoadErrorState({
    super.key,
    required this.message,
    required this.onRetry,
  });

  /// Mensagem de erro amigável (ex.: 'Sem conexão com a internet').
  final String message;

  /// Chamado ao tocar em "Tentar novamente".
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            VadivamIcon(
              VadivamIcons.cloudOff,
              size: 48,
              color: isDark ? AppColors.darkError : AppColors.error,
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const VadivamIcon(VadivamIcons.refreshCw, size: 17),
              label: const Text('Tentar novamente'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.azul,
                foregroundColor: AppColors.cardLight,
                minimumSize: const Size(0, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
