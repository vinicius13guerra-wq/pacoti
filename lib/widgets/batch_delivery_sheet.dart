import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:icons_d2/vadivam.dart';

import '../config/app_theme.dart';
import '../models/package.dart';
import '../services/barcode_service.dart';
import '../services/delivery_service.dart';
import '../widgets/app_grid.dart';
import 'code_entry_field.dart';

/// Retirada em lote (item 5, 1.0.30+31): UM único código retira
/// 2+ encomendas do MESMO morador — o código de qualquer encomenda
/// do lote vale para todas. O histórico continua por encomenda
/// (um `confirmDelivery` por pacote, via
/// `DeliveryService.confirmBatchDelivery`). A entrega única não muda.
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

class _BatchDeliverySheetState extends State<BatchDeliverySheet> {
  final _codeCtrl = TextEditingController();
  final _codeField = CodeEntryFieldController();
  bool _isLoading = false;
  List<Package>? _delivered;

  @override
  void dispose() {
    _codeCtrl.dispose();
    _codeField.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final code = BarcodeService.normalizePickupCode(_codeCtrl.text);
    // Item 9: código errado (ou em branco) NÃO fecha a folha — o
    // campo balança, fica com a borda vermelha e diz o que fazer.
    if (code.isEmpty) {
      _codeField.showError('Informe o código de retirada.');
      return;
    }
    _codeField.clearError();
    setState(() {
      _isLoading = true;
    });
    try {
      final service = DeliveryService();
      final result = await service.confirmBatchDelivery(
        packages: widget.packages,
        codigoRetirada: code,
        retiranteNome:
            widget.packages.firstOrNull?.resident?.fullName ?? 'Morador',
        retiranteTipo: 'morador',
        entreguePor: await service.currentOperatorName(),
      );
      if (!mounted) return;
      if (result.failed.isEmpty) {
        setState(() {
          _delivered = result.delivered;
          _isLoading = false;
        });
      } else {
        // Falha no meio do lote: as entregues ficam no resultado
        // (parcial explícito), mas a folha mostra o mesmo erro de
        // antes — o campo balança e a folha continua aberta.
        final msg = result.failed.first.error
            .toString()
            .replaceFirst('Invalid argument(s): ', '');
        setState(() {
          _isLoading = false;
        });
        _codeField.showError(msg.contains('Código incorreto')
            ? msg
            : 'Não foi possível confirmar: $msg');
      }
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().replaceFirst('Invalid argument(s): ', '');
      setState(() {
        _isLoading = false;
      });
      // Item 9: erro de código fica no campo (shake + vermelho);
      // qualquer outro erro vai para o mesmo lugar, com a mensagem
      // do serviço — a folha continua aberta nos dois casos.
      _codeField.showError(msg.contains('Código incorreto')
          ? msg
          : 'Não foi possível confirmar: $msg');
    }
  }

  @override
  Widget build(BuildContext context) {
    final residentName =
        widget.packages.firstOrNull?.resident?.fullName ?? 'Morador';
    final deliveredCount = _delivered?.length ?? 0;
    final done = _delivered != null;

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color ?? Theme.of(context).colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadii.sheetTop)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(
            left: AppGrid.margin,
            right: AppGrid.margin,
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
                  'Informe UM código de retirada — o código de 4 dígitos de qualquer encomenda do lote (enviado no WhatsApp) vale para todas.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context)
                            .colorScheme
                            .onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 16),
                ...widget.packages.map((pkg) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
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
                        if (done) ...[
                          const SizedBox(width: 8),
                          VadivamIcon(
                            VadivamIcons.circleCheck,
                            size: 17,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ],
                      ],
                    ),
                  );
                }),
                if (!done) ...[
                  const SizedBox(height: 4),
                  CodeEntryField(
                    controller: _codeCtrl,
                    fieldController: _codeField,
                    enabled: !_isLoading,
                    labelText: 'Código de retirada',
                    hintText: 'Código de 4 dígitos',
                  ),
                ],
                if (done) ...[
                  const SizedBox(height: 4),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    // Pico-fim (item 15): com tudo entregue, o resumo
                    // ganha o check em destaque — o fim da retirada
                    // em lote merece o mesmo estado de sucesso claro
                    // da entrega individual.
                    child: Row(
                      children: [
                        const VadivamIcon(
                          VadivamIcons.circleCheck,
                          color: AppColors.azul,
                          size: 23,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '$deliveredCount de ${widget.packages.length} encomenda(s) entregue(s).',
                            style: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(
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
                    : done
                        ? () => Navigator.of(context)
                            .pop(deliveredCount > 0)
                        : _confirm,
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
                    : (done
                        ? const VadivamIcon(VadivamIcons.check, size: 20)
                        : const VadivamIcon(VadivamIcons.circleCheck, size: 20)),
                label: Text(_isLoading
                    ? 'Confirmando...'
                    : done
                        ? 'Concluir'
                        : 'Confirmar retirada (${widget.packages.length})'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
