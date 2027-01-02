import 'package:flutter/material.dart';
import 'package:icons_d2/vadivam.dart';
import '../config/app_theme.dart';
import '../models/delivery_type.dart';

/// Seletor de tipo de entrega (tela 04): dropdown Topic Menu Default —
/// itens com ícone, selecionado com marca azul. A seleção e o "Outros"
/// (tipo customizado) são preservados; o campo customizado continua
/// sendo tratado pelo chamador via [showCustomInput] /
/// [onCustomTypeConfirmed], como antes.
class PackageTypeSelector extends StatelessWidget {
  final String selectedType;
  final ValueChanged<String> onTypeSelected;
  final bool showCustomInput;
  final ValueChanged<String>? onCustomTypeConfirmed;

  const PackageTypeSelector({
    super.key,
    required this.selectedType,
    required this.onTypeSelected,
    this.showCustomInput = false,
    this.onCustomTypeConfirmed,
  });

  @override
  Widget build(BuildContext context) {
    // O valor precisa existir nos itens do menu; qualquer outro valor
    // (ex.: seleção antiga) mostra o hint em vez de quebrar o dropdown.
    final validValue = DeliveryType.defaults.any((t) => t.id == selectedType)
        ? selectedType
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'TIPO DE ENTREGA',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: validValue,
          isExpanded: true,
          hint: Text(
            'Selecione o tipo de entrega',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          decoration: InputDecoration(
            prefixIcon: VadivamIcon(
              VadivamIcons.truck,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              size: 20
            ),
          ),
          items: DeliveryType.defaults.map((type) {
            final isSelected = selectedType == type.id;
            return DropdownMenuItem<String>(
              value: type.id,
              child: Row(
                children: [
                  Text(type.iconEmoji),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      type.name,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                  if (isSelected)
                    VadivamIcon(
                      VadivamIcons.check,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? AppColors.azulOnDark
                          : AppColors.azul,
                      size: 17,
                    ),
                ],
              ),
            );
          }).toList(),
          onChanged: (value) {
            if (value != null) onTypeSelected(value);
          },
        ),
      ],
    );
  }
}
