import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/app_theme.dart';
import '../models/package.dart';
import '../services/delivery_service.dart';
import '../utils/text_normalize.dart';

/// Retirada em lote: confirma a entrega de várias encomendas de uma vez,
/// pedindo UM código de retirada para CADA encomenda (um campo por
/// encomenda, cada um validado contra a sua encomenda). Entrega só as
/// que tiverem o código correto; as com código errado ou em branco ficam
/// pendentes, e o app informa quais não foram entregues e por quê.
/// Usa DeliveryService.confirmDelivery por pacote, método
/// 'codigo_retirada', sem PIN (o PIN é do morador, não por encomenda).
class BatchDeliverySheet extends StatefulWidget {
  final List<Package> packages;

  const BatchDeliverySheet({super.key, required this.packages});

  /// Devolve true quando ao menos uma encomenda foi entregue.
  static Future<bool?> show(BuildContext context, List<Package> packages) {
    return showModalBottomSheet<bool?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BatchDeliverySheet(packages: packages),
    );
  }

  @override
  State<BatchDeliverySheet> createState() => _BatchDeliverySheetState();
}

class _BatchResult {
  final Package package;
  final bool delivered;
  final String? reason;

  const _BatchResult({
    required this.package,
    required this.delivered,
    this.reason,
  });
}

class _BatchDeliverySheetState extends State<BatchDeliverySheet> {
  final Map<String, TextEditingController> _codeCtrls = {};
  bool _isLoading = false;
  List<_BatchResult>? _results;

  @override
  void initState() {
    super.initState();
    for (final pkg in widget.packages) {
      _codeCtrls[pkg.id] = TextEditingController();
    }
  }

  @override
  void dispose() {
    for (final c in _codeCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// Postel (item 10): aceita espaços e traços no código ("123 456",
  /// "123-456") — normaliza para só dígitos antes de validar.
  /// Códigos antigos com letras passam como estão (o pickupCode só
  /// vale para o caso só-dígitos).
  String _normalizePickupCode(String input) {
    final raw = input.trim();
    if (RegExp(r'^[\d\s-]+$').hasMatch(raw)) {
      return TextNormalize.pickupCode(raw);
    }
    return raw;
  }

  Future<void> _confirm() async {
    setState(() => _isLoading = true);
    final service = DeliveryService();
    final results = <_BatchResult>[];
    for (final pkg in widget.packages) {
      final code = _normalizePickupCode(_codeCtrls[pkg.id]?.text ?? '');
      if (code.isEmpty) {
        results.add(_BatchResult(
          package: pkg,
          delivered: false,
          reason: 'código não informado',
        ));
        continue;
      }
      try {
        final valid = await service.validatePickupCode(pkg.id, code);
        if (!valid) {
          results.add(_BatchResult(
            package: pkg,
            delivered: false,
            reason: 'código incorreto ou já usado',
          ));
          continue;
        }
        await service.confirmDelivery(
          pkg: pkg,
          metodo: 'codigo_retirada',
          codigoRetirada: code,
          retiranteNome: pkg.resident?.fullName ?? 'Morador',
          retiranteTipo: 'morador',
        );
        results.add(_BatchResult(package: pkg, delivered: true));
      } catch (e) {
        results.add(_BatchResult(
          package: pkg,
          delivered: false,
          reason: e.toString().replaceFirst('Invalid argument(s): ', ''),
        ));
      }
    }
    if (!mounted) return;
    setState(() {
      _results = results;
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final residentName =
        widget.packages.firstOrNull?.resident?.fullName ?? 'Morador';
    final deliveredCount =
        _results?.where((r) => r.delivered).length ?? 0;
    final failed = _results?.where((r) => !r.delivered).toList() ?? [];
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color ?? Theme.of(context).colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 12,
            bottom: 24 + MediaQuery.of(context).viewInsets.bottom,
          ),
          // Fitts (item 2): o "Confirmar retirada" fica fixo embaixo,
          // na zona do polegar — antes ele era o último item da
          // rolagem e sumia com muitas encomendas.
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: SingleChildScrollView(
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
                Text(
                  'Confirmar retirada',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  '${widget.packages.length} encomenda(s) • $residentName',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Informe o código de retirada de cada encomenda (o código de 6 dígitos enviado no WhatsApp).',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context)
                            .colorScheme
                            .onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 16),
                ...widget.packages.map((pkg) {
                  final result = _results?.firstWhere(
                    (r) => r.package.id == pkg.id,
                    orElse: () =>
                        _BatchResult(package: pkg, delivered: false),
                  );
                  final showResult = _results != null;
                  final delivered = result?.delivered ?? false;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                pkg.packageCode ?? 'Sem código',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                              ),
                            ),
                            Text(
                              pkg.deliveryTypeName.isEmpty
                                  ? ''
                                  : pkg.deliveryTypeName,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            if (showResult) ...[
                              const SizedBox(width: 8),
                              Icon(
                                delivered
                                    ? Icons.check_circle_rounded
                                    : Icons.error_outline_rounded,
                                size: 20,
                                color: delivered
                                    ? Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant
                                    : Theme.of(context).colorScheme.error,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: _codeCtrls[pkg.id],
                          enabled: _results == null && !_isLoading,
                          // Teclado completo: códigos antigos podem ter
                          // letras (ver delivery_sheet).
                          keyboardType: TextInputType.text,
                          textCapitalization: TextCapitalization.characters,
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(6),
                          ],
                          style: const TextStyle(
                            // Von Restorff (item 8): o código é o
                            // elemento mais saliente da confirmação
                            // — dígitos grandes e espaçados.
                            fontSize: 20,
                            letterSpacing: 4,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                          decoration: InputDecoration(
                            labelText: 'Código de retirada',
                            hintText: 'Código de 6 dígitos',
                            prefixIcon: const Icon(Icons.key_outlined),
                            errorText: showResult && !delivered
                                ? result?.reason
                                : null,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
                if (_results != null) ...[
                  const SizedBox(height: 4),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: failed.isEmpty
                          ? Theme.of(context).colorScheme.outlineVariant
                          : (isDark
                              ? AppColors.darkPendingContainer
                              : AppColors.pendingContainer),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    // Pico-fim (item 15): com tudo entregue, o resumo
                    // ganha o check em destaque — o fim da retirada
                    // em lote merece o mesmo estado de sucesso claro
                    // da entrega individual.
                    child: Row(
                      children: [
                        if (failed.isEmpty)
                          const Icon(
                            Icons.check_circle_rounded,
                            color: AppColors.azul,
                            size: 28,
                          ),
                        if (failed.isEmpty) const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            failed.isEmpty
                                ? '$deliveredCount de ${widget.packages.length} encomenda(s) entregue(s).'
                                : '$deliveredCount de ${widget.packages.length} entregue(s). '
                                    '${failed.length} não ${failed.length == 1 ? 'foi entregue' : 'foram entregues'} e continua(m) aguardando retirada.',
                            style: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(
                                  color: failed.isEmpty
                                      ? Theme.of(context).colorScheme.onSurface
                                      : (isDark
                                          ? AppColors.darkPending
                                          : AppColors.pending),
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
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
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _isLoading
                    ? null
                    : _results == null
                        ? _confirm
                        : () => Navigator.of(context)
                            .pop(deliveredCount > 0),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.azul,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
                icon: _isLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : Icon(_results == null
                        ? Icons.check_circle_outline
                        : Icons.done_rounded),
                label: Text(_isLoading
                    ? 'Confirmando...'
                    : _results == null
                        ? 'Confirmar retirada (${widget.packages.length})'
                        : 'Concluir'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
