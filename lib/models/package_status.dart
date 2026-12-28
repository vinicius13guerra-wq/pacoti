import 'package:flutter/material.dart';

import '../config/app_theme.dart';

/// Status de uma encomenda. A conversão string <-> enum acontece
/// só na borda do banco (`Package.fromJson`); em memória o status
/// é sempre este enum — um status digitado errado não compila mais
/// nem cai num `default:` silencioso.
enum PackageStatus {
  recebido,
  entregue,
  cancelado;

  /// Rótulo exibido no selo de status.
  String get label => switch (this) {
        recebido => 'Recebido',
        entregue => 'Entregue',
        cancelado => 'Cancelado',
      };

  /// Encomenda ainda na portaria, aguardando retirada.
  bool get isPending => this == recebido;

  bool get isDelivered => this == entregue;

  bool get isCancelled => this == cancelado;

  /// Valor gravado no banco (`status`).
  String get dbValue => name;

  /// DB string -> enum. Valor ausente ou desconhecido vira
  /// `recebido` (mesmo fallback que o `fromJson` usava antes).
  static PackageStatus fromDbValue(String? value) => switch (value) {
        'entregue' => entregue,
        'cancelado' => cancelado,
        _ => recebido,
      };

  /// DB string -> enum, ou null quando não é um status válido
  /// (inclui 'todos', que é filtro de tela, não status).
  static PackageStatus? tryFromDbValue(String? value) => switch (value) {
        'recebido' => recebido,
        'entregue' => entregue,
        'cancelado' => cancelado,
        _ => null,
      };

  /// Cores do selo de status (fundo, texto) conforme o manual:
  /// pendente = âmbar; entregue = marrom neutro; cancelado = erro.
  /// No escuro usam as variantes dark (fundo escuro + texto claro)
  /// para manter o contraste — as cores claras fixas sumiam sobre
  /// o card escuro.
  (Color, Color) colors(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    switch (this) {
      case recebido:
        return (
          isDark
              ? AppColors.darkPendingContainer
              : AppColors.pendingContainer,
          isDark ? AppColors.darkPending : AppColors.pending,
        );
      case entregue:
        return (
          colorScheme.surfaceContainerHighest,
          colorScheme.onSurfaceVariant,
        );
      case cancelado:
        return (
          isDark
              ? AppColors.darkErrorContainer
              : AppColors.errorContainer,
          isDark ? AppColors.darkError : AppColors.error,
        );
    }
  }

  /// Cor única do status (folha de detalhes): o mesmo valor do
  /// texto do selo do card — pendente = âmbar, entregue = texto
  /// secundário, cancelado = erro do tema.
  Color color(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    switch (this) {
      case recebido:
        return isDark ? AppColors.darkPending : AppColors.pending;
      case entregue:
        return Theme.of(context).colorScheme.onSurfaceVariant;
      case cancelado:
        return Theme.of(context).colorScheme.error;
    }
  }
}
