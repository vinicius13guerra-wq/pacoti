import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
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

  Color _getStatusColor() {
    switch (package.status) {
      case 'recebido':
        return Colors.orange;
      case 'entregue':
        return Colors.green;
      case 'cancelado':
        return Colors.red;
      default:
        return Colors.grey;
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
    final statusColor = _getStatusColor();

    return Card(
      // No modo de seleção, o card selecionado ganha destaque.
      color: showSelection && selected
          ? Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.35)
          : null,
      child: InkWell(
        onTap: showSelection
            ? () => onSelectionChanged?.call(!selected)
            : onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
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
                      color: statusColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      package.status == 'entregue'
                          ? Icons.check_circle
                          : package.status == 'cancelado'
                              ? Icons.cancel
                              : Icons.inventory_2,
                      color: statusColor,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          package.packageCode ?? 'Sem código',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          package.deliveryTypeName,
                          style: Theme.of(context).textTheme.bodyMedium,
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
                      color: statusColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      _getStatusLabel(context),
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
              if (package.resident != null) ...[
                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.person_outline, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        package.resident!.fullName,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                    Text(
                      'Bloco ${package.resident!.block}, Apto ${package.resident!.apartment}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.access_time,
                      size: 14, color: Colors.grey.shade600),
                  const SizedBox(width: 4),
                  Text(
                    // data_recebimento é TIMESTAMPTZ: o parse vem em
                    // UTC e precisa de .toLocal() para exibir a hora
                    // certa (sem ele, 3h a menos no Brasil).
                    'Recebido em ${dateFormat.format(package.receivedAt.toLocal())} às ${timeFormat.format(package.receivedAt.toLocal())}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              if (package.lastNotifiedAt != null) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(Icons.chat_rounded,
                        size: 14, color: const Color(0xFF25D366)),
                    const SizedBox(width: 4),
                    Text(
                      'Notificado em ${dateFormat.format(package.lastNotifiedAt!.toLocal())} às ${timeFormat.format(package.lastNotifiedAt!.toLocal())}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: const Color(0xFF25D366),
                          ),
                    ),
                  ],
                ),
              ] else ...[
                // Ainda não avisada: vale para todos os status — uma
                // entregue que nunca foi avisada continua aqui.
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(Icons.notification_important_rounded,
                        size: 14, color: Colors.orange.shade700),
                    const SizedBox(width: 4),
                    Text(
                      'Não avisada ainda',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Colors.orange.shade700,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ],
                ),
              ],
              if (package.status == 'entregue' &&
                  package.deliveredAt != null) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(Icons.check_circle_outline,
                        size: 14, color: Colors.green.shade700),
                    const SizedBox(width: 4),
                    Text(
                      'Entregue em ${dateFormat.format(package.deliveredAt!.toLocal())} às ${timeFormat.format(package.deliveredAt!.toLocal())}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Colors.green.shade700,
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
                        size: 14, color: Colors.grey.shade600),
                    const SizedBox(width: 4),
                    Text(
                      'Transportadora: ${package.customDeliveryType}',
                      style: Theme.of(context).textTheme.bodySmall,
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
                            foregroundColor: const Color(0xFF25D366),
                            side: const BorderSide(color: Color(0xFF25D366)),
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

