import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_theme.dart';
import '../models/package.dart';
import '../models/resident.dart';
import '../utils/text_normalize.dart';
import 'delivery_service.dart';
import 'supabase_service.dart';

/// Aviso ao morador por WhatsApp, compartilhado pelo Rastreio e pelo
/// pop-up pós-registro do Protocolo. Antes o fluxo vivia só em
/// TrackingScreen._notifyResident e não podia ser reaproveitado.
///
/// Avisa só as encomendas pendentes ainda NÃO avisadas (tabela
/// notificacoes): um segundo aviso traz só as novas, sem repetir as
/// que já foram avisadas. Retorna true quando o WhatsApp foi aberto
/// com a mensagem pronta.
class ResidentNotifier {
  static const defaultMessageTemplate =
      'Olá {nome}, sua encomenda chegou na portaria! Veja sua encomenda e o código de retirada aqui: {link}';

  /// Página do morador (link secreto por morador), no domínio
  /// próprio do Pacoti. O redirecionamento no Cloudflare espera o
  /// token no caminho (pacoti.app/m/<token>) e devolve a página com
  /// ?m=<token> — por isso o link é montado como base/token.
  static const moradorPageBaseUrl = 'https://pacoti.app/m';

  /// Nome do tipo de entrega para exibição: o nome personalizado
  /// (tipo "Outros") tem prioridade sobre o nome do tipo.
  static String deliveryTypeLabel(Package p) {
    final custom = (p.customDeliveryType ?? '').trim();
    if (custom.isNotEmpty) return custom;
    return p.deliveryTypeName.trim();
  }

  static Future<bool> notifyResident(
    BuildContext context,
    Resident resident, {
    Package? fallbackPackage,
  }) async {
    try {
      final supabase = SupabaseService();
      // Avisa só as encomendas ainda NÃO avisadas: cada aviso grava
      // uma linha em notificacoes por pacote, então um segundo aviso
      // (ex.: chegou uma 4ª encomenda) traz só as novas, sem repetir
      // as que já foram avisadas.
      final allPending = (await supabase.getPackagesByResident(resident.id))
          .where((p) => p.status == 'recebido')
          .toList();
      final notifiedIds = await supabase.getNotifiedPackageIds(
          allPending.map((p) => p.id).toList());
      var packages =
          allPending.where((p) => !notifiedIds.contains(p.id)).toList();
      if (packages.isEmpty &&
          allPending.isEmpty &&
          fallbackPackage != null) {
        // Lista desatualizada e a encomenda tocada não veio nela:
        // avisa ao menos a encomenda tocada — mas só se ela ainda
        // não foi avisada. Item 6 (1.0.32+33): antes o fallback
        // entrava sem checar o histórico, então a mesma encomenda
        // era avisada de novo por aqui.
        final fallbackNotified = await supabase.getNotifiedPackageIds(
            [fallbackPackage.id]);
        if (!fallbackNotified.contains(fallbackPackage.id)) {
          packages = [fallbackPackage];
        }
      }
      if (packages.isEmpty) {
        if (!context.mounted) return false;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'Todas as encomendas deste morador já foram avisadas.'),
          ),
        );
        return false;
      }

      // Códigos com o tipo de entrega de cada pacote. Pacote único
      // usa o código puro (o tipo vai no {tipo} do modelo); com
      // vários, cada um vira "ABC123 (Mercado Livre)".
      final codes = packages.map((p) {
        final code = (p.packageCode ?? '').trim().isNotEmpty
            ? p.packageCode!.trim()
            : p.deliveryTypeName;
        final type = deliveryTypeLabel(p);
        if (packages.length == 1 || type.isEmpty) return code;
        return '$code ($type)';
      }).toList();
      final pickupCodes = <String>[];
      for (final p in packages) {
        pickupCodes.add(await DeliveryService().ensurePickupCode(p.id));
      }
      final settings = await supabase.getWhatsAppSettings();
      final portariaPhone = settings['whatsapp_portaria'] ?? '';
      final savedTemplate =
          settings['whatsapp_mensagem'] ?? defaultMessageTemplate;
      // Link secreto do morador (SQL 006): a mensagem leva o link em
      // vez da encomenda e do código. Se o modelo salvo não tem {link}
      // (modelo antigo, feito para encomenda + código), usa o modelo
      // novo — o antigo não dá para converter de forma limpa. Sem
      // token (não deve acontecer após o backfill), mantém o
      // comportamento antigo.
      final token = (resident.linkToken ?? '').trim();
      final link = token.isEmpty ? '' : '$moradorPageBaseUrl/$token';
      final messageTemplate = link.isEmpty
          ? savedTemplate
          : (savedTemplate.contains('{link}')
              ? savedTemplate
              : defaultMessageTemplate);

      if (portariaPhone.isEmpty) {
        if (!context.mounted) return false;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'Configure o WhatsApp da portaria em Ajustes antes de notificar.'),
            backgroundColor: AppColors.pending,
          ),
        );
        return false;
      }

      // {tipo}: pacote único usa o tipo dele; com vários, o tipo já
      // vai dentro de cada código, então deixa vazio (e os espaços
      // duplos são limpos abaixo) em vez de repetir "Mercado Livre,
      // Shopee (ABC123 (Mercado Livre), ...)".
      final tipoValue = packages.length == 1
          ? deliveryTypeLabel(packages.first)
          : '';
      var message = messageTemplate
          .replaceAll('{nome}', resident.name)
          .replaceAll('{codigo}', codes.join(', '))
          .replaceAll('{codigos}', codes.join(', '))
          .replaceAll('{quantidade}', packages.length.toString())
          .replaceAll('{tipo}', tipoValue)
          .replaceAll('{codigo_retirada}', pickupCodes.join(', '))
          .replaceAll('{link}', link);
      if (packages.length > 1) {
        // Singular -> plural no texto final (vale para o modelo padrão
        // e para modelos personalizados escritos no mesmo formato).
        message = message
            .replaceAll('sua encomenda', 'suas encomendas')
            .replaceAll('Sua encomenda', 'Suas encomendas')
            .replaceAll('chegou na portaria', 'chegaram na portaria')
            .replaceAll('uma encomenda', 'encomendas')
            .replaceAll('Código de retirada', 'Códigos de retirada')
            .replaceAll('o código de retirada', 'os códigos de retirada');
      }
      // Garante que o código de retirada sempre vai na mensagem, mesmo
      // que a mensagem salva em Ajustes seja a antiga, sem o
      // placeholder {codigo_retirada} — só quando NÃO há link: com
      // link, o código fica na página, não na mensagem.
      if (link.isEmpty && !messageTemplate.contains('{codigo_retirada}')) {
        message +=
            '\nCódigo${packages.length > 1 ? 's' : ''} de retirada: ${pickupCodes.join(', ')}';
      }
      // Limpa espaços duplos (ex.: "{tipo} vazio" no modelo padrão
      // com vários pacotes).
      message = message.replaceAll(RegExp(r' {2,}'), ' ');

      // Item 3 (1.0.32+33): o número gravado já é a forma canônica
      // (só dígitos, com 55). O código antigo remontava o número
      // com startsWith('55') — DDD 55 virava código do país — e
      // montava o wa.me COM o '+' ("wa.me/+55..."), fora do
      // formato internacional documentado. Números antigos
      // gravados sem o 55 (11 dígitos) ainda são aceitos aqui.
      final residentPhone =
          TextNormalize.normalizeWhatsapp(resident.whatsapp ?? '');
      if (residentPhone.isEmpty) {
        if (!context.mounted) return false;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Morador não possui WhatsApp cadastrado.'),
            backgroundColor: AppColors.pending,
          ),
        );
        return false;
      }
      if (!TextNormalize.isValidWhatsapp(residentPhone)) {
        if (!context.mounted) return false;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'WhatsApp do morador inválido — confira o número '
              'com DDD no cadastro do morador.',
            ),
            backgroundColor: AppColors.pending,
          ),
        );
        return false;
      }

      // Open WhatsApp with the message (wa.me: só dígitos, sem '+').
      final whatsappUrl = TextNormalize.waMeUrl(residentPhone, message);

      // R1: o aviso só é gravado DEPOIS que o WhatsApp abre — e só
      // depois que o porteiro confirma que enviou. Antes a
      // notificação era gravada antes do launchUrl, então um
      // WhatsApp que nem abriu já marcava o pacote como avisado.
      final opened = await launchUrl(
        Uri.parse(whatsappUrl),
        mode: LaunchMode.externalApplication,
      );
      if (!opened) {
        // Item 7 (Murphy): o wa.me não abriu (ex.: WhatsApp não
        // instalado) — antes a mensagem dizia só "não foi possível
        // abrir" e não dava saída. Agora diz o motivo provável e
        // oferece a alternativa: copiar a mensagem pronta (que já
        // traz o link do morador) e enviar por outro meio. Nada é
        // marcado como avisado.
        if (!context.mounted) return false;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'WhatsApp não instalado ou não foi possível abrir. '
              'Nada foi marcado como avisado — copie a mensagem e '
              'envie por outro meio.',
            ),
            backgroundColor: AppColors.pending,
            duration: const Duration(seconds: 6),
            action: SnackBarAction(
              label: 'Copiar mensagem',
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: message));
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Mensagem copiada!'),
                  ),
                );
              },
            ),
          ),
        );
        return false;
      }

      if (!context.mounted) return false;
      final sent = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Mensagem enviada?'),
          content: Text(
            packages.length == 1
                ? 'Você enviou a mensagem no WhatsApp para ${resident.fullName}?'
                : 'Você enviou a mensagem no WhatsApp para ${resident.fullName} (${packages.length} encomendas)?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Não'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Sim, enviei'),
            ),
          ],
        ),
      );
      if (sent != true) {
        if (!context.mounted) return false;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Não marcado como avisado — as encomendas continuam '
              'como não avisadas.',
            ),
          ),
        );
        return false;
      }

      // Record notification in DB (uma por encomenda do lote)
      for (final p in packages) {
        await supabase.recordNotification(
          packageId: p.id,
          residentId: resident.id,
          mensagem: message,
        );
      }

      if (!context.mounted) return true;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(packages.length == 1
              ? '${resident.fullName} avisado!'
              : '${resident.fullName} avisado (${packages.length} encomendas)!'),
        ),
      );
      return true;
    } catch (e) {
      if (!context.mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erro ao notificar: $e')),
      );
      return false;
    }
  }
}

