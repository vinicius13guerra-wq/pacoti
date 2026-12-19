import 'package:flutter/material.dart';
import '../models/resident.dart';
import '../config/app_theme.dart';

class ResidentCard extends StatelessWidget {
  final Resident resident;
  final VoidCallback? onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final VoidCallback? onSetPin;
  final VoidCallback? onAuthorized;

  /// Encomendas com status "recebido" (aguardando retirada) vinculadas
  /// a este morador. Quando null, a contagem não foi carregada e nada
  /// é exibido.
  final int? pendingCount;

  const ResidentCard({
    super.key,
    required this.resident,
    this.onTap,
    this.onEdit,
    this.onDelete,
    this.onSetPin,
    this.onAuthorized,
    this.pendingCount,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      AppColors.primary.withValues(alpha: 0.2),
                      AppColors.primaryContainer.withValues(alpha: 0.6),
                    ],
                  ),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    resident.name.isNotEmpty
                        ? resident.name[0].toUpperCase()
                        : '?',
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      resident.fullName,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(Icons.apartment_outlined,
                            size: 14, color: Colors.grey.shade600),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            'Bloco ${resident.block}, Apto ${resident.apartment}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(Icons.chat_outlined,
                            size: 14, color: Colors.grey.shade600),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            resident.whatsapp ?? 'Sem WhatsApp',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                    if (pendingCount != null && pendingCount! > 0) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color:
                              AppColors.accentOrange.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.inventory_2_rounded,
                                size: 14, color: AppColors.accentOrange),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                pendingCount == 1
                                    ? '1 encomenda aguardando retirada'
                                    : '$pendingCount encomendas aguardando retirada',
                                maxLines: 2,
                                softWrap: true,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.accentOrange,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (onEdit != null ||
                  onDelete != null ||
                  onSetPin != null ||
                  onAuthorized != null) ...[
                const SizedBox(width: 4),
                PopupMenuButton<String>(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32),
                  iconSize: 22,
                  onSelected: (value) {
                    if (value == 'edit' && onEdit != null) onEdit!();
                    if (value == 'delete' && onDelete != null) onDelete!();
                    if (value == 'pin' && onSetPin != null) onSetPin!();
                    if (value == 'authorized' && onAuthorized != null) {
                      onAuthorized!();
                    }
                  },
                  itemBuilder: (context) => [
                    if (onSetPin != null)
                      const PopupMenuItem(
                        value: 'pin',
                        child: Row(
                          children: [
                            Icon(Icons.lock_outline_rounded, size: 20),
                            SizedBox(width: 12),
                            Text('PIN de retirada'),
                          ],
                        ),
                      ),
                    if (onAuthorized != null)
                      const PopupMenuItem(
                        value: 'authorized',
                        child: Row(
                          children: [
                            Icon(Icons.verified_user_outlined, size: 20),
                            SizedBox(width: 12),
                            Text('Autorizados a retirar'),
                          ],
                        ),
                      ),
                    if (onEdit != null)
                      const PopupMenuItem(
                        value: 'edit',
                        child: Row(
                          children: [
                            Icon(Icons.edit_outlined, size: 20),
                            SizedBox(width: 12),
                            Text('Editar'),
                          ],
                        ),
                      ),
                    if (onDelete != null)
                      const PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(Icons.delete_outline,
                                size: 20, color: AppColors.accentRed),
                            SizedBox(width: 12),
                            Text('Excluir',
                                style: TextStyle(color: AppColors.accentRed)),
                          ],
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
