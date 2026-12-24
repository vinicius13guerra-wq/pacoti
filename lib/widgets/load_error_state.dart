import 'package:flutter/material.dart';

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
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_outlined,
              size: 48,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 20),
              label: const Text('Tentar novamente'),
            ),
          ],
        ),
      ),
    );
  }
}
