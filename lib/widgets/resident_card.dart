import 'package:flutter/material.dart';
import 'package:icons_d2/vadivam.dart';
import '../models/resident.dart';
import '../config/app_theme.dart';
import '../utils/text_normalize.dart';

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
    final textTheme = Theme.of(context).textTheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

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
                  color: Theme.of(context).colorScheme.outlineVariant,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    resident.name.isNotEmpty
                        ? resident.name[0].toUpperCase()
                        : '?',
                    style: textTheme.titleLarge?.copyWith(
                      color: Theme.of(context).colorScheme.onSurface,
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
                      style: textTheme.titleMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        VadivamIcon(VadivamIcons.building,
                            size: 14,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            'Bloco ${resident.block}, Apto ${resident.apartment}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodyMedium?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        VadivamIcon(VadivamIcons.messageCircle,
                            size: 14,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            // Item 3: o gravado é a forma canônica
                            // (5531999999999) — exibe a máscara
                            // "(31) 99999-9999", não os 13 dígitos.
                            (resident.whatsapp == null ||
                                    resident.whatsapp!.isEmpty)
                                ? 'Sem WhatsApp'
                                : TextNormalize.formatWhatsapp(
                                    resident.whatsapp!),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (pendingCount != null && pendingCount! > 0) ...[
                      const SizedBox(height: 8),
                      Container(
                        // Semelhança (item 12): o selo usa o mesmo
                        // padding do selo de status do card de
                        // encomenda (10/4, raio 20).
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: isDark
                              ? AppColors.darkPendingContainer
                              : AppColors.pendingContainer,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            VadivamIcon(VadivamIcons.package,
                                size: 14,
                                color: isDark
                                    ? AppColors.darkPending
                                    : AppColors.pending),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                pendingCount == 1
                                    ? '1 encomenda aguardando retirada'
                                    : '$pendingCount encomendas aguardando retirada',
                                maxLines: 2,
                                softWrap: true,
                                style: AppText.tabular(
                                  textTheme.labelMedium?.copyWith(
                                    color: isDark
                                        ? AppColors.darkPending
                                        : AppColors.pending,
                                  ),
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
                  // Item 5: sem padding/constraints customizados — o
                  // IconButton interno volta ao padrão 48×48 de
                  // alvo de toque (antes: minWidth 32 + padding
                  // zero deixavam o ⋮ com ~32dp de largura).
                  iconSize: 22,
                  tooltip: 'Opções',
                  iconColor:
                      Theme.of(context).colorScheme.onSurfaceVariant,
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
                            VadivamIcon(VadivamIcons.keyRound, size: 20),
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
                            VadivamIcon(VadivamIcons.shieldCheck, size: 20),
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
                            VadivamIcon(VadivamIcons.pencil, size: 20),
                            SizedBox(width: 12),
                            Text('Editar'),
                          ],
                        ),
                      ),
                    if (onDelete != null)
                      PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            VadivamIcon(VadivamIcons.trash,
                                size: 20,
                                color:
                                    Theme.of(context).colorScheme.error),
                            const SizedBox(width: 12),
                            Text('Excluir',
                                style: TextStyle(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .error)),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
              // Item 7: chevron só quando o card abre detalhes
              // (onTap != null) — hoje nenhum uso passa onTap, então
              // nada muda na tela de Moradores; o ⋮ continua sendo
              // o indício das opções, e o ripple do InkWell só
              // existe quando há onTap de verdade.
              if (onTap != null)
                VadivamIcon(
                  VadivamIcons.chevronRight,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

