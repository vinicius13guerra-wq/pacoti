import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/resident.dart';
import '../utils/app_datetime.dart';
import '../utils/sql_fallback.dart';
import 'condominium_repository.dart';
import 'supabase_common.dart';

/// Moradores (F1 — extraído de `SupabaseService`).
class ResidentRepository {
  static final ResidentRepository _instance = ResidentRepository._internal();
  factory ResidentRepository() => _instance;
  ResidentRepository._internal();

  // --- Residents (Moradores) ---
  /// P1: pré-filtro grosso no servidor (primeira palavra da busca,
  /// sem acento, em nome/sobrenome/bloco/apartamento/whatsapp) +
  /// limite de 500 — o refinamento exato (todas as palavras, sem
  /// acento) continua no cliente, com o mesmo comportamento.
  Future<List<Resident>> getResidents({
    String? searchQuery,
    int limit = 500,
  }) async {
    final condoId =
        await CondominiumRepository().ensureCurrentCondominiumId();
    var query = Supabase.instance.client
        .from(SupabaseConfig.residentsTable)
        .select(SupabaseColumns.residentColumns);
    if (condoId != null) query = query.eq('condominio_id', condoId);
    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      final firstWord = normalizeSearchText(searchQuery)
          .split(RegExp(r'\s+'))
          .firstWhere((w) => w.isNotEmpty, orElse: () => '');
      // Só caracteres seguros no ilike (o PostgREST não aceita
      // acento nem vírgula dentro do filtro .or).
      final safe = firstWord.replaceAll(RegExp(r'[^a-z0-9]'), '');
      if (safe.isNotEmpty) {
        query = query.or(
          'nome.ilike.%$safe%,sobrenome.ilike.%$safe%,'
          'bloco.ilike.%$safe%,apartamento.ilike.%$safe%,'
          'whatsapp.ilike.%$safe%',
        );
      }
    }
    final response = await query.order('nome').limit(limit);

    List<dynamic> results = response;
    if (searchQuery != null && searchQuery.isNotEmpty) {
      // "lucas guerra": cada palavra precisa aparecer em algum lugar
      // do nome completo, bloco, apartamento ou whatsapp. Antes a busca
      // exigia que a frase inteira estivesse dentro de um único campo
      // (nome OU sobrenome), então nome + sobrenome nunca achava nada.
      final words = normalizeSearchText(searchQuery)
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .toList();
      results = results.where((json) {
        final fullName = normalizeSearchText(
          '${json['nome'] ?? ''} ${json['sobrenome'] ?? ''}',
        );
        final bloco = normalizeSearchText(json['bloco'] ?? '');
        final apartamento = normalizeSearchText(json['apartamento'] ?? '');
        final whatsapp = normalizeSearchText(json['whatsapp'] ?? '');
        return words.every(
          (w) =>
              fullName.contains(w) ||
              bloco.contains(w) ||
              apartamento.contains(w) ||
              whatsapp.contains(w),
        );
      }).toList();
    }

    return results.map((json) => Resident.fromJson(json)).toList();
  }

  Future<List<Resident>> searchResidents(String query) async {
    return getResidents(searchQuery: query);
  }

  Future<Resident> createResident(Map<String, dynamic> data) async {
    final now = AppDateTime.nowUtcIso();
    data['created_at'] = now;
    data['updated_at'] = now;
    final condoId =
        await CondominiumRepository().ensureCurrentCondominiumId();
    if (condoId != null) data['condominio_id'] = condoId;

    final response = await Supabase.instance.client
        .from(SupabaseConfig.residentsTable)
        .insert(data)
        .select(SupabaseColumns.residentColumns)
        .single();

    return Resident.fromJson(response);
  }

  Future<Resident> updateResident(String id, Map<String, dynamic> data) async {
    data['updated_at'] = AppDateTime.nowUtcIso();

    final condoId =
        await CondominiumRepository().ensureCurrentCondominiumId();
    var query = Supabase.instance.client
        .from(SupabaseConfig.residentsTable)
        .update(data)
        .eq('id', id);
    if (condoId != null) query = query.eq('condominio_id', condoId);
    final response =
        await query.select(SupabaseColumns.residentColumns).single();

    return Resident.fromJson(response);
  }

  /// Item 8 (1.0.30+31): exclui o morador pela RPC delete_morador
  /// (SQL 013) — ela barra quando há encomenda pendente e mantém
  /// o histórico das entregues (desvincula, não apaga). Sem o SQL
  /// 013, cai no DELETE direto de antes: a exclusão de quem só tem
  /// entregues falha na FK e o erro real aparece na tela.
  Future<void> deleteResident(String id) async {
    await SqlFallback.runOrFallback<void>(
      operation: () async {
        await Supabase.instance.client.rpc(
          'delete_morador',
          params: {'p_morador_id': id},
        );
      },
      missingToken: 'delete_morador',
      fallback: () async {
        // SQL 013 não rodado: DELETE direto (comportamento antigo).
        final condoId =
            await CondominiumRepository().ensureCurrentCondominiumId();
        var query = Supabase.instance.client
            .from(SupabaseConfig.residentsTable)
            .delete()
            .eq('id', id);
        if (condoId != null) query = query.eq('condominio_id', condoId);
        await query;
      },
    );
  }
}
