import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../config/app_theme.dart';
import '../models/package.dart';
import '../models/resident.dart';

/// Lista das encomendas pendentes de um morador (Rastreio agrupado):
/// abre ao tocar no card do morador. O porteiro marca com checkbox
/// quais encomendas o morador vai retirar (sem limite de seleção) e
/// pode notificar ou confirmar a retirada das selecionadas.
class ResidentPackagesSheet extends StatefulWidget {
  final Resident resident;
  final List<Package> packages;

  /// Notifica o morador (só as encomendas ainda não avisadas).
  final Future<void> Function()? onNotify;

  /// Confirma a retirada das encomendas selecionadas (abre o sheet de
  /// retirada em lote). Devolve true quando ao menos uma foi entregue.
  final Future<bool?> Function(List<Package> selected)? onConfirmDelivery;

  const ResidentPackagesSheet({
    super.key,
    required this.resident,
    required this.packages,
    this.onNotify,
    this.onConfirmDelivery,
  });

  static Future<bool?> show(
    BuildContext context, {
    required Resident resident,
    required List<Package> packages,
    Future<void> Function()? onNotify,
    Future<bool?> Function(List<Package> selected)? onConfirmDelivery,
  }) {
    return showModalBottomSheet<bool?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ResidentPackagesSheet(
        resident: resident,
        packages: packages,
        onNotify: onNotify,
        onConfirmDelivery: onConfirmDelivery,
      ),
    );
  }

  @override
  State<ResidentPackagesSheet> createState() => _ResidentPackagesSheetState();
}

class _ResidentPackagesSheetState extends State<ResidentPackagesSheet> {
  /// Por padrão, todas marcadas: o caso comum é o morador levar tudo;
  /// o porteiro desmarca as que ficam.
  late final Set<String> _selected;

  /// Doherty (item 4): aviso em andamento — o botão "Notificar"
  /// mostra "Avisando..." com spinner na hora do toque.
  bool _notifying = false;

  @override
  void initState() {
    super.initState();
    _selected = widget.packages.map((p) => p.id).toSet();
  }

  @override
  Widget build(BuildContext context) {
    final resident = widget.resident;
    final dateFormat = DateFormat('dd/MM/yyyy HH:mm');

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color ?? Theme.of(context).colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.outline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor:
                        Theme.of(context).colorScheme.outlineVariant,
                    child: Text(
                      resident.name.isNotEmpty
                          ? resident.name[0].toUpperCase()
                          : '?',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          resident.fullName,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          'Bloco ${resident.block}, Apto ${resident.apartment} • ${widget.packages.length} pendente(s)',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Marque as encomendas que o morador vai retirar:',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 8),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: widget.packages.length,
                  itemBuilder: (context, index) {
                    final pkg = widget.packages[index];
                    final checked = _selected.contains(pkg.id);
                    final isLast = index == widget.packages.length - 1;
                    // Conectividade uniforme (item 13): as encomendas
                    // ficam ligadas por uma linha vertical com um
                    // ponto por item — não uma lista de itens soltos.
                    // O ponto fica azul quando a encomenda está
                    // selecionada para a retirada.
                    return IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            width: 20,
                            child: Column(
                              children: [
                                const SizedBox(height: 18),
                                Container(
                                  width: 12,
                                  height: 12,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: checked
                                        ? AppColors.azul
                                        : Theme.of(context)
                                            .colorScheme
                                            .surface,
                                    border: Border.all(
                                      color: checked
                                          ? AppColors.azul
                                          : Theme.of(context)
                                              .colorScheme
                                              .outline,
                                      width: 2,
                                    ),
                                  ),
                                ),
                                if (!isLast)
                                  Expanded(
                                    child: Container(
                                      width: 2,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .outlineVariant,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: CheckboxListTile(
                              value: checked,
                              onChanged: (v) {
                                setState(() {
                                  if (v == true) {
                                    _selected.add(pkg.id);
                                  } else {
                                    _selected.remove(pkg.id);
                                  }
                                });
                              },
                              activeColor: AppColors.azul,
                              checkColor: Colors.white,
                              contentPadding: EdgeInsets.zero,
                              controlAffinity:
                                  ListTileControlAffinity.leading,
                              title: Text(
                                pkg.packageCode ?? 'Sem código',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium,
                              ),
                              subtitle: Text(
                                '${pkg.deliveryTypeName.isEmpty ? 'Tipo não informado' : pkg.deliveryTypeName}'
                                '${pkg.customDeliveryType != null && pkg.customDeliveryType!.isNotEmpty ? ' (${pkg.customDeliveryType})' : ''}'
                                ' • Recebido em ${dateFormat.format(pkg.receivedAt.toLocal())}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: widget.onNotify == null || _notifying
                          ? null
                          : () async {
                              setState(() => _notifying = true);
                              try {
                                await widget.onNotify!();
                              } finally {
                                if (mounted) {
                                  setState(() => _notifying = false);
                                }
                              }
                            },
                      icon: _notifying
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                              ),
                            )
                          : const Icon(Icons.notifications_active_rounded,
                              size: 18),
                      label: Text(_notifying ? 'Avisando...' : 'Notificar'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor:
                            Theme.of(context).colorScheme.onSurface,
                        side: BorderSide(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface),
                        minimumSize: const Size(double.infinity, 48),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () async {
                        if (_selected.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                  'Selecione ao menos uma encomenda para retirar.'),
                            ),
                          );
                          return;
                        }
                        final selected = widget.packages
                            .where((p) => _selected.contains(p.id))
                            .toList();
                        final delivered = await widget.onConfirmDelivery
                            ?.call(selected);
                        if (delivered == true && context.mounted) {
                          Navigator.of(context).pop(true);
                        }
                      },
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: Text(
                          'Confirmar retirada (${_selected.length})'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.azul,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(double.infinity, 48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
