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
  (Color, Color) _statusColors() {
    switch (package.status) {
      case 'recebido':
        return (AppColors.pendingContainer, AppColors.pending);
      case 'entregue':
        return (AppColors.marrom10, AppColors.marrom70);
      case 'cancelado':
        return (AppColors.errorContainer, AppColors.error);
      default:
        return (AppColors.marrom10, AppColors.marrom70);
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
    final (statusBg, statusFg) = _statusColors();
    final textTheme = Theme.of(context).textTheme;

    return Card(
      color: AppColors.cardLight,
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
                ? AppColors.azulContainer.withValues(alpha: 0.35)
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
                            color: AppColors.marrom,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          package.deliveryTypeName,
                          style: textTheme.bodyMedium?.copyWith(
                            color: AppColors.marrom70,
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
                const Divider(height: 1, color: AppColors.marrom20),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.person_outline,
                        size: 18, color: AppColors.marrom70),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        package.resident!.fullName,
                        style: textTheme.bodyMedium?.copyWith(
                          color: AppColors.marrom,
                        ),
                      ),
                    ),
                    Text(
                      'Bloco ${package.resident!.block}, Apto ${package.resident!.apartment}',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.marrom70,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.access_time,
                      size: 14, color: AppColors.marrom70),
                  const SizedBox(width: 4),
                  Text(
                    // data_recebimento é TIMESTAMPTZ: o parse vem em
                    // UTC e precisa de .toLocal() para exibir a hora
                    // certa (sem ele, 3h a menos no Brasil).
                    'Recebido em ${dateFormat.format(package.receivedAt.toLocal())} às ${timeFormat.format(package.receivedAt.toLocal())}',
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.marrom70,
                    ),
                  ),
                ],
              ),
              if (package.lastNotifiedAt != null) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(Icons.chat_rounded,
                        size: 14, color: AppColors.azul),
                    const SizedBox(width: 4),
                    Text(
                      'Notificado em ${dateFormat.format(package.lastNotifiedAt!.toLocal())} às ${timeFormat.format(package.lastNotifiedAt!.toLocal())}',
                      style: textTheme.bodySmall?.copyWith(
                            color: AppColors.azul,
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
                    color: AppColors.pendingContainer,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.notification_important_rounded,
                          size: 14, color: AppColors.pending),
                      const SizedBox(width: 4),
                      Text(
                        'Não avisada ainda',
                        style: textTheme.labelMedium?.copyWith(
                          color: AppColors.pending,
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
                    const Icon(Icons.check_circle_outline,
                        size: 14, color: AppColors.marrom70),
                    const SizedBox(width: 4),
                    Text(
                      'Entregue em ${dateFormat.format(package.deliveredAt!.toLocal())} às ${timeFormat.format(package.deliveredAt!.toLocal())}',
                      style: textTheme.bodySmall?.copyWith(
                            color: AppColors.marrom70,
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
                    const Icon(Icons.edit_outlined,
                        size: 14, color: AppColors.marrom70),
                    const SizedBox(width: 4),
                    Text(
                      'Transportadora: ${package.customDeliveryType}',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.marrom70,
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
                            foregroundColor: AppColors.marrom,
                            side: const BorderSide(color: AppColors.marrom20),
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
