import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../config/app_theme.dart';

class FilterBottomSheet extends StatefulWidget {
  final Map<String, dynamic> initialFilters;
  final Function(Map<String, dynamic>) onApplyFilters;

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

  @override
  void initState() {
    super.initState();
    _residentNameController = TextEditingController(
      text: widget.initialFilters['residentName'] ?? '',
    );
    _blockController = TextEditingController(
      text: widget.initialFilters['block'] ?? '',
    );
    _apartmentController = TextEditingController(
      text: widget.initialFilters['apartment'] ?? '',
    );
    _deliveryTypeController = TextEditingController(
      text: widget.initialFilters['deliveryType'] ?? '',
    );
    _dateFrom = widget.initialFilters['dateFrom'];
    _dateTo = widget.initialFilters['dateTo'];
  }

  @override
  void dispose() {
    _residentNameController.dispose();
    _blockController.dispose();
    _apartmentController.dispose();
    _deliveryTypeController.dispose();
    super.dispose();
  }

  Future<void> _selectDate(BuildContext context, bool isFrom) async {
    final initialDate = isFrom ? _dateFrom : _dateTo;
    final firstDate = DateTime(2020);
    final lastDate = DateTime.now().add(const Duration(days: 365));

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate ?? DateTime.now(),
      firstDate: firstDate,
      lastDate: lastDate,
    );

    if (picked != null) {
      setState(() {
        if (isFrom) {
          _dateFrom = picked;
        } else {
          _dateTo = picked;
        }
      });
    }
  }

  void _apply() {
    final filters = <String, dynamic>{
      'residentName': _residentNameController.text.trim(),
      'block': _blockController.text.trim(),
      'apartment': _apartmentController.text.trim(),
      'deliveryType': _deliveryTypeController.text.trim(),
      'dateFrom': _dateFrom,
      'dateTo': _dateTo,
    };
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
    });
    widget.onApplyFilters({});
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('dd/MM/yyyy');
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
          top: Radius.circular(16),
        ),
      ),
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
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
                icon: const Icon(Icons.clear_all, size: 18),
                label: const Text('Limpar'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _residentNameController,
            decoration: InputDecoration(
              labelText: 'Nome do Morador',
              prefixIcon: Icon(Icons.person_search_outlined,
                  color: colorScheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _blockController,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    labelText: 'Bloco',
                    prefixIcon: Icon(Icons.apartment_outlined,
                        color: colorScheme.onSurfaceVariant),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _apartmentController,
                  decoration: InputDecoration(
                    labelText: 'Apto',
                    prefixIcon: Icon(Icons.door_front_door_outlined,
                        color: colorScheme.onSurfaceVariant),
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
              prefixIcon: Icon(Icons.local_shipping_outlined,
                  color: colorScheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => _selectDate(context, true),
                  borderRadius: BorderRadius.circular(12),
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: 'Data Início',
                      prefixIcon: Icon(Icons.calendar_today_outlined,
                          color: colorScheme.onSurfaceVariant),
                    ),
                    child: Text(
                      _dateFrom != null
                          ? dateFormat.format(_dateFrom!)
                          : 'Selecionar',
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: InkWell(
                  onTap: () => _selectDate(context, false),
                  borderRadius: BorderRadius.circular(12),
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: 'Data Fim',
                      prefixIcon: Icon(Icons.calendar_today_outlined,
                          color: colorScheme.onSurfaceVariant),
                    ),
                    child: Text(
                      _dateTo != null
                          ? dateFormat.format(_dateTo!)
                          : 'Selecionar',
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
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
    );
  }
}
