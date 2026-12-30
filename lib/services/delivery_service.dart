import 'dart:math';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/delivery_method.dart';
import '../models/delivery_proof.dart';
import '../models/package.dart';
import '../utils/app_datetime.dart';
import '../utils/sql_fallback.dart';
import 'supabase_service.dart';

/// O que fazer com o código de retirada na confirmação. Um só
/// parâmetro no lugar dos dois booleanos (`codigoJaValidado`,
/// `marcarCodigoUsado`), que só faziam sentido juntos: na entrega
/// única o código é validado e o uso é marcado; no lote o código já
/// foi validado uma vez contra o lote, e só a encomenda dona do
/// código marca o uso.
enum CodeUse {
  /// Entrega única: valida o código e marca o uso.
  validateAndMark,

  /// Lote, encomenda que NÃO é dona do código: já validado, não marca.
  validated,

  /// Lote, encomenda dona do código: já validado, marca o uso.
  validatedAndMark;

  bool get skipValidation => this != validateAndMark;
  bool get markUsed => this != validated;
}

/// Uma encomenda do lote que não pôde ser entregue, com o erro que
/// parou aquela encomenda. As demais continuam no `delivered` do
/// mesmo resultado.
class BatchDeliveryFailure {
  final Package package;
  final Object error;

  const BatchDeliveryFailure({required this.package, required this.error});
}

/// Resultado da retirada em lote: as encomendas entregues e as que
/// falharam, por encomenda. `failed` vazio = lote inteiro entregue.
/// Sem transação: uma queda de rede no meio do lote entrega parte
/// dele — o parcial fica explícito aqui, em vez de se perder numa
/// exceção (antes, o `confirmDelivery` que estourava descartava a
/// lista das já entregues).
class BatchDeliveryResult {
  final List<Package> delivered;
  final List<BatchDeliveryFailure> failed;

  const BatchDeliveryResult({required this.delivered, required this.failed});

  bool get allDelivered => failed.isEmpty;
  bool get anyDelivered => delivered.isNotEmpty;
}

/// Regras de segurança da entrega: código de retirada de uso único, PIN do
/// morador, autorizados, comprovantes (assinatura/foto) e contestação.
class DeliveryService {
  static final DeliveryService _instance = DeliveryService._internal();
  factory DeliveryService() => _instance;
  DeliveryService._internal();

  SupabaseClient get _client => Supabase.instance.client;

  static const _proofBucket = 'fotos-encomendas';

  // --- Código de retirada (uso único) ---

  /// Gera um código aleatório de 4 dígitos para o pacote (ex.: 4829).
  /// Task 13 (1.0.36+37): era 6 dígitos — pacotes antigos com 6
  /// continuam validando (a RPC check_pickup_code compara por
  /// igualdade, sem impor tamanho).
  static String generatePickupCode() {
    final rnd = Random.secure();
    return List.generate(4, (_) => rnd.nextInt(10)).join();
  }

  /// Chama uma RPC e traduz "função não existe" para o erro claro
  /// de SQL pendente (mesmo padrão do resto do app).
  Future<dynamic> _rpc(String fn, Map<String, dynamic> params) async {
    return SqlFallback.rpc(_client, fn, params);
  }

  /// Garante que o pacote tem um código de retirada; devolve o código.
  /// Leitura de UMA linha (o RLS restringe ao condomínio do porteiro):
  /// é o que alimenta o aviso de WhatsApp quando o pacote foi
  /// registrado sem código. Listagens nunca trazem o código (C4).
  Future<String> ensurePickupCode(String packageId) async {
    final row = await _client
        .from(SupabaseConfig.packagesTable)
        .select('codigo_retirada, codigo_retirada_usado_em')
        .eq('id', packageId)
        .maybeSingle();
    final existing = row?['codigo_retirada'] as String?;
    if (existing != null && existing.isNotEmpty) return existing;
    final code = generatePickupCode();
    await _client
        .from(SupabaseConfig.packagesTable)
        .update({'codigo_retirada': code}).eq('id', packageId);
    return code;
  }

  /// Valida o código de retirada contra o pacote (uso único).
  /// A comparação acontece DENTRO do banco (RPC check_pickup_code):
  /// o código nunca volta para o app (C4).
  Future<bool> validatePickupCode(String packageId, String code) async {
    final ok = await _rpc('check_pickup_code', {
      'p_package': packageId,
      'p_code': code.trim(),
    });
    return ok == true;
  }

  /// Lê o código de retirada de UM pacote, só para exibir ao porteiro
  /// do condomínio (detalhes da encomenda / folha de entrega). A
  /// linha é restrita ao condomínio dele pelo RLS; listagens nunca
  /// trazem o código e a validação usa check_pickup_code (C4).
  Future<Map<String, dynamic>?> getPickupCode(String packageId) async {
    final row = await _client
        .from(SupabaseConfig.packagesTable)
        .select('codigo_retirada, codigo_retirada_usado_em')
        .eq('id', packageId)
        .maybeSingle();
    if (row == null) return null;
    return Map<String, dynamic>.from(row as Map);
  }

  // --- PIN do morador ---

  /// O morador tem PIN cadastrado? Só devolve sim/não — o hash nunca
  /// volta para o app (RPC has_pin, C3).
  Future<bool> hasPin(String residentId) async {
    final ok = await _rpc('has_pin', {'p_morador': residentId});
    return ok == true;
  }

  /// Grava o PIN com bcrypt + sal, dentro do banco (RPC set_pin, C3).
  Future<void> savePin(String residentId, String pin) async {
    if (pin.length != 4 || int.tryParse(pin) == null) {
      throw ArgumentError('PIN deve ter 4 dígitos');
    }
    await _rpc('set_pin', {'p_morador': residentId, 'p_pin': pin});
  }

  /// Valida o PIN dentro do banco (RPC check_pin, C3).
  Future<bool> validatePin(String residentId, String pin) async {
    if (pin.length != 4 || int.tryParse(pin) == null) return false;
    final ok = await _rpc('check_pin', {'p_morador': residentId, 'p_pin': pin});
    return ok == true;
  }

  // --- Autorizados a retirar ---

  Future<List<AuthorizedPerson>> getAuthorizedPeople(String residentId) async {
    try {
      final rows = await _client
          .from('moradores_autorizados')
          .select()
          .eq('morador_id', residentId)
          .eq('ativo', true)
          .order('nome');
      return (rows as List)
          .map((j) =>
              AuthorizedPerson.fromJson(Map<String, dynamic>.from(j as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> addAuthorizedPerson({
    required String residentId,
    required String nome,
    String? parentesco,
    String? telefone,
  }) async {
    await _client.from('moradores_autorizados').insert({
      'morador_id': residentId,
      'nome': nome.trim(),
      'parentesco': parentesco,
      'telefone': telefone,
    });
  }

  Future<void> removeAuthorizedPerson(String id) async {
    await _client.from('moradores_autorizados').delete().eq('id', id);
  }

  // --- Upload de comprovantes ---

  /// Faz upload e devolve a URL pública. Retorna null se falhar.
  Future<String?> uploadProof(
    Uint8List bytes, {
    required String packageId,
    required String kind, // 'assinatura' | 'foto' | 'etiqueta'
  }) async {
    if (bytes.isEmpty) return null;
    final path =
        'comprovantes/${packageId}_${kind}_${DateTime.now().millisecondsSinceEpoch}.png';
    try {
      await _client.storage.from(_proofBucket).uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(upsert: true),
          );
      return _client.storage.from(_proofBucket).getPublicUrl(path);
    } catch (_) {
      return null;
    }
  }

  // --- Entrega ---

  /// Registra a entrega com todos os dados de validação.
  ///
  /// [metodo] deve ser um dos: 'pin', 'codigo_retirada', 'assinatura',
  /// 'foto', 'pin_assinatura', 'codigo_assinatura',
  /// 'codigo_foto_assinatura', 'excepcional'.
  Future<Package> confirmDelivery({
    required Package pkg,
    required DeliveryMethod metodo,
    String? pin,
    String? codigoRetirada,
    String? retiranteNome,
    String? retiranteDocumento,
    String? retiranteTipo,
    String? retiranteAutorizadoPor,
    String? entreguePor,
    String? observacao,
    Uint8List? assinaturaBytes,
    Uint8List? fotoBytes,
    // Item 5 (lote): o código já foi validado contra o lote — não
    // revalida por encomenda (cada código só vale uma vez).
    // Item 5: no lote, só a encomenda dona do código marca o uso.
    CodeUse codeUse = CodeUse.validateAndMark,
    // Instante UTC da baixa, em ISO. Quando null, calcula-se um
    // agora; o lote passa UM instante compartilhado por todas as
    // encomendas (confirmBatchDelivery).
    String? deliveredAtIso,
  }) async {
    final residentId = pkg.residentId;

    // 1. Validações de segurança
    if (metodo.requiresPin) {
      if (residentId == null) {
        throw ArgumentError(
            'Encomenda sem morador vinculado: não é possível usar PIN.');
      }
      if (pin == null || !await validatePin(residentId, pin)) {
        throw ArgumentError('PIN incorreto.');
      }
    }
    if (metodo.requiresCode) {
      if (!codeUse.skipValidation &&
          (codigoRetirada == null ||
              !await validatePickupCode(pkg.id, codigoRetirada))) {
        throw ArgumentError('Código de retirada inválido ou já utilizado.');
      }
    }
    if (metodo == DeliveryMethod.excepcional &&
        (observacao == null || observacao.trim().isEmpty)) {
      throw ArgumentError('Descreva a justificativa da retirada excepcional.');
    }
    // R4 (defesa em profundidade): o método promete a prova — se
    // ela não veio, não registra a entrega como validada.
    if (metodo.requiresSignature && assinaturaBytes == null) {
      throw ArgumentError('Peça a assinatura de quem está retirando.');
    }
    if (metodo == DeliveryMethod.foto && fotoBytes == null) {
      throw ArgumentError('Tire a foto da entrega.');
    }
    if ((retiranteTipo == 'autorizado' || retiranteTipo == 'outro') &&
        (retiranteNome == null || retiranteNome.trim().isEmpty)) {
      throw ArgumentError('Informe o nome de quem retirou a encomenda.');
    }

    // 2. Uploads
    String? assinaturaUrl;
    if (assinaturaBytes != null) {
      assinaturaUrl = await uploadProof(assinaturaBytes,
          packageId: pkg.id, kind: 'assinatura');
    }
    String? fotoUrl;
    if (fotoBytes != null) {
      fotoUrl = await uploadProof(fotoBytes, packageId: pkg.id, kind: 'foto');
    }

    // 3. Atualiza o pacote
    // Item 6 (1.0.31+32): DateTime.now() é local e toIso8601String()
    // não inclui o offset — o timestamptz lia a hora local como se
    // fosse UTC e a entrega aparecia ~3h adiantada na tela. Em UTC
    // com 'Z' o banco guarda o instante real; a exibição já
    // converte com toLocal(). Cada confirmDelivery calcula o seu
    // próprio now na hora da baixa — no lote, cada pacote tem o
    // instante dele (não há um now único compartilhado).
    final now = deliveredAtIso ?? AppDateTime.nowUtcIso();
    final data = <String, dynamic>{
      'status': 'entregue',
      'data_entrega': now,
      'entregue_em': now,
      'retirada_metodo': metodo.dbValue,
      'retirante_nome': retiranteNome?.trim().isNotEmpty == true
          ? retiranteNome!.trim()
          : (pkg.resident?.fullName ?? ''),
      'retirante_documento': retiranteDocumento?.trim().isNotEmpty == true
          ? retiranteDocumento!.trim()
          : null,
      'retirante_tipo': retiranteTipo ?? 'morador',
      'retirante_autorizado_por':
          retiranteAutorizadoPor?.trim().isNotEmpty == true
              ? retiranteAutorizadoPor!.trim()
              : null,
      'entregue_por': entreguePor,
      'observacao_entrega':
          observacao?.trim().isNotEmpty == true ? observacao!.trim() : null,
      'assinatura_url': assinaturaUrl,
      'foto_entrega_url': fotoUrl,
      'confirmacao_pendente': true,
      'updated_at': now,
    };
    if (metodo.requiresCode && codeUse.markUsed) {
      data['codigo_retirada_usado_em'] = now;
    }

    final updated = await _client
        .from(SupabaseConfig.packagesTable)
        .update(data)
        .eq('id', pkg.id)
        .select(SupabaseService.packageSelect)
        .single();

    // 4. Log histórico (tabela existente)
    try {
      await _client.from('confirmacoes_entrega').insert({
        'protocolo_id': pkg.id,
        'morador_id': residentId,
        'metodo': metodo.dbValue,
        'confirmado': true,
        'confirmado_em': now,
        'foto_url': fotoUrl ?? assinaturaUrl,
      });
    } catch (_) {}

    return Package.fromJson(Map<String, dynamic>.from(updated as Map));
  }

/// E-mail sintetizado do Auth (AuthService.syntheticEmail):
/// `u<cod>@c<cond>.pacoti.app` — o domínio carrega o código do
/// condomínio no meio, então o teste antigo
/// (`.contains('@pacoti.app')`) nunca casava e o e-mail vazava
/// como nome. Sintético = termina com `.pacoti.app` (o domínio
/// inteiro do app; um e-mail real nunca termina assim).
bool isSyntheticPacotiEmail(String? value) {
  if (value == null) return false;
  return value.trim().toLowerCase().endsWith('.pacoti.app');
}

  /// Nome de quem está operando (item 11): nome do perfil, ou o
  /// e-mail do login quando o perfil não carrega. Vai para
  /// `entregue_por` em cada entrega confirmada.
  ///
  /// Item 4 (1.0.32+33): o e-mail do porteiro é SINTETIZADO
  /// (u<cod>@c<cond>.pacoti.app — AuthService.syntheticEmail) e
  /// nunca pode aparecer como nome — nem em `entregue_por` nem em
  /// `registrado_por_nome` (que também usa este método). Sem
  /// perfil, devolve null em vez do código; contas por e-mail
  /// real (síndico/master antigos) continuam com o e-mail como
  /// fallback, porque é um endereço de verdade.
  Future<String?> currentOperatorName() async {
    try {
      final profile = await SupabaseService().getCurrentUserProfile();
      final name = profile?.displayName.trim();
      if (name != null && name.isNotEmpty) return name;
    } catch (_) {}
    final email = _client.auth.currentUser?.email;
    if (email == null || isSyntheticPacotiEmail(email)) return null;
    return email;
  }

  /// Item 5 (1.0.30+31): retirada em lote — UM único código retira
  /// 2+ encomendas do MESMO morador. O código é validado contra
  /// qualquer encomenda do lote (a primeira que aceitar); o
  /// histórico continua por encomenda (um `confirmDelivery` por
  /// pacote, com o mesmo método e retirante). Só a encomenda dona
  /// do código marca `codigo_retirada_usado_em`.
  ///
  /// Código errado: ArgumentError com a mensagem amigável — a folha
  /// fica na tela, balança o campo e mostra o que fazer.
  ///
  /// Uma falha no meio do lote (rede, banco) NÃO estoura: a
  /// encomenda vai para `BatchDeliveryResult.failed` e o lote
  /// continua — o resultado devolve as entregues e as que falharam.
  Future<BatchDeliveryResult> confirmBatchDelivery({
    required List<Package> packages,
    required String codigoRetirada,
    String? retiranteNome,
    String? retiranteTipo,
    String? entreguePor,
  }) async {
    if (packages.isEmpty) {
      throw ArgumentError('Selecione ao menos uma encomenda.');
    }
    // O código vale se for o de QUALQUER encomenda do lote.
    String? matchedId;
    for (final pkg in packages) {
      if (await validatePickupCode(pkg.id, codigoRetirada)) {
        matchedId = pkg.id;
        break;
      }
    }
    if (matchedId == null) {
      throw ArgumentError(
          'Código incorreto. Confira os 4 dígitos com o morador e tente de novo.');
    }
    final delivered = <Package>[];
    final failed = <BatchDeliveryFailure>[];
    // Um único instante para o lote inteiro: todas as encomendas
    // recebem a mesma data_entrega / entregue_em / confirmado_em.
    final batchNowIso = AppDateTime.nowUtcIso();
    for (final pkg in packages) {
      try {
        delivered.add(await confirmDelivery(
          pkg: pkg,
          metodo: DeliveryMethod.codigoRetirada,
          codigoRetirada: codigoRetirada,
          retiranteNome: retiranteNome,
          retiranteTipo: retiranteTipo,
          entreguePor: entreguePor,
          codeUse: pkg.id == matchedId
              ? CodeUse.validatedAndMark
              : CodeUse.validated,
          deliveredAtIso: batchNowIso,
        ));
      } catch (e) {
        failed.add(BatchDeliveryFailure(package: pkg, error: e));
      }
    }
    return BatchDeliveryResult(delivered: delivered, failed: failed);
  }

  /// Morador confirma que recebeu (encerra a janela de 24h).
  Future<void> confirmReceipt(String packageId) async {
    await _client
        .from(SupabaseConfig.packagesTable)
        .update({'confirmacao_pendente': false, 'contestada_em': null}).eq(
            'id', packageId);
  }

  /// Morador informa que NÃO recebeu: marca contestação para apuração.
  Future<void> contestDelivery(String packageId, String motivo) async {
    await _client.from(SupabaseConfig.packagesTable).update({
      'confirmacao_pendente': false,
      // UTC com 'Z' (item 6): hora local sem offset virava UTC no
      // timestamptz e a contestação aparecia ~3h adiantada.
      'contestada_em': AppDateTime.nowUtcIso(),
      'contestacao_motivo': motivo.trim(),
    }).eq('id', packageId);
  }
}

