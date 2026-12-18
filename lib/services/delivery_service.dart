import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/delivery_proof.dart';
import '../models/package.dart';

/// Regras de segurança da entrega: código de retirada de uso único, PIN do
/// morador, autorizados, comprovantes (assinatura/foto) e contestação.
class DeliveryService {
  static final DeliveryService _instance = DeliveryService._internal();
  factory DeliveryService() => _instance;
  DeliveryService._internal();

  SupabaseClient get _client => Supabase.instance.client;

  static const _proofBucket = 'fotos-encomendas';

  // --- Código de retirada (uso único) ---

  /// Gera um código aleatório de 6 dígitos para o pacote (ex.: 482913).
  static String generatePickupCode() {
    final rnd = Random.secure();
    return List.generate(6, (_) => rnd.nextInt(10)).join();
  }

  /// Garante que o pacote tem um código de retirada; devolve o código.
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
  Future<bool> validatePickupCode(String packageId, String code) async {
    final row = await _client
        .from(SupabaseConfig.packagesTable)
        .select('codigo_retirada, codigo_retirada_usado_em')
        .eq('id', packageId)
        .maybeSingle();
    if (row == null) return false;
    if (row['codigo_retirada_usado_em'] != null) return false;
    final expected = (row['codigo_retirada'] ?? '').toString().trim();
    return expected.isNotEmpty && expected == code.trim();
  }

  // --- PIN do morador ---

  static String _hashPin(String pin) =>
      sha256.convert(utf8.encode(pin)).toString();

  Future<bool> hasPin(String residentId) async {
    final row = await _client
        .from(SupabaseConfig.residentsTable)
        .select('pin_hash')
        .eq('id', residentId)
        .maybeSingle();
    final hash = row?['pin_hash'] as String?;
    return hash != null && hash.isNotEmpty;
  }

  Future<void> savePin(String residentId, String pin) async {
    if (pin.length != 4 || int.tryParse(pin) == null) {
      throw ArgumentError('PIN deve ter 4 dígitos');
    }
    await _client
        .from(SupabaseConfig.residentsTable)
        .update({'pin_hash': _hashPin(pin)}).eq('id', residentId);
  }

  Future<bool> validatePin(String residentId, String pin) async {
    if (pin.length != 4 || int.tryParse(pin) == null) return false;
    final row = await _client
        .from(SupabaseConfig.residentsTable)
        .select('pin_hash')
        .eq('id', residentId)
        .maybeSingle();
    final hash = row?['pin_hash'] as String?;
    if (hash == null || hash.isEmpty) return false;
    return hash == _hashPin(pin);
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
  /// 'pin_assinatura', 'codigo_assinatura', 'codigo_foto_assinatura',
  /// 'excepcional'.
  Future<Package> confirmDelivery({
    required Package pkg,
    required String metodo,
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
  }) async {
    final residentId = pkg.residentId;

    // 1. Validações de segurança
    if (metodo.contains('pin')) {
      if (residentId == null) {
        throw ArgumentError(
            'Encomenda sem morador vinculado: não é possível usar PIN.');
      }
      if (pin == null || !await validatePin(residentId, pin)) {
        throw ArgumentError('PIN incorreto.');
      }
    }
    if (metodo == 'codigo_retirada' || metodo.startsWith('codigo_')) {
      if (codigoRetirada == null ||
          !await validatePickupCode(pkg.id, codigoRetirada)) {
        throw ArgumentError('Código de retirada inválido ou já utilizado.');
      }
    }
    if (metodo == 'excepcional' &&
        (observacao == null || observacao.trim().isEmpty)) {
      throw ArgumentError('Descreva a justificativa da retirada excepcional.');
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
    final now = DateTime.now().toIso8601String();
    final data = <String, dynamic>{
      'status': 'entregue',
      'data_entrega': now,
      'entregue_em': now,
      'retirada_metodo': metodo,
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
    if (metodo.contains('codigo')) {
      data['codigo_retirada_usado_em'] = now;
    }

    final updated = await _client
        .from(SupabaseConfig.packagesTable)
        .update(data)
        .eq('id', pkg.id)
        .select('*, morador:moradores(*), tipo_entrega:tipos_entrega(*)')
        .single();

    // 4. Log histórico (tabela existente)
    try {
      await _client.from('confirmacoes_entrega').insert({
        'protocolo_id': pkg.id,
        'morador_id': residentId,
        'metodo': metodo,
        'confirmado': true,
        'confirmado_em': now,
        'foto_url': fotoUrl ?? assinaturaUrl,
      });
    } catch (_) {}

    return Package.fromJson(Map<String, dynamic>.from(updated as Map));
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
      'contestada_em': DateTime.now().toIso8601String(),
      'contestacao_motivo': motivo.trim(),
    }).eq('id', packageId);
  }
}
