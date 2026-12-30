import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:icons_d2/vadivam.dart';

import '../config/app_theme.dart';
import '../models/delivery_method.dart';
import 'code_entry_field.dart';
import 'signature_pad.dart';

/// Comprovantes da entrega (extraído de DeliverySheet): toggles do
/// método de validação (código / PIN / assinatura), campo do código,
/// código do pacote, PIN, assinatura, foto e retirada excepcional.
/// A folha mantém a orquestração (estado, validação, chamada de
/// confirmação, estado de sucesso); este widget só apresenta os campos.
class DeliveryProofCapture extends StatelessWidget {
  final DeliveryMethod? metodoBase;
  final DeliveryMethod? metodo;
  final bool pinEnabled;
  final String? codigoPacote;
  final TextEditingController codigoCtrl;
  final TextEditingController pinCtrl;
  final TextEditingController obsCtrl;
  final CodeEntryFieldController codeField;
  final SignaturePadController signature;
  final Uint8List? fotoBytes;
  final ValueChanged<bool> onSetCodigo;
  final ValueChanged<bool> onSetPin;
  final ValueChanged<bool> onSetAssinatura;
  final ValueChanged<bool> onSetExcepcional;
  final VoidCallback onTakePhoto;
  final VoidCallback onClearPhoto;

  const DeliveryProofCapture({
    super.key,
    required this.metodoBase,
    required this.metodo,
    required this.pinEnabled,
    required this.codigoPacote,
    required this.codigoCtrl,
    required this.pinCtrl,
    required this.obsCtrl,
    required this.codeField,
    required this.signature,
    required this.fotoBytes,
    required this.onSetCodigo,
    required this.onSetPin,
    required this.onSetAssinatura,
    required this.onSetExcepcional,
    required this.onTakePhoto,
    required this.onClearPhoto,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('COMO A ENTREGA FOI VALIDADA?',
            style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        _CheckTile(
          value: metodoBase?.requiresCode ?? false,
          icon: VadivamIcons.mapPin,
          title: 'Código de retirada (uso único)',
          subtitle:
              'O morador recebe o código pelo WhatsApp e repassa a quem for retirar.',
          onChanged: onSetCodigo,
        ),
        if (metodoBase?.requiresCode ?? false)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: CodeEntryField(
              controller: codigoCtrl,
              fieldController: codeField,
              labelText: 'Código de retirada (6 dígitos)',
            ),
          ),
        if (codigoPacote != null &&
            codigoPacote!.isNotEmpty &&
            !(metodoBase?.requiresCode ?? false))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme
                    .surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  VadivamIcon(
                    VadivamIcons.keyRound,
                    size: 18,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment:
                          CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Código do pacote',
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
                        // Von Restorff (item 8): o código
                        // grande e espaçado, como nos
                        // detalhes — é o que se confere
                        // com o morador.
                        Text(
                          codigoPacote!,
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                                letterSpacing: 4,
                              ),
                        ),
                        Text(
                          'Confira com o morador se necessário',
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        // Item 6.1: sem PIN habilitado no condomínio,
        // a opção nem aparece.
        if (pinEnabled)
          _CheckTile(
            value: metodoBase?.requiresPin ?? false,
            icon: VadivamIcons.keyRound,
            title: 'PIN do morador',
            subtitle:
                'PIN de 4 dígitos cadastrado pelo morador no app.',
            onChanged: onSetPin,
          ),
        if (pinEnabled &&
            (metodoBase?.requiresPin ?? false))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TextFormField(
              controller: pinCtrl,
              keyboardType: TextInputType.number,
              obscureText: true,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(4),
              ],
              style: const TextStyle(
                fontFeatures: [FontFeature.tabularFigures()],
              ),
              decoration: const InputDecoration(
                labelText: 'PIN (4 dígitos)',
                prefixIcon: VadivamIcon(VadivamIcons.keyRound),
              ),
            ),
          ),
        _CheckTile(
          value: metodoBase?.requiresSignature ?? false,
          icon: VadivamIcons.penLine,
          title: 'Assinatura de quem retira',
          subtitle:
              'Assine abaixo com o dedo (obrigatório para retirante).',
          onChanged: onSetAssinatura,
        ),
        if (metodoBase?.requiresSignature ?? false) ...[
          const SizedBox(height: 8),
          SignaturePad(controller: signature),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => signature.clear(),
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context)
                            .brightness ==
                        Brightness.dark
                    ? AppColors.azulOnDark
                    : AppColors.azul,
                // Alvo de toque 48dp (item 1).
                minimumSize: const Size(0, 48),
              ),
              icon: const VadivamIcon(VadivamIcons.refreshCw, size: 18),
              label: const Text('Limpar'),
            ),
          ),
        ],
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: onTakePhoto,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Theme.of(context)
                      .colorScheme
                      .onSurface,
                  side: BorderSide(
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface),
                  minimumSize:
                      const Size(double.infinity, 48),
                ),
                icon: const VadivamIcon(VadivamIcons.camera),
                label: Text(fotoBytes == null
                    ? 'Foto do pacote/pessoa (opcional)'
                    : 'Foto capturada'),
              ),
            ),
            if (fotoBytes != null)
              IconButton(
                onPressed: onClearPhoto,
                icon: const VadivamIcon(VadivamIcons.x),
              ),
          ],
        ),
        const SizedBox(height: 16),

        // Retirada excepcional
        _CheckTile(
          value: metodo == DeliveryMethod.excepcional,
          icon: VadivamIcons.circleX,
          title: 'Retirada excepcional',
          subtitle:
              'Quando o código/PIN não pôde ser usado. Fica marcada em amarelo na auditoria.',
          onChanged: onSetExcepcional,
        ),
        if (metodo == DeliveryMethod.excepcional)
          TextFormField(
            controller: obsCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Justificativa *',
              hintText:
                  'Ex.: interfone/morador não atendeu; código expirou...',
              prefixIcon: VadivamIcon(VadivamIcons.notebookText),
            ),
          ),
      ],
    );
  }
}

class _CheckTile extends StatelessWidget {
  final bool value;
  final VadivamIconData icon;
  final String title;
  final String subtitle;
  final ValueChanged<bool> onChanged;

  const _CheckTile({
    required this.value,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return CheckboxListTile(
      value: value,
      onChanged: (v) => onChanged(v ?? false),
      activeColor: AppColors.azul,
      checkColor: Colors.white,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      secondary: VadivamIcon(icon,
          color: Theme.of(context).colorScheme.onSurface),
      title: Text(title, style: Theme.of(context).textTheme.bodyMedium),
      subtitle: Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
    );
  }
}
