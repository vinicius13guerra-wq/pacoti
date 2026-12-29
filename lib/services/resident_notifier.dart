import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_theme.dart';
import '../models/package.dart';
import '../models/resident.dart';
import '../utils/text_normalize.dart';
import 'evolution_notifier.dart';
import 'supabase_service.dart';
import 'whatsapp_message.dart';

/// Aviso ao morador por WhatsApp, compartilhado pelo Rastreio e pela
/// folha agrupada por morador. Antes o fluxo vivia só em
/// TrackingScreen._notifyResident e não podia ser reaproveitado.
///
/// Item 5 (1.0.35+36): o reenvio passa a ser permitido — o aviso
/// cobre TODAS as encomendas pendentes do morador, não só as nunca
/// avisadas. O que barra repetição imediata agora é o cooldown de
/// 60s + a idempotência no banco (022), não o filtro. O transporte
/// é a Evolution quando configurada (mesmo disparo do automático,
/// com origem 'manual'); sem config, cai no fluxo manual via wa.me
/// exatamente como antes — e só o manual abre o diálogo "Mensagem
/// enviada?" (o automático NUNCA o abre).
///
/// Retorna true quando o aviso foi confirmado (e as encomendas
/// marcadas como avisadas). Falha no envio automático retorna false
/// mas registra o estado de falha (selo no card, item 6) — o selo
/// aparece no próximo reload do Rastreio.
class ResidentNotifier {
  static const defaultMessageTemplate = WhatsAppMessage.defaultTemplate;

  /// Página do morador (link secreto por morador), no domínio
  /// próprio do Pacoti. Fonte única em [WhatsAppMessage].
  static const moradorPageBaseUrl = WhatsAppMessage.moradorPageBaseUrl;

  static Future<bool> notifyResident(
    BuildContext context,
    Resident resident, {
    Package? fallbackPackage,
  }) async {
    try {
      final supabase = SupabaseService();
      // Reenvio permitido (item 5): avisa todas as pendentes do
      // morador — um segundo aviso reenvia o lote inteiro (a
      // mensagem é por morador, não por pacote).
      final allPending = (await supabase.getPackagesByResident(resident.id))
          .where((p) => p.status.isPending)
          .toList();
      var packages = allPending;
      if (packages.isEmpty &&
          fallbackPackage != null &&
          fallbackPackage.status.isPending) {
        // Lista desatualizada e a encomenda tocada não veio nela:
        // avisa ao menos a encomenda tocada.
        packages = [fallbackPackage];
      }
      if (packages.isEmpty) {
        if (!context.mounted) return false;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Nenhuma encomenda pendente para avisar.'),
          ),
        );
        return false;
      }

      // Evolution configurada? Automático e manual usam o mesmo
      // disparo (só muda a origem); sem config, cai no wa.me.
      // Sem condominio_id não há onde gravar o envio (022 exige
      // a coluna): nesse caso o manual também é o caminho.
      final evolutionConfig = await EvolutionNotifier.getConfig();
      final condoId = evolutionConfig == null
          ? null
          : await supabase.ensureCurrentCondominiumId();
      if (evolutionConfig != null && condoId != null) {
        final result = await EvolutionNotifier.send(
          resident: resident,
          packages: packages,
          condominioId: condoId,
          origem: NotifyOrigin.manual,
          config: evolutionConfig,
        );
        if (!context.mounted) return false;
        if (result.ok) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(packages.length == 1
                  ? '${resident.fullName} avisado!'
                  : '${resident.fullName} avisado (${packages.length} encomendas)!'),
            ),
          );
          return true;
        }
        if (result.inCooldown) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Aguarde ${EvolutionNotifier.formatRemaining(result.cooldownRemaining ?? Duration.zero)} para reenviar o aviso.',
              ),
            ),
          );
          return false;
        }
        if (result.duplicate) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Este aviso já foi enviado agora há pouco.'),
            ),
          );
          return false;
        }
        // Falha: o selo "Falha no aviso" aparece no card no
        // próximo reload do Rastreio — o porteiro reenvia por lá.
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Falha ao enviar o aviso: ${result.error ?? 'erro desconhecido'}',
            ),
          ),
        );
        return false;
      }

      // --- Fluxo manual (wa.me) — fallback sem Evolution ---
      final settings = await supabase.getWhatsAppSettings();
      final portariaPhone = settings['whatsapp_portaria'] ?? '';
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

      final prepared = await EvolutionNotifier.prepareMessage(
        resident: resident,
        packages: packages,
      );
      if (!prepared.isOk) {
        if (!context.mounted) return false;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(prepared.error!),
            backgroundColor: AppColors.pending,
          ),
        );
        return false;
      }
      final message = prepared.message!;
      final residentPhone = prepared.residentPhone!;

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

      // Record notification in DB (uma por encomenda do lote) e
      // limpa um eventual estado de falha anterior (item 6).
      for (final p in packages) {
        await supabase.recordNotification(
          packageId: p.id,
          residentId: resident.id,
          mensagem: message,
        );
        await supabase.markNotifyStatus(packageId: p.id, status: 'ok');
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
