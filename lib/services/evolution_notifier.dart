import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/package.dart';
import '../models/resident.dart';
import '../utils/app_datetime.dart';
import '../utils/text_normalize.dart';
import 'delivery_service.dart';
import 'notification_repository.dart';
import 'supabase_service.dart';
import 'whatsapp_message.dart';

/// Aviso ao morador por WhatsApp via Evolution API (item 5,
/// 1.0.35+36) — espelha o ResidentNotifier (fluxo manual via wa.me).
///
/// TRANSPORTE, NÃO REMETENTE: a Evolution só automatiza o envio —
/// a mensagem continua saindo do número da portaria (a instância
/// Evolution é o WhatsApp da portaria). O fluxo manual continua
/// existindo como fallback enquanto a Evolution não estiver
/// configurada (ver [getConfig]).
///
/// CONTRATO COM A EDGE FUNCTION `enviar-whatsapp` (o app nunca vê
/// a API key da Evolution — ela é segredo da função):
///   body: {to, message, idempotencyKey, protocoloIds, moradorId,
///          condominioId, origem}
///     to: número do morador, só dígitos com DDI (ex.: 553199999999)
///     message: texto pronto (o mesmo do fluxo manual)
///     idempotencyKey: chave do lote
///       '<morador_id>:<origem>:<yyyyMMddHHmm>' (minuto UTC)
///     protocoloIds: ids (uuid) das encomendas do lote
///     moradorId, condominioId: uuid
///     origem: 'auto' | 'manual'
///   resposta: {ok: true, messageId} ou {ok: false, error}
///     (a função devolve HTTP 200 com ok:false quando a Evolution
///     recusa; erro de rede/HTTP vira exceção no invoke — os dois
///     caminhos são tratados como falha aqui).
///
/// SEMÂNTICA DE "ENVIADO": "enviado" significa "aceito pela
/// Evolution" (HTTP 200 + key.id da mensagem). NÃO é entrega nem
/// leitura no celular do morador — a prova real só virá com o
/// webhook da Evolution (passo da VPS, fora deste lote). Sem
/// webhook, um 200 sem key.id é tratado como FALHA.
///
/// IDEMPOTÊNCIA (a trava que impede duplicata entre dois celulares
/// de porteiros): a linha `enviando` é inserida em envios_whatsapp
/// ANTES de chamar a função, com idempotency_key por pacote
/// ('<protocolo_id>:<origem>:<yyyyMMddHHmm>'); conflito único ou
/// pré-checagem positiva aborta o disparo. `last_notified_at` só é
/// atualizado no sucesso confirmado.
///
/// COOLDOWN: 60s por morador ([cooldown]). A memória ([_lastSentAtByResident])
/// cobre o toque repetido no mesmo celular; `envios_whatsapp.enviado_em`
/// cobre outro celular e o app recém-aberto (consultado em [send]
/// quando a memória não barra). Uma tentativa que FALHOU não inicia
/// cooldown — o reenvio é imediato (a trava do minuto da 022 ainda
/// vale para o mesmo pacote no mesmo minuto).
///
/// CONFIGURAÇÃO (tabela global `configuracoes`, chaves
/// `evolution_url` e `evolution_instance`, lidas no padrão do
/// WhatsAppConfigRepository): sem as duas, [getConfig] devolve null
/// e o chamador usa o fluxo manual — ausência de config NÃO é erro.
/// O WhatsApp hoje é global, não por condomínio; multi-condomínio
/// exigirá migração para `configuracoes_condominio` (uma instância
/// por condomínio).
///
/// UTC: todo instante gravado ou comparado aqui é UTC
/// ([AppDateTime.nowUtc]) — o bug de +3h já mordeu este app.
class EvolutionNotifier {
  /// Nome da Edge Function (hardcoded: o app não precisa de config
  /// para achá-la — só as chaves evolution_* em `configuracoes`).
  static const functionName = 'enviar-whatsapp';

  /// Cooldown do reenvio por morador (item 5).
  static const cooldown = Duration(seconds: 60);

  /// Último envio confirmado por morador (UTC), em memória.
  static final Map<String, DateTime> _lastSentAtByResident = {};

  /// Config da Evolution, ou null quando não configurada (fallback
  /// manual). A base URL volta sem a barra final.
  static Future<EvolutionConfig?> getConfig() async {
    final settings = await SupabaseService().getEvolutionSettings();
    final baseUrl = (settings['evolution_url'] ?? '').trim();
    final instance = (settings['evolution_instance'] ?? '').trim();
    if (baseUrl.isEmpty || instance.isEmpty) return null;
    return EvolutionConfig(
      baseUrl: baseUrl.endsWith('/')
          ? baseUrl.substring(0, baseUrl.length - 1)
          : baseUrl,
      instance: instance,
    );
  }

  /// Tempo restante do cooldown para o morador (só memória — é o
  /// caminho rápido da UI; a checagem completa, com o banco, vive
  /// em [send]). Null = sem cooldown.
  static Duration? cooldownRemaining(String residentId) {
    final last = _lastSentAtByResident[residentId];
    if (last == null) return null;
    final remaining = cooldown - AppDateTime.nowUtc().difference(last);
    return remaining > Duration.zero ? remaining : null;
  }

  /// "0:42" — rótulo do botão durante o cooldown.
  static String formatRemaining(Duration remaining) {
    final total = remaining.inSeconds;
    final minutes = total ~/ 60;
    final seconds = total % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  /// Monta a mensagem pronta + o número do morador (mesma
  /// construção do fluxo manual: códigos de retirada, modelo salvo
  /// em Ajustes, link secreto do morador). Usado pelo [send] e pelo
  /// ResidentNotifier — um só lugar para a mensagem não divergir.
  /// Devolve [PreparedNotification.error] quando algo impede o envio
  /// (morador sem WhatsApp ou número inválido).
  static Future<PreparedNotification> prepareMessage({
    required Resident resident,
    required List<Package> packages,
  }) async {
    final pickupCodes = <String>[];
    for (final p in packages) {
      pickupCodes.add(await DeliveryService().ensurePickupCode(p.id));
    }
    final settings = await SupabaseService().getWhatsAppSettings();
    final savedTemplate =
        settings['whatsapp_mensagem'] ?? WhatsAppMessage.defaultTemplate;
    final token = (resident.linkToken ?? '').trim();
    final link = token.isEmpty
        ? ''
        : '${WhatsAppMessage.moradorPageBaseUrl}/$token';
    final message = WhatsAppMessage.build(
      template: savedTemplate,
      resident: resident,
      packages: packages,
      pickupCodes: pickupCodes,
      moradorLink: link.isEmpty ? null : link,
    );
    final residentPhone =
        TextNormalize.normalizeWhatsapp(resident.whatsapp ?? '');
    if (residentPhone.isEmpty) {
      return const PreparedNotification._(
        error: 'Morador não possui WhatsApp cadastrado.',
      );
    }
    if (!TextNormalize.isValidWhatsapp(residentPhone)) {
      return const PreparedNotification._(
        error: 'WhatsApp do morador inválido — confira o número '
            'com DDD no cadastro do morador.',
      );
    }
    return PreparedNotification._(
      message: message,
      residentPhone: residentPhone,
    );
  }

  /// Disparo automático pós-registro (origem 'auto'): nunca lança —
  /// o registro da encomenda não pode travar por causa do aviso.
  /// O chamador dispara fire-and-forget; a falha fica visível no
  /// selo "Falha no aviso" do card (item 6) para reenvio.
  static Future<NotifyResult> notifyResidentAuto({
    required Resident resident,
    required List<Package> packages,
    required String condominioId,
  }) async {
    try {
      return await send(
        resident: resident,
        packages: packages,
        condominioId: condominioId,
        origem: NotifyOrigin.auto,
      );
    } catch (e) {
      return NotifyResult.failure('$e');
    }
  }

  /// Disparo pela Evolution (origem 'auto' ou 'manual'): um WhatsApp
  /// por morador com o lote inteiro. Nunca lança (falha vira
  /// [NotifyResult]).
  static Future<NotifyResult> send({
    required Resident resident,
    required List<Package> packages,
    required String condominioId,
    required NotifyOrigin origem,
    EvolutionConfig? config,
  }) async {
    if (packages.isEmpty) {
      return NotifyResult.failure('Nenhuma encomenda para avisar.');
    }
    // Só importa QUE há config: base URL e instância vivem na Edge
    // Function — o app nunca as usa diretamente.
    if (config == null && await getConfig() == null) {
      return NotifyResult.notConfigured();
    }

    late final PreparedNotification prepared;
    try {
      prepared = await prepareMessage(resident: resident, packages: packages);
    } catch (e) {
      return NotifyResult.failure('Não foi possível montar a mensagem: $e');
    }
    if (!prepared.isOk) return NotifyResult.failure(prepared.error!);

    // Cooldown (60s por morador): memória primeiro; o banco cobre
    // outro celular e o app recém-aberto.
    final memRemaining = cooldownRemaining(resident.id);
    if (memRemaining != null) return NotifyResult.cooldown(memRemaining);
    final dbLast = await _lastSentAtFromDb(resident.id);
    if (dbLast != null) {
      final remaining = cooldown - AppDateTime.nowUtc().difference(dbLast);
      if (remaining > Duration.zero) return NotifyResult.cooldown(remaining);
    }

    final bucket = _minuteBucket(AppDateTime.nowUtc());
    final batchKey = '${resident.id}:${origem.name}:$bucket';
    final keys = <String, String>{
      for (final p in packages) p.id: '${p.id}:${origem.name}:$bucket',
    };

    // Pré-checagem de duplicata (a trava real é o UNIQUE da 022;
    // isto evita inserir linhas órfãs 'enviando' no caso comum).
    // Falha na pré-checagem não bloqueia: o UNIQUE continua
    // valendo no insert abaixo.
    try {
      final existing = await Supabase.instance.client
          .from(SupabaseConfig.enviosTable)
          .select('idempotency_key')
          .inFilter('idempotency_key', keys.values.toList());
      if ((existing as List).isNotEmpty) return NotifyResult.duplicate();
    } catch (_) {
      // Segue para o insert — o UNIQUE decide.
    }

    // Linha 'enviando' ANTES de chamar a Evolution (022). O insert
    // em lote é uma só instrução: se falhar, nada foi inserido.
    List<String> envioIds;
    try {
      final inserted = await Supabase.instance.client
          .from(SupabaseConfig.enviosTable)
          .insert([
            for (final p in packages)
              {
                'protocolo_id': p.id,
                'morador_id': resident.id,
                'condominio_id': condominioId,
                'origem': origem.name,
                'idempotency_key': keys[p.id],
                'status': 'enviando',
              },
          ])
          .select('id');
      envioIds = (inserted as List)
          .map((r) => (r['id'] ?? '').toString())
          .where((s) => s.isNotEmpty)
          .toList();
    } catch (e) {
      return NotifyResult.failure('Não foi possível registrar o envio: $e');
    }

    // Disparo via Edge Function (o app nunca vê a API key).
    String? messageId;
    String? error;
    try {
      final response = await Supabase.instance.client.functions.invoke(
        functionName,
        body: {
          'to': prepared.residentPhone,
          'message': prepared.message,
          'idempotencyKey': batchKey,
          'protocoloIds': packages.map((p) => p.id).toList(),
          'moradorId': resident.id,
          'condominioId': condominioId,
          'origem': origem.name,
        },
      );
      if (response.status != 200) {
        error = 'O serviço de envio respondeu HTTP ${response.status}.';
      } else {
        final data = response.data;
        if (data is Map && data['ok'] == true) {
          messageId = (data['messageId'] as Object?)?.toString();
          if (messageId == null || messageId.isEmpty) {
            // 200 sem key.id NÃO é sucesso confirmado (ver cabeçalho).
            error = 'A Evolution aceitou sem devolver o id da mensagem.';
            messageId = null;
          }
        } else {
          error = data is Map && data['error'] != null
              ? data['error'].toString()
              : 'A Evolution não confirmou o envio.';
        }
      }
    } catch (e) {
      error = 'Falha ao chamar o serviço de envio: $e';
    }

    final notifications = NotificationRepository();
    if (error == null) {
      await _updateEnvios(
        envioIds,
        {'status': 'enviado', 'evolution_message_id': messageId},
      );
      for (final p in packages) {
        try {
          await SupabaseService().recordNotification(
            packageId: p.id,
            residentId: resident.id,
            mensagem: prepared.message,
          );
          await notifications.markNotifyStatus(
            packageId: p.id,
            status: 'ok',
          );
        } catch (_) {
          // O envio foi confirmado; a gravação local é secundária
          // e não desfaz o envio.
        }
      }
      _lastSentAtByResident[resident.id] = AppDateTime.nowUtc();
      return NotifyResult.ok(messageId: messageId);
    }

    final shortError = error.length > 500 ? error.substring(0, 500) : error;
    await _updateEnvios(
      envioIds,
      {'status': 'falhou', 'erro': shortError},
    );
    for (final p in packages) {
      await notifications.markNotifyStatus(
        packageId: p.id,
        status: 'falhou',
        error: shortError,
      );
    }
    return NotifyResult.failure(error);
  }

  /// Último envio (aceito ou em andamento) do morador, pelo banco —
  /// persistência do cooldown entre celulares e reinícios do app.
  /// 'falhou' não conta: tentativa falha não inicia cooldown.
  static Future<DateTime?> _lastSentAtFromDb(String residentId) async {
    try {
      final rows = await Supabase.instance.client
          .from(SupabaseConfig.enviosTable)
          .select('enviado_em')
          .eq('morador_id', residentId)
          .inFilter('status', ['enviando', 'enviado'])
          .order('enviado_em', ascending: false)
          .limit(1);
      if ((rows as List).isEmpty) return null;
      return DateTime.tryParse((rows.first['enviado_em'] ?? '').toString())
          ?.toUtc();
    } catch (_) {
      return null;
    }
  }

  static Future<void> _updateEnvios(
    List<String> ids,
    Map<String, dynamic> values,
  ) async {
    if (ids.isEmpty) return;
    try {
      await Supabase.instance.client
          .from(SupabaseConfig.enviosTable)
          .update(values)
          .inFilter('id', ids);
    } catch (_) {
      // A linha fica no estado anterior ('enviando') até
      // reconciliação manual no banco.
    }
  }

  /// Minuto UTC compacto para a idempotency_key (yyyyMMddHHmm).
  static String _minuteBucket(DateTime utc) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${utc.year}${two(utc.month)}${two(utc.day)}'
        '${two(utc.hour)}${two(utc.minute)}';
  }
}

/// Config da Evolution lida de `configuracoes` (sem segredo: a API
/// key vive só na Edge Function).
class EvolutionConfig {
  final String baseUrl;
  final String instance;

  const EvolutionConfig({required this.baseUrl, required this.instance});
}

/// Origem do envio (coluna `origem` de envios_whatsapp).
enum NotifyOrigin { auto, manual }

/// Mensagem pronta para enviar (ou o motivo que impede o envio).
class PreparedNotification {
  final String? message;
  final String? residentPhone;
  final String? error;

  const PreparedNotification._({this.message, this.residentPhone, this.error});

  bool get isOk => error == null;
}

/// Resultado de um disparo pela Evolution.
class NotifyResult {
  final bool ok;

  /// Sem config (evolution_url/instance): o chamador usa o manual.
  final bool notConfigured;

  /// Barrado pela idempotência (já enviado neste minuto).
  final bool duplicate;

  /// Dentro do cooldown de 60s (ver [cooldownRemaining]).
  final bool inCooldown;
  final Duration? cooldownRemaining;

  /// Motivo da falha (quando [!ok] e não é um dos casos acima).
  final String? error;

  /// Id da mensagem na Evolution (só quando [ok]).
  final String? messageId;

  const NotifyResult._({
    required this.ok,
    this.notConfigured = false,
    this.duplicate = false,
    this.inCooldown = false,
    this.cooldownRemaining,
    this.error,
    this.messageId,
  });

  factory NotifyResult.ok({String? messageId}) =>
      NotifyResult._(ok: true, messageId: messageId);

  factory NotifyResult.notConfigured() =>
      const NotifyResult._(ok: false, notConfigured: true);

  factory NotifyResult.duplicate() =>
      const NotifyResult._(ok: false, duplicate: true);

  factory NotifyResult.cooldown(Duration remaining) => NotifyResult._(
        ok: false,
        inCooldown: true,
        cooldownRemaining: remaining,
      );

  factory NotifyResult.failure(String error) =>
      NotifyResult._(ok: false, error: error);
}
