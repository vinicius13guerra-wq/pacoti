import 'package:flutter/material.dart';
import '../models/delivery_type.dart';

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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Tipo de Entrega',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: DeliveryType.defaults.map((type) {
            final isSelected = selectedType == type.id;
            return FilterChip(
              label: Text('${type.iconEmoji} ${type.name}'),
              selected: isSelected,
              onSelected: (selected) {
                onTypeSelected(selected ? type.id : '');
              },
              selectedColor: type.color.withValues(alpha: 0.2),
              checkmarkColor: type.color,
            );
          }).toList(),
        ),
      ],
    );
  }
}
