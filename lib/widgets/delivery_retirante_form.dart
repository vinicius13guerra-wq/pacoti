import 'package:flutter/material.dart';
import 'package:icons_d2/vadivam.dart';

import '../config/app_theme.dart';
import '../models/delivery_proof.dart';

/// Formulário de quem retirou (extraído de DeliverySheet): tipo de
/// retirante (morador / autorizado / outra pessoa / portaria) e os
/// campos de nome, documento e "autorizado por".
class DeliveryRetiranteForm extends StatelessWidget {
  final String retiranteTipo;
  final ValueChanged<String> onRetiranteTipoChanged;
  final List<AuthorizedPerson> autorizados;
  final AuthorizedPerson? autorizadoSelecionado;
  final ValueChanged<AuthorizedPerson?> onAutorizadoSelecionadoChanged;
  final TextEditingController nomeCtrl;
  final TextEditingController docCtrl;
  final TextEditingController autorizadoPorCtrl;
  final String? residentName;

  const DeliveryRetiranteForm({
    super.key,
    required this.retiranteTipo,
    required this.onRetiranteTipoChanged,
    required this.autorizados,
    required this.autorizadoSelecionado,
    required this.onAutorizadoSelecionadoChanged,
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
              label: 'Autorizado',
              icon: VadivamIcons.badge,
              selected: retiranteTipo == 'autorizado',
              onTap: () =>
                  onRetiranteTipoChanged('autorizado'),
            ),
            _ChoiceChip(
              label: 'Outra pessoa',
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

        if (retiranteTipo == 'autorizado') ...[
          if (autorizados.isNotEmpty)
            DropdownButtonFormField<AuthorizedPerson>(
              value: autorizadoSelecionado,
              items: autorizados
                  .map((a) => DropdownMenuItem(
                        value: a,
                        child: Text(
                            '${a.nome}${a.parentesco != null ? ' (${a.parentesco})' : ''}'),
                      ))
                  .toList(),
              onChanged: (v) =>
                  onAutorizadoSelecionadoChanged(v),
              decoration: const InputDecoration(
                labelText: 'Morador autorizado',
                prefixIcon: VadivamIcon(VadivamIcons.shieldCheck),
              ),
            ),
          const SizedBox(height: 12),
          TextFormField(
            controller: nomeCtrl,
            decoration: const InputDecoration(
              labelText:
                  'Nome de quem retira (se não for um autorizado cadastrado)',
              prefixIcon: VadivamIcon(VadivamIcons.user),
            ),
          ),
          const SizedBox(height: 12),
        ] else if (retiranteTipo == 'outro') ...[
          TextFormField(
            controller: nomeCtrl,
            decoration: const InputDecoration(
              labelText: 'Nome de quem está retirando *',
              prefixIcon: VadivamIcon(VadivamIcons.user),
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
              prefixIcon: VadivamIcon(VadivamIcons.badge),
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
              prefixIcon: const VadivamIcon(VadivamIcons.user),
            ),
          ),
        if (retiranteTipo == 'outro' ||
            retiranteTipo == 'autorizado') ...[
          const SizedBox(height: 12),
          TextFormField(
            controller: autorizadoPorCtrl,
            decoration: const InputDecoration(
              labelText: 'Autorizado por (nome do morador)',
              prefixIcon: VadivamIcon(VadivamIcons.phoneCall),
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
        size: 16,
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
