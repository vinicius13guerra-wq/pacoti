import 'package:flutter/material.dart';
import 'package:icons_d2/vadivam.dart';

import '../config/app_theme.dart';

/// Formulário de quem retirou (extraído de DeliverySheet): tipo de
/// retirante (morador / outra pessoa / portaria) e os
/// campos de nome, documento e "autorizado por".
class DeliveryRetiranteForm extends StatelessWidget {
  final String retiranteTipo;
  final ValueChanged<String> onRetiranteTipoChanged;
  final TextEditingController nomeCtrl;
  final TextEditingController docCtrl;
  final TextEditingController autorizadoPorCtrl;
  final String? residentName;

  const DeliveryRetiranteForm({
    super.key,
    required this.retiranteTipo,
    required this.onRetiranteTipoChanged,
    required this.nomeCtrl,
    required this.docCtrl,
    required this.autorizadoPorCtrl,
    required this.residentName,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('QUEM ESTÁ RETIRANDO?',
            style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            _ChoiceChip(
              label: 'Próprio morador',
              icon: VadivamIcons.user,
              selected: retiranteTipo == 'morador',
              onTap: () =>
                  onRetiranteTipoChanged('morador'),
            ),
            _ChoiceChip(
              label: 'Outra pessoa',
              // Task 4 (1.0.38+39, auditoria): fica `users` — aqui
              // "outra pessoa" é explicitamente NÃO-morador (vs
              // `user` do "Próprio morador"); `usersRound` é o
              // ícone da seção Moradores e confundiria os dois.
              icon: VadivamIcons.users,
              selected: retiranteTipo == 'outro',
              onTap: () =>
                  onRetiranteTipoChanged('outro'),
            ),
            _ChoiceChip(
              label: 'Portaria',
              icon: VadivamIcons.headset,
              selected: retiranteTipo == 'funcionario',
              onTap: () => onRetiranteTipoChanged('funcionario'),
            ),
          ],
        ),
        const SizedBox(height: 12),

        if (retiranteTipo == 'outro') ...[
          TextFormField(
            controller: nomeCtrl,
            decoration: const InputDecoration(
              labelText: 'Nome de quem está retirando *',
              prefixIcon: VadivamIcon(VadivamIcons.user, size: 20),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (retiranteTipo != 'morador' &&
            retiranteTipo != 'funcionario') ...[
          TextFormField(
            controller: docCtrl,
            decoration: const InputDecoration(
              labelText: 'Documento (CPF/RG) de quem retira',
              prefixIcon: VadivamIcon(VadivamIcons.badge, size: 20),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (retiranteTipo == 'morador')
          TextFormField(
            controller: nomeCtrl,
            decoration: InputDecoration(
              labelText: 'Nome de quem retira',
              hintText: residentName ?? 'Morador',
              prefixIcon: const VadivamIcon(VadivamIcons.user, size: 20),
            ),
          ),
        if (retiranteTipo == 'outro') ...[
          const SizedBox(height: 12),
          TextFormField(
            controller: autorizadoPorCtrl,
            decoration: const InputDecoration(
              labelText: 'Autorizado por (nome do morador)',
              prefixIcon: VadivamIcon(VadivamIcons.phoneCall, size: 20),
            ),
          ),
        ],
        const SizedBox(height: 16),
      ],
    );
  }
}

class _ChoiceChip extends StatelessWidget {
  final String label;
  final VadivamIconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _ChoiceChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      avatar: VadivamIcon(
        icon,
        size: 13,
        color: selected
            ? Colors.white
            : (Theme.of(context).brightness == Brightness.dark
                ? AppColors.azulOnDark
                : AppColors.azul),
      ),
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: AppColors.azul,
      labelStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: selected
                ? Colors.white
                : Theme.of(context).colorScheme.onSurface,
          ),
    );
  }
}
