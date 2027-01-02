import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:icons_d2/vadivam.dart';
import '../config/app_theme.dart';
import '../models/package.dart';
import '../services/evolution_notifier.dart';
import '../utils/app_datetime.dart';
import 'package_progress_steps.dart';
import 'status_badge.dart';

class PackageCard extends StatelessWidget {
  final Package package;
  final VoidCallback? onTap;
  final VoidCallback? onNotify;
  final VoidCallback? onMarkDelivered;
  final bool showActions;

  /// Doherty (item 4): aviso em andamento — o botão "Notificar"
  /// mostra "Avisando..." com spinner na hora do toque.
  final bool isNotifying;

  /// Modo de seleção (Rastreio > excluir): mostra um checkbox no
  /// card e destaca a seleção. Sem ele, o card se comporta como antes.
  final bool showSelection;
  final bool selected;
  final ValueChanged<bool?>? onSelectionChanged;
  final VoidCallback? onLongPress;

  /// Tag do Hero da transição para os detalhes. Null = sem Hero.
  /// Só o Rastreio passa (a Home usa o mesmo card no IndexedStack
  /// e duas tags iguais na mesma rota quebram a transição).
  final String? heroTag;

  const PackageCard({
    super.key,
    required this.package,
    this.onTap,
    this.onNotify,
    this.onMarkDelivered,
    this.showActions = true,
    this.isNotifying = false,
    this.showSelection = false,
    this.selected = false,
    this.onSelectionChanged,
    this.onLongPress,
    this.heroTag,
  });

  /// Código da encomenda: origem do Hero para os detalhes (item 4)
  /// e números tabulares (item 2) — o código muda de tamanho sem
  /// "dançar". Sem heroTag, é só o texto de antes.
  Widget _buildCode(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final code = Text(
      package.packageCode ?? 'Sem código',
      style: textTheme.titleMedium?.copyWith(
        color: colorScheme.onSurface,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    final tag = heroTag;
    if (tag == null) return code;
    return Hero(tag: tag, child: code);
  }

  @override
  Widget build(BuildContext context) {
    final (statusBg, statusFg) = package.status.colors(context);
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Azul #2879E4 como texto sobre fundo escuro tem contraste
    // insuficiente; no escuro usa o azul claro #6FA8F0.
    final azulText = isDark ? AppColors.azulOnDark : AppColors.azul;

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
                    child: package.status.isDelivered
                        ? VadivamIcon(
                            VadivamIcons.circleCheck,
                            color: statusFg,
                            size: 20
                          )
                        : package.status.isCancelled
                            ? VadivamIcon(
                                VadivamIcons.x,
                                color: statusFg,
                                size: 20
                              )
                            : VadivamIcon(
                                VadivamIcons.package,
                                color: statusFg,
                                size: 20
                              ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildCode(context),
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
                  StatusBadge(
                    backgroundColor: statusBg,
                    foregroundColor: statusFg,
                    label: package.status.label,
                  ),
                  // Affordance (item 8): o card abre os detalhes — o
                  // chevron diz isso. Só quando o toque abre detalhes
                  // (fora do modo de seleção, onde o toque seleciona).
                  if (onTap != null && !showSelection) ...[
                    const SizedBox(width: 4),
                    VadivamIcon(
                      VadivamIcons.chevronRight,
                      color: colorScheme.onSurfaceVariant,
                      size: 20
                    ),
                  ],
                ],
              ),
              if (package.resident != null) ...[
                const SizedBox(height: 12),
                Divider(height: 1, color: colorScheme.outline),
                const SizedBox(height: 12),
                Row(
                  children: [
                    VadivamIcon(VadivamIcons.user,
                        size: 15, color: colorScheme.onSurfaceVariant),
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
                  VadivamIcon(VadivamIcons.clock,
                      size: 12, color: colorScheme.onSurfaceVariant),
                  const SizedBox(width: 4),
                  Text(
                    // data_recebimento é TIMESTAMPTZ: o parse vem em
                    // UTC e precisa de .toLocal() para exibir a hora
                    // certa (sem ele, 3h a menos no Brasil).
                    'Recebido em ${AppDateTime.formatDate(package.receivedAt)} às ${AppDateTime.formatTime(package.receivedAt)}',
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              if (package.lastNotifiedAt != null) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    VadivamIcon(VadivamIcons.messageCircle,
                        size: 12, color: azulText),
                    const SizedBox(width: 4),
                    Text(
                      'Notificado em ${AppDateTime.formatDate(package.lastNotifiedAt!)} às ${AppDateTime.formatTime(package.lastNotifiedAt!)}',
                      style: textTheme.bodySmall?.copyWith(
                            color: azulText,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                    ),
                  ],
                ),
              ] else if (!package.hasNotifyFailure) ...[
                // Ainda não avisada: selo âmbar de pendente — vale
                // para todos os status, uma entregue que nunca foi
                // avisada continua aqui.
                const SizedBox(height: 8),
                // Semelhança (item 12): mesmo texto do selo
                // "não avisada" do grupo no Rastreio.
                const NotNotifiedBadge(),
              ],
              // Item 6 (1.0.35+36): a última tentativa de aviso
              // FALHOU — difere de "nunca tentado" (selo âmbar
              // acima): aqui já houve tentativa e o porteiro
              // precisa reenviar. Aparece junto com a linha
              // "Notificado em" quando houve um aviso anterior.
              if (package.hasNotifyFailure) ...[
                const SizedBox(height: 8),
                const NotifyFailedBadge(),
              ],
              if (package.status.isDelivered &&
                  package.deliveredAt != null) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    VadivamIcon(VadivamIcons.circleCheck,
                        size: 12, color: colorScheme.onSurfaceVariant),
                    const SizedBox(width: 4),
                    Text(
                      'Entregue em ${AppDateTime.formatDate(package.deliveredAt!)} às ${AppDateTime.formatTime(package.deliveredAt!)}',
                      style: textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                    ),
                  ],
                ),
              ],
              // Item 3 (1.0.35+36): contestação do morador — sem
              // selo ela só aparecia reabrindo a folha de detalhes.
              if (package.contestadaEm != null) ...[
                const SizedBox(height: 8),
                const ContestedBadge(),
              ],
              if (package.customDeliveryType != null &&
                  package.customDeliveryType!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    VadivamIcon(VadivamIcons.pencil,
                        size: 12, color: colorScheme.onSurfaceVariant),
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
              // Gradiente de meta (item 9): o progresso em 3 passos
              // (recebida → avisada → entregue) em vez de só o selo.
              // Cancelada não tem progresso a mostrar.
              if (!package.status.isCancelled) ...[
                const SizedBox(height: 12),
                PackageProgressSteps(
                  notified: package.lastNotifiedAt != null,
                  delivered: package.status.isDelivered,
                ),
              ],
              if (showActions &&
                  package.status.isPending &&
                  (onMarkDelivered != null || onNotify != null)) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    // Item 5 (1.0.35+36): o reenvio passa a ser
                    // permitido — o botão fica sempre disponível
                    // (só desabilita durante o aviso em andamento
                    // ou no cooldown de 60s, com contador). Após o
                    // envio, o rótulo vira "Reenviar" (a data/hora
                    // está na linha "Notificado em" acima, com
                    // .toLocal()). O contador vive no _NotifyButton.
                    if (onNotify != null) ...[
                      Expanded(
                        child: _NotifyButton(
                          residentId: package.residentId,
                          lastNotifiedAt: package.lastNotifiedAt,
                          isNotifying: isNotifying,
                          onNotify: onNotify,
                        ),
                      ),
                      if (onMarkDelivered != null) const SizedBox(width: 10),
                    ],
                    if (onMarkDelivered != null)
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: onMarkDelivered,
                          icon: const VadivamIcon(VadivamIcons.check, size: 15),
                          label: const Text('Entregar'),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.azul,
                            foregroundColor: AppColors.cardLight,
                            // Alvo de toque 48dp (item 1).
                            minimumSize: const Size(0, 48),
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

/// Selo vermelho "Falha no aviso — tentar novamente" (item 6,
/// 1.0.35+36): a última tentativa de aviso falhou. Mesmo formato
/// dos selos de status_badge.dart (padding 10/4, raio 20, ícone +
/// texto) — vive aqui porque status_badge.dart é da A4 e não é
/// tocado por este lote.
class NotifyFailedBadge extends StatelessWidget {
  const NotifyFailedBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          VadivamIcon(VadivamIcons.octagonExclamationPoint,
              size: 12, color: colorScheme.onErrorContainer),
          const SizedBox(width: 4),
          Text(
            'Falha no aviso — tentar novamente',
            style: textTheme.labelMedium?.copyWith(
              color: colorScheme.onErrorContainer,
            ),
          ),
        ],
      ),
    );
  }
}

/// Botão "Notificar" / "Reenviar" com cooldown (item 5, 1.0.35+36).
///
/// O card é StatelessWidget, então o contador do cooldown vive
/// aqui: um Timer de 1s que só existe enquanto há cooldown para
/// este morador (lido da memória do EvolutionNotifier). O cooldown
/// é só UI — a trava real é o [EvolutionNotifier.send] (cooldown +
/// idempotência no banco), que barra o reenvio mesmo que o botão
/// esteja habilitado (ex.: app recém-aberto, sem a memória).
class _NotifyButton extends StatefulWidget {
  final String? residentId;
  final DateTime? lastNotifiedAt;
  final bool isNotifying;
  final VoidCallback? onNotify;

  const _NotifyButton({
    required this.residentId,
    required this.lastNotifiedAt,
    required this.isNotifying,
    required this.onNotify,
  });

  @override
  State<_NotifyButton> createState() => _NotifyButtonState();
}

class _NotifyButtonState extends State<_NotifyButton> {
  Timer? _timer;

  Duration? get _remaining {
    final residentId = widget.residentId;
    if (residentId == null) return null;
    return EvolutionNotifier.cooldownRemaining(residentId);
  }

  @override
  void initState() {
    super.initState();
    _maybeStartTimer();
  }

  @override
  void didUpdateWidget(_NotifyButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    _maybeStartTimer();
  }

  void _maybeStartTimer() {
    final remaining = _remaining;
    if (remaining == null || remaining <= Duration.zero) return;
    _timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      final now = _remaining;
      if (now == null || now <= Duration.zero) {
        _timer?.cancel();
        _timer = null;
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final remaining = _remaining;
    final coolingDown = remaining != null && remaining > Duration.zero;
    final disabled = widget.isNotifying || coolingDown;
    return OutlinedButton.icon(
      onPressed: disabled ? null : widget.onNotify,
      icon: widget.isNotifying
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
              ),
            )
          : const VadivamIcon(
              VadivamIcons.bellCheck,
              size: 15,
            ),
      label: Text(widget.isNotifying
          ? 'Avisando...'
          : coolingDown
              ? 'Reenviar em ${EvolutionNotifier.formatRemaining(remaining!)}'
              : widget.lastNotifiedAt != null
                  ? 'Reenviar'
                  : 'Notificar'),
      style: OutlinedButton.styleFrom(
        foregroundColor: colorScheme.onSurface,
        side: BorderSide(color: colorScheme.outline),
        // Alvo de toque 48dp (item 1).
        minimumSize: const Size(0, 48),
      ),
    );
  }
}
