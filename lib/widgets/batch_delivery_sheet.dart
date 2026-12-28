import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/app_theme.dart';
import '../models/package.dart';
import '../services/delivery_service.dart';
import '../utils/text_normalize.dart';
import '../widgets/app_grid.dart';
import 'shake_field.dart';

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
  bool _isLoading = false;
  List<Package>? _delivered;
  String? _codeError;
  int _shakeCount = 0;

  @override
  void dispose() {
    _codeCtrl.dispose();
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
    final code = _normalizePickupCode(_codeCtrl.text);
    // Item 9: código errado (ou em branco) NÃO fecha a folha — o
    // campo balança, fica com a borda vermelha e diz o que fazer.
    if (code.isEmpty) {
      setState(() {
        _codeError = 'Informe o código de retirada.';
        _shakeCount++;
      });
      return;
    }
    setState(() {
      _isLoading = true;
      _codeError = null;
    });
    try {
      final service = DeliveryService();
      final delivered = await service.confirmBatchDelivery(
        packages: widget.packages,
        codigoRetirada: code,
        retiranteNome:
            widget.packages.firstOrNull?.resident?.fullName ?? 'Morador',
        retiranteTipo: 'morador',
        entreguePor: await service.currentOperatorName(),
      );
      if (!mounted) return;
      setState(() {
        _delivered = delivered;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().replaceFirst('Invalid argument(s): ', '');
      setState(() {
        _isLoading = false;
        // Item 9: erro de código fica no campo (shake + vermelho);
        // qualquer outro erro vai para o mesmo lugar, com a mensagem
        // do serviço — a folha continua aberta nos dois casos.
        _codeError = msg.contains('Código incorreto')
            ? msg
            : 'Não foi possível confirmar: $msg';
        _shakeCount++;
      });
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
                  'Informe UM código de retirada — o código de 6 dígitos de qualquer encomenda do lote (enviado no WhatsApp) vale para todas.',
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
                          Icon(
                            Icons.check_circle_rounded,
                            size: 20,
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
                  ShakeField(
                    shakeCount: _shakeCount,
                    child: TextFormField(
                      controller: _codeCtrl,
                      enabled: !_isLoading,
                      // Teclado completo: códigos antigos podem ter
                      // letras (ver delivery_sheet).
                      keyboardType: TextInputType.text,
                      textCapitalization: TextCapitalization.characters,
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(6),
                      ],
                      onChanged: (_) {
                        if (_codeError != null) {
                          setState(() => _codeError = null);
                        }
                      },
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
                        errorText: _codeError,
                      ),
                    ),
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
                        const Icon(
                          Icons.check_circle_rounded,
                          color: AppColors.azul,
                          size: 28,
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
                    : Icon(done
                        ? Icons.done_rounded
                        : Icons.check_circle_outline),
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
