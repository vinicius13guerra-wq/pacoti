import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/user_profile.dart';
import '../utils/app_datetime.dart';
import 'supabase_common.dart';

/// Perfil do usuário logado (F1 — extraído de `SupabaseService`).
class ProfileRepository {
  static final ProfileRepository _instance = ProfileRepository._internal();
  factory ProfileRepository() => _instance;
  ProfileRepository._internal();

  // --- Auth (via Supabase Auth) ---
  User? get currentUser => Supabase.instance.client.auth.currentUser;

  // --- User Profile ---
  Future<UserProfile?> getCurrentUserProfile() async {
    try {
      final user = currentUser;
      if (user == null) return null;

      final response = await Supabase.instance.client
          .from(SupabaseConfig.profilesTable)
          .select()
          .eq('id', user.id)
          .maybeSingle();

      if (response == null) {
        // S1: conta desativada não ganha perfil novo — o login
        // morreu na exclusão e não volta por aqui.
        if (await isUserBlocked(user.id)) {
          throw const BlockedAccountException();
        }
        // Auto-create profile for Supabase Auth user
        return await createUserProfile(user.id);
      }
      return UserProfile.fromJson(response);
    } on BlockedAccountException {
      rethrow;
    } catch (e) {
      return null;
    }
  }

  /// Perfil de UM usuário pelo id (Auth uid). Usado para resolver
  /// o nome do porteiro que registrou a encomenda quando o nome
  /// gravado é o e-mail sintetizado (Task 8, 1.0.36+37): o
  /// `registrado_por` é o uid, não o usuário logado. Mesma leitura
  /// de `getCurrentUserProfile`, só muda o id — e SEM o auto-create
  /// de lá (criar perfil de outro usuário com nome vazio seria
  /// errado). Devolve null quando não há perfil (ou o RLS não
  /// deixa ler) — quem chama esconde a linha em vez de mostrar
  /// o e-mail.
  Future<UserProfile?> getUserProfileById(String userId) async {
    try {
      final response = await Supabase.instance.client
          .from(SupabaseConfig.profilesTable)
          .select()
          .eq('id', userId)
          .maybeSingle();
      if (response == null) return null;
      return UserProfile.fromJson(response);
    } catch (_) {
      return null;
    }
  }

  /// Conta desativada (S1, migration 009): o Auth uid está em
  /// usuarios_bloqueados. Sem a tabela (SQL 009 não rodado ainda)
  /// devolve false — o bloqueio só passa a valer depois do SQL.
  Future<bool> isUserBlocked(String userId) async {
    try {
      final row = await Supabase.instance.client
          .from('usuarios_bloqueados')
          .select('auth_uid')
          .eq('auth_uid', userId)
          .maybeSingle();
      return row != null;
    } catch (_) {
      return false;
    }
  }

  /// Cria (upsert) a linha de perfil. É o ÚNICO "criar perfil" do
  /// app: o antigo `_createProfileForUser` privado era este mesmo
  /// upsert com `nome`/`sobrenome` vazios — os defaults eram
  /// idênticos (`?? ''` nos dois), então o auto-create de
  /// `getCurrentUserProfile` chama este método sem argumentos.
  Future<UserProfile> createUserProfile(
    String userId, {
    String? nome,
    String? sobrenome,
    SupabaseClient? client,
  }) async {
    final now = AppDateTime.nowUtcIso();
    final data = {
      'id': userId,
      'nome': nome ?? '',
      'sobrenome': sobrenome ?? '',
      'created_at': now,
      'updated_at': now,
    };

    final response = await (client ?? Supabase.instance.client)
        .from(SupabaseConfig.profilesTable)
        .upsert(data)
        .select()
        .single();

    return UserProfile.fromJson(response);
  }

  Future<UserProfile> updateUserProfile(
    String userId,
    Map<String, dynamic> data, {
    SupabaseClient? client,
  }) async {
    data['updated_at'] = AppDateTime.nowUtcIso();

    final response = await (client ?? Supabase.instance.client)
        .from(SupabaseConfig.profilesTable)
        .update(data)
        .eq('id', userId)
        .select()
        .single();

    return UserProfile.fromJson(response);
  }
}
