import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/app_datetime.dart';

/// Consultas da área de administração (master e admin do condomínio).
/// Leitura/escrita direta via PostgREST (anon key), como o resto do
/// app — não há trava de RLS por papel no banco (ver README do lote
/// 1.0.14+15); as telas só mostram essas ações para quem pode usar.
class AdminService {
  static final AdminService _instance = AdminService._internal();
  factory AdminService() => _instance;
  AdminService._internal();

  /// Todos os condomínios (só o master usa).
  Future<List<Map<String, dynamic>>> getAllCondominiums() async {
    final response = await Supabase.instance.client
        .from('condominios')
        .select()
        .order('nome');
    return (response as List)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
  }

  /// Usuários (profiles) de um condomínio, com papel.
  Future<List<Map<String, dynamic>>> getProfilesByCondominium(
    String condoId,
  ) async {
    final response = await Supabase.instance.client
        .from('profiles')
        .select()
        .eq('condominio_id', condoId)
        .order('nome');
    return (response as List)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
  }

  /// Promove/rebaixa um usuário (só o master chama, pela tela).
  /// [papel] é um dos valores de UserRole ('admin_condominio' para
  /// promover o síndico, 'porteiro' para remover o admin de volta).
  Future<void> setUserRole(String userId, String papel) async {
    await Supabase.instance.client
        .from('profiles')
        .update({
          'papel': papel,
          'updated_at': AppDateTime.nowUtcIso(),
        })
        .eq('id', userId);
  }

  /// Usuários com um papel em TODOS os condomínios (só o master usa:
  /// lista de Porteiros e de Síndicos).
  Future<List<Map<String, dynamic>>> getProfilesByRole(String papel) async {
    final response = await Supabase.instance.client
        .from('profiles')
        .select()
        .eq('papel', papel)
        .order('nome');
    return (response as List)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
  }

  /// Usuários com um papel dentro de um condomínio (o síndico usa
  /// para ver os porteiros do condomínio dele).
  Future<List<Map<String, dynamic>>> getProfilesByCondominiumAndRole(
    String condoId,
    String papel,
  ) async {
    final response = await Supabase.instance.client
        .from('profiles')
        .select()
        .eq('condominio_id', condoId)
        .eq('papel', papel)
        .order('nome');
    return (response as List)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
  }
}
