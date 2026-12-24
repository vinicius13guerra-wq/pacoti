import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../config/app_theme.dart';
import '../models/package.dart';

class PackageCard extends StatelessWidget {
  final Package package;
  final VoidCallback? onTap;
  final VoidCallback? onNotify;
  final VoidCallback? onMarkDelivered;
  final bool showActions;

  /// Modo de seleção (Rastreio > excluir): mostra um checkbox no
  /// card e destaca a seleção. Sem ele, o card se comporta como antes.
  final bool showSelection;
  final bool selected;
  final ValueChanged<bool?>? onSelectionChanged;
  final VoidCallback? onLongPress;

  const PackageCard({
    super.key,
    required this.package,
    this.onTap,
    this.onNotify,
    this.onMarkDelivered,
    this.showActions = true,
    this.showSelection = false,
    this.selected = false,
    this.onSelectionChanged,
    this.onLongPress,
  });

  /// Cores do selo de status (fundo, texto) conforme o manual:
  /// pendente = âmbar; entregue = marrom neutro; cancelado = erro.
  /// No escuro usam as variantes dark (fundo escuro + texto claro)
  /// para manter o contraste — as cores claras fixas sumiam sobre
  /// o card escuro.
  (Color, Color) _statusColors(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    switch (package.status) {
      case 'recebido':
        return (
          isDark
              ? AppColors.darkPendingContainer
              : AppColors.pendingContainer,
          isDark ? AppColors.darkPending : AppColors.pending,
        );
      case 'entregue':
        return (
          colorScheme.surfaceContainerHighest,
          colorScheme.onSurfaceVariant,
        );
      case 'cancelado':
        return (
          isDark
              ? AppColors.darkErrorContainer
              : AppColors.errorContainer,
          isDark ? AppColors.darkError : AppColors.error,
        );
      default:
        return (
          colorScheme.surfaceContainerHighest,
          colorScheme.onSurfaceVariant,
        );
    }
  }

  String _getStatusLabel(BuildContext context) {
    switch (package.status) {
      case 'recebido':
        return 'Recebido';
      case 'entregue':
        return 'Entregue';
      case 'cancelado':
        return 'Cancelado';
      default:
        return package.status;
    }
  }

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('dd/MM/yyyy');
    final timeFormat = DateFormat('HH:mm');
    final (statusBg, statusFg) = _statusColors(context);
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Azul #2879E4 como texto sobre fundo escuro tem contraste
    // insuficiente; no escuro usa o azul claro #6FA8F0.
    final azulText = isDark ? AppColors.azulOnDark : AppColors.azul;
    final pendingBg = isDark
        ? AppColors.darkPendingContainer
        : AppColors.pendingContainer;
    final pendingFg =
        isDark ? AppColors.darkPending : AppColors.pending;

    return Card(
      color: Theme.of(context).cardTheme.color ?? Theme.of(context).colorScheme.surface,
      // No modo de seleção, o card selecionado ganha destaque.
      child: InkWell(
        onTap: showSelection
            ? () => onSelectionChanged?.call(!selected)
            : onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          decoration: BoxDecoration(
            color: showSelection && selected
                ? colorScheme.primaryContainer.withValues(alpha: 0.35)
                : null,
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (showSelection)
                    Checkbox(
                      value: selected,
                      onChanged: onSelectionChanged,
                      visualDensity: VisualDensity.compact,
                    ),
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: statusBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      package.status == 'entregue'
                          ? Icons.check_circle
                          : package.status == 'cancelado'
                              ? Icons.cancel
                              : Icons.inventory_2,
                      color: statusFg,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          package.packageCode ?? 'Sem código',
                          style: textTheme.titleMedium?.copyWith(
                            color: colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          package.deliveryTypeName,
                          style: textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: statusBg,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      _getStatusLabel(context),
                      style: textTheme.labelMedium?.copyWith(
                        color: statusFg,
                      ),
                    ),
                  ),
                ],
              ),
              if (package.resident != null) ...[
                const SizedBox(height: 12),
                Divider(height: 1, color: colorScheme.outline),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(Icons.person_outline,
                        size: 18, color: colorScheme.onSurfaceVariant),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        package.resident!.fullName,
                        style: textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ),
                    Text(
                      'Bloco ${package.resident!.block}, Apto ${package.resident!.apartment}',
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.access_time,
                      size: 14, color: colorScheme.onSurfaceVariant),
                  const SizedBox(width: 4),
                  Text(
                    // data_recebimento é TIMESTAMPTZ: o parse vem em
                    // UTC e precisa de .toLocal() para exibir a hora
                    // certa (sem ele, 3h a menos no Brasil).
                    'Recebido em ${dateFormat.format(package.receivedAt.toLocal())} às ${timeFormat.format(package.receivedAt.toLocal())}',
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              if (package.lastNotifiedAt != null) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(Icons.chat_rounded,
                        size: 14, color: azulText),
                    const SizedBox(width: 4),
                    Text(
                      'Notificado em ${dateFormat.format(package.lastNotifiedAt!.toLocal())} às ${timeFormat.format(package.lastNotifiedAt!.toLocal())}',
                      style: textTheme.bodySmall?.copyWith(
                            color: azulText,
                          ),
                    ),
                  ],
                ),
              ] else ...[
                // Ainda não avisada: selo âmbar de pendente — vale
                // para todos os status, uma entregue que nunca foi
                // avisada continua aqui.
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 4),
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
                        'Não avisada ainda',
                        style: textTheme.labelMedium?.copyWith(
                          color: pendingFg,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (package.status == 'entregue' &&
                  package.deliveredAt != null) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(Icons.check_circle_outline,
                        size: 14, color: colorScheme.onSurfaceVariant),
                    const SizedBox(width: 4),
                    Text(
                      'Entregue em ${dateFormat.format(package.deliveredAt!.toLocal())} às ${timeFormat.format(package.deliveredAt!.toLocal())}',
                      style: textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ],
              if (package.customDeliveryType != null &&
                  package.customDeliveryType!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(Icons.edit_outlined,
                        size: 14, color: colorScheme.onSurfaceVariant),
                    const SizedBox(width: 4),
                    Text(
                      'Transportadora: ${package.customDeliveryType}',
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
              if (showActions &&
                  package.status == 'recebido' &&
                  (onMarkDelivered != null || onNotify != null)) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (onNotify != null) ...[
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: onNotify,
                          icon: const Icon(Icons.notifications_active_rounded,
                              size: 18),
                          label: const Text('Notificar'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: colorScheme.onSurface,
                            side: BorderSide(color: colorScheme.outline),
                          ),
                        ),
                      ),
                      if (onMarkDelivered != null) const SizedBox(width: 10),
                    ],
                    if (onMarkDelivered != null)
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: onMarkDelivered,
                          icon: const Icon(Icons.check_rounded, size: 18),
                          label: const Text('Entregar'),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.azul,
                            foregroundColor: AppColors.cardLight,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
