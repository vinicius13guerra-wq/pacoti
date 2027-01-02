import 'package:flutter/material.dart';
import 'package:icons_d2/vadivam.dart';

import '../config/app_theme.dart';
import '../models/package_filters.dart';
import '../utils/app_datetime.dart';
import '../widgets/app_grid.dart';

class FilterBottomSheet extends StatefulWidget {
  final PackageFilters initialFilters;
  final ValueChanged<PackageFilters> onApplyFilters;

  const FilterBottomSheet({
    super.key,
    required this.initialFilters,
    required this.onApplyFilters,
  });

  @override
  State<FilterBottomSheet> createState() => _FilterBottomSheetState();
}

class _FilterBottomSheetState extends State<FilterBottomSheet> {
  late TextEditingController _residentNameController;
  late TextEditingController _blockController;
  late TextEditingController _apartmentController;
  late TextEditingController _deliveryTypeController;
  DateTime? _dateFrom;
  DateTime? _dateTo;

  /// Item 17 (1.0.30+31): cada situação tem o seu próprio campo
  /// de data — entrega (data_entrega) e aviso (last_notified_at).
  /// _dateFrom/_dateTo continuam sendo o recebimento.
  DateTime? _deliveredDateFrom;
  DateTime? _deliveredDateTo;
  DateTime? _notifiedDateFrom;
  DateTime? _notifiedDateTo;

  @override
  void initState() {
    super.initState();
    _residentNameController = TextEditingController(
      text: widget.initialFilters.residentName ?? '',
    );
    _blockController = TextEditingController(
      text: widget.initialFilters.block ?? '',
    );
    _apartmentController = TextEditingController(
      text: widget.initialFilters.apartment ?? '',
    );
    _deliveryTypeController = TextEditingController(
      text: widget.initialFilters.deliveryType ?? '',
    );
    _dateFrom = widget.initialFilters.dateFrom;
    _dateTo = widget.initialFilters.dateTo;
    _deliveredDateFrom = widget.initialFilters.deliveredDateFrom;
    _deliveredDateTo = widget.initialFilters.deliveredDateTo;
    _notifiedDateFrom = widget.initialFilters.notifiedDateFrom;
    _notifiedDateTo = widget.initialFilters.notifiedDateTo;
  }

  @override
  void dispose() {
    _residentNameController.dispose();
    _blockController.dispose();
    _apartmentController.dispose();
    _deliveryTypeController.dispose();
    super.dispose();
  }

  Future<void> _selectDate(
    BuildContext context,
    DateTime? current,
    ValueChanged<DateTime> onPicked,
  ) async {
    final firstDate = DateTime(2020);
    final lastDate = DateTime.now().add(const Duration(days: 365));

    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? DateTime.now(),
      firstDate: firstDate,
      lastDate: lastDate,
    );

    if (picked != null) onPicked(picked);
  }

  /// Texto vazio vira null: campo sem valor é ausência de filtro
  /// (o `PackageFilters.isEmpty` conta só o que foi preenchido).
  String? _textOrNull(String text) {
    final trimmed = text.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  void _apply() {
    final filters = PackageFilters(
      residentName: _textOrNull(_residentNameController.text),
      block: _textOrNull(_blockController.text),
      apartment: _textOrNull(_apartmentController.text),
      deliveryType: _textOrNull(_deliveryTypeController.text),
      dateFrom: _dateFrom,
      dateTo: _dateTo,
      deliveredDateFrom: _deliveredDateFrom,
      deliveredDateTo: _deliveredDateTo,
      notifiedDateFrom: _notifiedDateFrom,
      notifiedDateTo: _notifiedDateTo,
    );
    widget.onApplyFilters(filters);
    Navigator.of(context).pop();
  }

  void _clear() {
    setState(() {
      _residentNameController.clear();
      _blockController.clear();
      _apartmentController.clear();
      _deliveryTypeController.clear();
      _dateFrom = null;
      _dateTo = null;
      _deliveredDateFrom = null;
      _deliveredDateTo = null;
      _notifiedDateFrom = null;
      _notifiedDateTo = null;
    });
    widget.onApplyFilters(const PackageFilters());
    Navigator.of(context).pop();
  }

  /// Item 4 (1.0.31+32): um campo de data (De ou Até) com o seu
  /// próprio botão de limpar (×). O × só aparece quando o campo
  /// tem data; limpar um campo zera só a sua variável — os outros
  /// campos e os demais filtros não são tocados.
  Widget _dateField({
    required String label,
    required DateTime? value,
    required ValueChanged<DateTime> onPicked,
    required VoidCallback onClear,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    // Sem Expanded aqui: o tamanho vem do GridSpan do _dateRangeRow.
    return InkWell(
      onTap: () => _selectDate(context, value, onPicked),
        borderRadius: BorderRadius.circular(12),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            // Adendo (1.0.40+41): o Center é o conserto da causa raiz
            // do tamanho — o slot prefixIcon envolve o ícone num
            // ConstrainedBox com o mínimo do prefixIconConstraints
            // (36×36; o padrão é 48) e prende o SizedBox de 16 PARA
            // CIMA até o mínimo (glifo a 36dp). O Center absorve o
            // mínimo e o glifo fica em 16. As constraints 36×36
            // ficam: só definem a largura do slot, não o glifo.
            prefixIcon: Center(
              child: VadivamIcon(VadivamIcons.calendarDays,
                  color: colorScheme.onSurfaceVariant, size: 16),
            ),
            prefixIconConstraints: const BoxConstraints(
              minWidth: 36,
              minHeight: 36,
            ),
            // O × é um IconButton dentro do campo: o toque nele
            // vence o InkWell externo e só limpa esta data, sem
            // abrir o seletor de data.
            suffixIcon: value != null
                ? IconButton(
                    onPressed: onClear,
                    icon: const VadivamIcon(VadivamIcons.x, size: 15),
                    tooltip: 'Limpar data',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                  )
                : null,
            // O sufixo padrão tem 48dp de mínimo e espremeria a
            // data ("24/12/2026") em telas estreitas — 32dp bastam
            // para o × e deixam o texto inteiro.
            suffixIconConstraints: const BoxConstraints(
              minWidth: 32,
              minHeight: 32,
            ),
          ),
          child: Text(
            value != null ? AppDateTime.formatDate(value) : 'Selecionar',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
    );
  }

  /// Item 17: um par de datas (De/Até) para uma situação — o
  /// título diz de qual data se trata (recebimento, entrega, aviso).
  Widget _dateRangeRow({
    required String title,
    required DateTime? from,
    required DateTime? to,
    required ValueChanged<DateTime> onFrom,
    required ValueChanged<DateTime> onTo,
    required VoidCallback onClearFrom,
    required VoidCallback onClearTo,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
        ),
        const SizedBox(height: 8),
        // Grid: De e Até lado a lado, span 4 + span 4.
        GridRow(
          spans: [
            GridSpan(
              span: 4,
              child: _dateField(
                label: 'De',
                value: from,
                onPicked: onFrom,
                onClear: onClearFrom,
              ),
            ),
            GridSpan(
              span: 4,
              child: _dateField(
                label: 'Até',
                value: to,
                onPicked: onTo,
                onClear: onClearTo,
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final azulText = isDark ? AppColors.azulOnDark : AppColors.azul;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.7,
      ),
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color ?? Theme.of(context).colorScheme.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadii.sheetTop),
        ),
      ),
      // Item 3 (1.0.31+32): o botão "Aplicar Filtros" ficava no
      // limite inferior da tela, sobreposto pela barra de navegação
      // do Android. Causa: o sheet é aberto sem useSafeArea (ver
      // tracking_screen.dart _showFilters), então ele chega até a
      // borda física da tela e só o teclado era descontado. Soma o
      // padding inferior do sistema (barra de navegação/gestos) ao
      // padding do teclado para o botão terminar acima da barra.
      padding: EdgeInsets.only(
        left: AppGrid.margin,
        right: AppGrid.margin,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom +
            MediaQuery.of(context).padding.bottom +
            16,
      ),
      // Item 17: com 3 pares de datas a folha ficou mais alta que
      // antes — rola dentro do limite de 0.7 da tela.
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
                color: colorScheme.outline,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                'Filtros',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: _clear,
                style: TextButton.styleFrom(
                  foregroundColor: azulText,
                ),
                icon: const VadivamIcon(VadivamIcons.funnelX, size: 16),
                label: const Text('Limpar'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _residentNameController,
            decoration: InputDecoration(
              labelText: 'Nome do Morador',
              // Adendo (1.0.40+41): Center no prefixIcon — ver o
              // comentário no campo de data (_dateField): sem ele o
              // slot prende o glifo em 36dp (mínimo das constraints).
              prefixIcon: Center(
                child: VadivamIcon(VadivamIcons.userSearch,
                    color: colorScheme.onSurfaceVariant, size: 16),
              ),
              prefixIconConstraints: const BoxConstraints(
                minWidth: 36,
                minHeight: 36,
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Grid: Bloco e Apto lado a lado, span 4 + span 4.
          GridRow(
            spans: [
              GridSpan(
                span: 4,
                child: TextField(
                  controller: _blockController,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    labelText: 'Bloco',
                    prefixIcon: Center(
                      child: VadivamIcon(VadivamIcons.building,
                          color: colorScheme.onSurfaceVariant, size: 16),
                    ),
                    prefixIconConstraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 36,
                    ),
                  ),
                ),
              ),
              GridSpan(
                span: 4,
                child: TextField(
                  controller: _apartmentController,
                  decoration: InputDecoration(
                    labelText: 'Apto',
                    prefixIcon: Center(
                      child: VadivamIcon(VadivamIcons.house,
                          color: colorScheme.onSurfaceVariant, size: 16),
                    ),
                    prefixIconConstraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 36,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _deliveryTypeController,
            decoration: InputDecoration(
              labelText: 'Tipo de Entrega',
              prefixIcon: Center(
                child: VadivamIcon(VadivamIcons.package,
                    color: colorScheme.onSurfaceVariant, size: 16),
              ),
              prefixIconConstraints: const BoxConstraints(
                minWidth: 36,
                minHeight: 36,
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Item 17: um campo de data por situação — cada um filtra
          // a sua coluna (recebimento, entrega, aviso). Os filtros
          // de status e de aviso continuam valendo junto.
          _dateRangeRow(
            title: 'Data de recebimento',
            from: _dateFrom,
            to: _dateTo,
            onFrom: (d) => setState(() => _dateFrom = d),
            onTo: (d) => setState(() => _dateTo = d),
            onClearFrom: () => setState(() => _dateFrom = null),
            onClearTo: () => setState(() => _dateTo = null),
          ),
          const SizedBox(height: 12),
          _dateRangeRow(
            title: 'Data de entrega',
            from: _deliveredDateFrom,
            to: _deliveredDateTo,
            onFrom: (d) => setState(() => _deliveredDateFrom = d),
            onTo: (d) => setState(() => _deliveredDateTo = d),
            onClearFrom: () => setState(() => _deliveredDateFrom = null),
            onClearTo: () => setState(() => _deliveredDateTo = null),
          ),
          const SizedBox(height: 12),
          _dateRangeRow(
            title: 'Data do aviso (WhatsApp)',
            from: _notifiedDateFrom,
            to: _notifiedDateTo,
            onFrom: (d) => setState(() => _notifiedDateFrom = d),
            onTo: (d) => setState(() => _notifiedDateTo = d),
            onClearFrom: () => setState(() => _notifiedDateFrom = null),
            onClearTo: () => setState(() => _notifiedDateTo = null),
          ),
          const SizedBox(height: 24),
          // Grid: o botão principal ocupa as 8 colunas.
          GridRow(
            spans: [
              GridSpan(
                span: 8,
                child: FilledButton(
                  onPressed: _apply,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.azul,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                  child: const Text('Aplicar Filtros'),
                ),
              ),
            ],
          ),
        ],
        ),
      ),
    );
  }
}
