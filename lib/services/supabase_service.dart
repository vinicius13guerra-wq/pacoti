import 'dart:math';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/resident.dart';
import '../models/package.dart';
import '../models/user_profile.dart';
import '../models/delivery_type.dart';
import 'session_service.dart';

/// Normaliza texto para busca: minúsculas e sem acento, para
/// "João" ser achado por "joao" e vice-versa.
String _normalize(dynamic value) {
  const accents = 'áàâãäéèêëíìîïóòôõöúùûüçñÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇÑ';
  const plain = 'aaaaaeeeeiiiiooooouuuucnAAAAAEEEEIIIIOOOOOUUUUCN';
  var s = value.toString().toLowerCase();
  for (var i = 0; i < accents.length; i++) {
    s = s.replaceAll(accents[i], plain[i]);
  }
  return s;
}

/// Exceção de conta desativada (S1, migration 009): o usuário foi
/// excluído (ou o condomínio dele) e o Auth uid está em
/// usuarios_bloqueados. O login/splash deve deslogar e mostrar a
/// mensagem, sem recriar o perfil.
class BlockedAccountException implements Exception {
  const BlockedAccountException();

  @override
  String toString() =>
      'Esta conta foi desativada. Fale com o síndico ou com o '
      'administrador do condomínio.';
}

class SupabaseService {
  static final SupabaseService _instance = SupabaseService._internal();
  factory SupabaseService() => _instance;
  SupabaseService._internal();

  SupabaseClient get client => Supabase.instance.client;

  /// Colunas lidas de moradores (sem pin_hash) e de protocolos (sem
  /// codigo_retirada): o PIN e o código de retirada nunca vêm em
  /// listagens — a validação é feita no banco por RPC (C3/C4).
  static const residentColumns =
      'id, nome, sobrenome, whatsapp, bloco, apartamento, link_token, created_at, updated_at';
  static const packageColumns =
      'id, morador_id, codigo_encomenda, tipo_entrega_id, tipo_entrega_outro, '
      'foto_url, status, data_recebimento, data_entrega, observacoes, '
      'created_at, updated_at, last_notified_at, destinatario, '
      'retirante_nome, retirante_documento, retirante_tipo, '
      'retirante_autorizado_por, retirada_metodo, assinatura_url, '
      'foto_entrega_url, entregue_por, registrado_por_nome, '
      'observacao_entrega, '
      'confirmacao_pendente, contestada_em, contestacao_motivo';
  static const packageSelect =
      '$packageColumns, morador:moradores($residentColumns), '
      'tipo_entrega:tipos_entrega(nome)';

  Future<void> initialize() async {
    // Supabase is initialized in main.dart
  }

  // --- Cache de tipos de entrega (nome -> UUID) ---
  final Map<String, String> _deliveryTypeNameToId = {};
  final Map<String, String> _deliveryTypeIdToName = {};

  /// P1: tipos de entrega carregados uma vez e reutilizados (eram
  /// baixados em toda abertura de tela). Invalide com
  /// [forceRefresh] ou depois de criar um tipo novo.
  bool _typesLoaded = false;

  bool get _isReady => true;

  /// Carrega os tipos de entrega do banco e popula o cache
  Future<void> loadDeliveryTypes({bool forceRefresh = false}) async {
    if (!_isReady) return;
    if (_typesLoaded && !forceRefresh) return;
    try {
      final response = await Supabase.instance.client
          .from(SupabaseConfig.deliveryTypesTable)
          .select('id, nome')
          .order('nome');

      _deliveryTypeNameToId.clear();
      _deliveryTypeIdToName.clear();
      for (final item in response as List) {
        final id = item['id'] as String;
        final nome = item['nome'] as String;
        _deliveryTypeNameToId[nome] = id;
        _deliveryTypeIdToName[id] = nome;
      }
      _typesLoaded = true;
    } catch (e) {
      // se falhar, usa os IDs hardcoded como fallback
      _loadDefaultDeliveryTypes();
    }
  }

  void _loadDefaultDeliveryTypes() {
    _deliveryTypeNameToId.clear();
    _deliveryTypeIdToName.clear();
    // Fallback: usamos o nome como ID ate carregar do banco
    for (final type in DeliveryType.defaults) {
      _deliveryTypeNameToId[type.name] = type.id;
      _deliveryTypeIdToName[type.id] = type.name;
    }
  }

  /// Resolve o nome do tipo de entrega para UUID.
  ///
  /// Item 2 (1.0.30+31): o filtro do Rastreio digitava o nome
  /// ("correios") e a busca aqui era exata e sensível a caixa e
  /// acento — "correios" não achava "Correios", devolvia null e o
  /// filtro era silenciosamente ignorado. Agora aceita o nome como
  /// digitado (sem diferenciar maiúsculas/acentos) e também o
  /// próprio UUID, quando o filtro já traz o id.
  String? getDeliveryTypeId(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return null;
    // Já é um UUID conhecido: usa direto.
    if (_deliveryTypeIdToName.containsKey(trimmed)) return trimmed;
    final exact = _deliveryTypeNameToId[trimmed];
    if (exact != null) return exact;
    final norm = _normalize(trimmed);
    for (final entry in _deliveryTypeNameToId.entries) {
      if (_normalize(entry.key) == norm) return entry.value;
    }
    return null;
  }

  /// Resolve UUID para nome do tipo de entrega
  String? getDeliveryTypeName(String id) {
    return _deliveryTypeIdToName[id];
  }

  // --- Auth (via Supabase Auth) ---
  User? get currentUser => Supabase.instance.client.auth.currentUser;

  Stream<AuthState> get authStateChanges =>
      Supabase.instance.client.auth.onAuthStateChange;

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
        return await _createProfileForUser(user.id);
      }
      return UserProfile.fromJson(response);
    } on BlockedAccountException {
      rethrow;
    } catch (e) {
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

  Future<UserProfile> _createProfileForUser(String userId) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final data = {
      'id': userId,
      'nome': '',
      'sobrenome': '',
      'created_at': now,
      'updated_at': now,
    };

    final response = await Supabase.instance.client
        .from(SupabaseConfig.profilesTable)
        .upsert(data)
        .select()
        .single();

    return UserProfile.fromJson(response);
  }

  Future<UserProfile> createUserProfile(
    String userId, {
    String? nome,
    String? sobrenome,
    SupabaseClient? client,
  }) async {
    final now = DateTime.now().toUtc().toIso8601String();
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
    data['updated_at'] = DateTime.now().toUtc().toIso8601String();

    final response = await (client ?? Supabase.instance.client)
        .from(SupabaseConfig.profilesTable)
        .update(data)
        .eq('id', userId)
        .select()
        .single();

    return UserProfile.fromJson(response);
  }

  // --- Condomínios (multi-tenant) ---
  //
  // Cada condomínio só enxerga os seus moradores e encomendas. O
  // isolamento é feito nas queries do app (filtro por condominio_id);
  // o RLS não foi alterado. O condomínio do usuário logado fica em
  // cache por usuário (trocou de conta, recarrega). Antes da migration
  // 001_condominios.sql rodar, ou sem condomínio no perfil, o filtro
  // não é aplicado (comportamento legado).

  String? _cachedCondoId;
  String? _cachedCondoUid;
  bool _condoLoaded = false;

  /// Condomínio do usuário logado (null = sem condomínio). Carrega o
  /// perfil uma vez e guarda em cache.
  Future<String?> ensureCurrentCondominiumId() async {
    final uid = currentUser?.id;
    if (uid == null) return null;
    if (_condoLoaded && _cachedCondoUid == uid) return _cachedCondoId;
    final profile = await getCurrentUserProfile();
    _cachedCondoId = profile?.condominioId;
    _cachedCondoUid = uid;
    _condoLoaded = true;
    return _cachedCondoId;
  }

  /// Limpa o cache do condomínio (usar ao sair da conta).
  void clearCondominiumCache() {
    _cachedCondoId = null;
    _cachedCondoUid = null;
    _condoLoaded = false;
    _condoSettingsCache = null;
  }

  // --- Configurações por condomínio (item 6, SQL 012) ---
  //
  // Tabela configuracoes_condominio (uma linha por condomínio):
  // pin_fixo_habilitado (o PIN de 4 dígitos do morador vale no
  // condomínio) e logout_horas (tempo do turno do porteiro).
  // Fail-open com os defaults atuais (PIN ligado, 12h) quando a
  // tabela ainda não existe (SQL 012 não rodado) ou sem condomínio:
  // sem o SQL, o app mantém o comportamento de hoje.

  ({bool pinEnabled, int logoutHours, int shiftStartMinutes, bool hasShiftAnchor})?
  _condoSettingsCache;

  /// Configurações do condomínio atual, com cache em memória.
  /// [forceRefresh] recarrega do banco (usar depois de salvar).
  ///
  /// Item 9 (1.0.31+32): lê também turno_inicio_min (SQL 016) —
  /// a âncora do turno em minutos desde meia-noite (default 07:00
  /// = 420). [hasShiftAnchor] é false quando a coluna não existe
  /// (016 não rodado): aí a sessão usa o comportamento atual
  /// (intervalo em horas a partir do login). Se só a 016 faltar,
  /// o segundo select preserva pin/logout da 012 em vez de cair
  /// nos defaults.
  Future<({bool pinEnabled, int logoutHours, int shiftStartMinutes, bool hasShiftAnchor})>
  getCondoSettings({
    bool forceRefresh = false,
  }) async {
    if (_condoSettingsCache != null && !forceRefresh) {
      return _condoSettingsCache!;
    }
    const defaults = (
      pinEnabled: true,
      logoutHours: 12,
      shiftStartMinutes: SessionService.defaultShiftStartMinutes,
      hasShiftAnchor: false,
    );
    try {
      final condoId = await ensureCurrentCondominiumId();
      if (condoId == null) return _condoSettingsCache = defaults;
      try {
        final row = await Supabase.instance.client
            .from('configuracoes_condominio')
            .select('pin_fixo_habilitado, logout_horas, turno_inicio_min')
            .eq('condominio_id', condoId)
            .maybeSingle();
        if (row == null) return _condoSettingsCache = defaults;
        final settings = (
          pinEnabled: (row['pin_fixo_habilitado'] as bool?) ?? true,
          logoutHours: (row['logout_horas'] as num?)?.toInt() ?? 12,
          shiftStartMinutes:
              (row['turno_inicio_min'] as num?)?.toInt() ??
                  SessionService.defaultShiftStartMinutes,
          hasShiftAnchor: true,
        );
        return _condoSettingsCache = settings;
      } on PostgrestException catch (e) {
        // SQL 016 não rodado: a coluna não existe no schema cache.
        if (!e.message.contains('turno_inicio_min')) rethrow;
        final row = await Supabase.instance.client
            .from('configuracoes_condominio')
            .select('pin_fixo_habilitado, logout_horas')
            .eq('condominio_id', condoId)
            .maybeSingle();
        if (row == null) return _condoSettingsCache = defaults;
        final settings = (
          pinEnabled: (row['pin_fixo_habilitado'] as bool?) ?? true,
          logoutHours: (row['logout_horas'] as num?)?.toInt() ?? 12,
          shiftStartMinutes: SessionService.defaultShiftStartMinutes,
          hasShiftAnchor: false,
        );
        return _condoSettingsCache = settings;
      }
    } catch (_) {
      return _condoSettingsCache = defaults;
    }
  }

  /// O PIN fixo do morador está habilitado neste condomínio?
  Future<bool> isPinEnabled() async =>
      (await getCondoSettings()).pinEnabled;

  /// Salva as configurações do condomínio atual (só admin/síndico:
  /// o RLS da 012 barra os demais). Atualiza o cache em memória.
  ///
  /// Item 9 (1.0.31+32): grava também turno_inicio_min (SQL 016).
  /// Sem a 016, o upsert com a coluna nova falha (PGRST204) e o
  /// segundo upsert salva só pin/logout, como antes — o salvar não
  /// quebra por falta do SQL novo.
  Future<void> saveCondoSettings({
    required bool pinEnabled,
    required int logoutHours,
    required int shiftStartMinutes,
  }) async {
    final condoId = await ensureCurrentCondominiumId();
    if (condoId == null) throw Exception('Sem condomínio vinculado');
    final Map<String, dynamic> data = {
      'condominio_id': condoId,
      'pin_fixo_habilitado': pinEnabled,
      'logout_horas': logoutHours,
      'turno_inicio_min': shiftStartMinutes.clamp(0, 1439),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    var savedAnchor = true;
    try {
      await Supabase.instance.client
          .from('configuracoes_condominio')
          .upsert(data, onConflict: 'condominio_id');
    } on PostgrestException catch (e) {
      if (!e.message.contains('turno_inicio_min')) rethrow;
      // SQL 016 não rodado: salva sem a coluna nova.
      savedAnchor = false;
      data.remove('turno_inicio_min');
      await Supabase.instance.client
          .from('configuracoes_condominio')
          .upsert(data, onConflict: 'condominio_id');
    }
    _condoSettingsCache = (
      pinEnabled: pinEnabled,
      logoutHours: logoutHours,
      shiftStartMinutes: shiftStartMinutes.clamp(0, 1439),
      hasShiftAnchor: savedAnchor,
    );
  }

  /// Limpa o cache das configurações (usar ao sair da conta ou
  /// depois de salvar por fora do app).
  void clearCondoSettingsCache() {
    _condoSettingsCache = null;
  }

  /// Vincula o usuário logado a um condomínio (e atualiza o cache).
  Future<void> setCurrentUserCondominium(String condoId) async {
    final user = currentUser;
    if (user == null) throw Exception('Usuário não autenticado');
    await updateUserProfile(user.id, {'condominio_id': condoId});
    _cachedCondoId = condoId;
    _cachedCondoUid = user.id;
    _condoLoaded = true;
  }

  /// Dados do condomínio atual (nome e código de convite), para exibir
  /// em Ajustes. Null quando não há condomínio.
  Future<Map<String, dynamic>?> getCurrentCondominium() async {
    final condoId = await ensureCurrentCondominiumId();
    if (condoId == null) return null;
    try {
      final row = await Supabase.instance.client
          .from('condominios')
          .select()
          .eq('id', condoId)
          .maybeSingle();
      return row == null ? null : Map<String, dynamic>.from(row as Map);
    } catch (_) {
      return null;
    }
  }

  /// Busca um condomínio pelo código de convite (sem diferenciar
  /// maiúsculas/minúsculas). Null quando não existe. A validação é
  /// feita no banco (RPC validate_invite_code): anônimo não lê mais
  /// a tabela condominios (C1). Erro claro quando o SQL 005 ainda
  /// não foi rodado.
  Future<Map<String, dynamic>?> getCondominiumByInviteCode(String code) async {
    final normalized = code.trim().toUpperCase();
    if (normalized.isEmpty) return null;
    try {
      final rows = await Supabase.instance.client.rpc(
        'validate_invite_code',
        params: {'p_codigo': normalized},
      );
      final list = rows as List;
      if (list.isEmpty) return null;
      return Map<String, dynamic>.from(list.first as Map);
    } on PostgrestException catch (e) {
      if (e.message.contains('validate_invite_code')) {
        throw Exception(
          'Falta rodar o SQL novo no Supabase (função validate_invite_code).',
        );
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Aloca o próximo código sequencial do condomínio (1, 2, 3...),
  /// único dentro do condomínio e compartilhado por porteiros e
  /// moradores. A alocação é feita pela função next_codigo no banco
  /// (UPDATE atômico com trava de linha): dois cadastros ao mesmo
  /// tempo nunca pegam o mesmo número. NÃO calcular max+1 no app.
  /// Erro claro quando a função ainda não existe (falta rodar o SQL
  /// novo da migration 002 no Supabase).
  Future<int> allocateCodigo(String condoId) async {
    try {
      final result = await Supabase.instance.client.rpc(
        'next_codigo',
        params: {'p_condo': condoId},
      );
      return (result as num).toInt();
    } catch (e) {
      if (e.toString().contains('next_codigo')) {
        throw Exception(
          'Falta rodar o SQL novo no Supabase (função next_codigo).',
        );
      }
      rethrow;
    }
  }

  /// Cria um condomínio com um código de convite aleatório de 6
  /// caracteres alfanuméricos maiúsculos (sem caracteres ambíguos como
  /// 0/O e 1/I). Em caso de colisão de código, tenta outro.
  ///
  /// Só o admin_master chama este método (a trava está nas telas que
  /// chamam: AdminScreen e CondoSetupScreen — o RLS de INSERT em
  /// condominios está aberto para anon, então não há trava no banco).
  /// Grava criado_por com o uid de quem criou (coluna criada em
  /// 22/12/2026); se ela ainda não existir no banco, tenta sem ela.
  Future<Map<String, dynamic>> createCondominium(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError('Informe o nome do condomínio');
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rnd = Random.secure();
    for (var attempt = 0; attempt < 5; attempt++) {
      final code = List.generate(
        6,
        (_) => chars[rnd.nextInt(chars.length)],
      ).join();
      try {
        final row = await Supabase.instance.client
            .from('condominios')
            .insert({
              'nome': trimmed,
              'codigo_convite': code,
              if (currentUser?.id != null) 'criado_por': currentUser!.id,
            })
            .select()
            .single();
        return Map<String, dynamic>.from(row as Map);
      } catch (_) {
        // Código repetido ou coluna criado_por ausente: se for a
        // coluna, tenta sem ela; se for o código, tenta outro.
        try {
          final row = await Supabase.instance.client
              .from('condominios')
              .insert({'nome': trimmed, 'codigo_convite': code})
              .select()
              .single();
          return Map<String, dynamic>.from(row as Map);
        } catch (_) {
          // Código repetido: tenta gerar outro.
        }
      }
    }
    throw Exception('Não foi possível criar o condomínio. Tente novamente.');
  }

  /// IDs dos pacotes que já têm ao menos um registro de notificação
  /// (tabela notificacoes, coluna protocolo_id). Usado para avisar no
  /// WhatsApp só as encomendas ainda não avisadas, sem repetição.
  /// Em caso de erro na consulta, devolve vazio (avisa todas, como
  /// antes) em vez de bloquear a notificação.
  Future<Set<String>> getNotifiedPackageIds(List<String> packageIds) async {
    if (packageIds.isEmpty) return {};
    try {
      final response = await Supabase.instance.client
          .from(SupabaseConfig.notificationsTable)
          .select('protocolo_id')
          .inFilter('protocolo_id', packageIds);
      return (response as List)
          .map((r) => (r['protocolo_id'] ?? '').toString())
          .where((s) => s.isNotEmpty)
          .toSet();
    } catch (_) {
      return {};
    }
  }

  // --- Residents (Moradores) ---
  /// P1: pré-filtro grosso no servidor (primeira palavra da busca,
  /// sem acento, em nome/sobrenome/bloco/apartamento/whatsapp) +
  /// limite de 500 — o refinamento exato (todas as palavras, sem
  /// acento) continua no cliente, com o mesmo comportamento.
  Future<List<Resident>> getResidents({
    String? searchQuery,
    int limit = 500,
  }) async {
    final condoId = await ensureCurrentCondominiumId();
    var query = Supabase.instance.client
        .from(SupabaseConfig.residentsTable)
        .select(residentColumns);
    if (condoId != null) query = query.eq('condominio_id', condoId);
    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      final firstWord = _normalize(searchQuery)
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
      final words = _normalize(searchQuery)
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .toList();
      results = results.where((json) {
        final fullName = _normalize(
          '${json['nome'] ?? ''} ${json['sobrenome'] ?? ''}',
        );
        final bloco = _normalize(json['bloco'] ?? '');
        final apartamento = _normalize(json['apartamento'] ?? '');
        final whatsapp = _normalize(json['whatsapp'] ?? '');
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
    final now = DateTime.now().toUtc().toIso8601String();
    data['created_at'] = now;
    data['updated_at'] = now;
    final condoId = await ensureCurrentCondominiumId();
    if (condoId != null) data['condominio_id'] = condoId;

    final response = await Supabase.instance.client
        .from(SupabaseConfig.residentsTable)
        .insert(data)
        .select(residentColumns)
        .single();

    return Resident.fromJson(response);
  }

  Future<Resident> updateResident(String id, Map<String, dynamic> data) async {
    data['updated_at'] = DateTime.now().toUtc().toIso8601String();

    final condoId = await ensureCurrentCondominiumId();
    var query = Supabase.instance.client
        .from(SupabaseConfig.residentsTable)
        .update(data)
        .eq('id', id);
    if (condoId != null) query = query.eq('condominio_id', condoId);
    final response = await query.select(residentColumns).single();

    return Resident.fromJson(response);
  }

  /// Item 8 (1.0.30+31): exclui o morador pela RPC delete_morador
  /// (SQL 013) — ela barra quando há encomenda pendente e mantém
  /// o histórico das entregues (desvincula, não apaga). Sem o SQL
  /// 013, cai no DELETE direto de antes: a exclusão de quem só tem
  /// entregues falha na FK e o erro real aparece na tela.
  Future<void> deleteResident(String id) async {
    try {
      await Supabase.instance.client.rpc(
        'delete_morador',
        params: {'p_morador_id': id},
      );
      return;
    } on PostgrestException catch (e) {
      if (!e.message.contains('delete_morador')) rethrow;
      // SQL 013 não rodado: DELETE direto (comportamento antigo).
    }
    final condoId = await ensureCurrentCondominiumId();
    var query = Supabase.instance.client
        .from(SupabaseConfig.residentsTable)
        .delete()
        .eq('id', id);
    if (condoId != null) query = query.eq('condominio_id', condoId);
    await query;
  }

  // --- Packages (Protocolos) ---
  /// P1: status, aviso, morador, tipo e datas são filtrados no
  /// servidor (PostgREST) — antes o app baixava o condomínio
  /// inteiro e filtrava em memória. A busca por texto, o bloco e o
  /// apartamento continuam no cliente (eles atravessam o join com
  /// moradores), sobre o conjunto já limitado.
  /// [notifyFilter]: 'avisadas' (last_notified_at não nulo) ou
  /// 'nao_avisadas' (nulo). [limit]: teto de linhas (padrão 500).
  ///
  /// Item 17 (1.0.30+31): cada situação tem o seu próprio campo de
  /// data — recebimento (data_recebimento), entrega (data_entrega)
  /// e aviso (last_notified_at). [dateFrom]/[dateTo] continuam
  /// valendo para o recebimento (compat: a Home usa dateTo para
  /// contar pendentes antigas).
  Future<List<Package>> getPackages({
    String? residentId,
    String? deliveryTypeId,
    String? searchQuery,
    String? block,
    String? apartment,
    DateTime? dateFrom,
    DateTime? dateTo,
    DateTime? receivedDateFrom,
    DateTime? receivedDateTo,
    DateTime? deliveredDateFrom,
    DateTime? deliveredDateTo,
    DateTime? notifiedDateFrom,
    DateTime? notifiedDateTo,
    String? status,
    String? notifyFilter,
    int limit = 500,
  }) async {
    // Join com moradores e tipos_entrega
    final condoId = await ensureCurrentCondominiumId();
    var query = Supabase.instance.client
        .from(SupabaseConfig.packagesTable)
        .select(packageSelect);
    if (condoId != null) query = query.eq('condominio_id', condoId);
    if (residentId != null) query = query.eq('morador_id', residentId);
    if (deliveryTypeId != null) {
      query = query.eq('tipo_entrega_id', deliveryTypeId);
    }
    if (status != null) query = query.eq('status', status);
    if (notifyFilter == 'nao_avisadas') {
      query = query.isFilter('last_notified_at', null);
    } else if (notifyFilter == 'avisadas') {
      query = query.not('last_notified_at', 'is', null);
    }
    // Item 17: cada data filtra a sua coluna. O intervalo é
    // inclusivo nos dois lados (o "até" usa o dia seguinte com
    // lt, como o filtro antigo já fazia).
    //
    // Item 10 (1.0.31+32): os limites são meia-noite LOCAL e o
    // toIso8601String() de um DateTime local NÃO traz offset —
    // o PostgREST/Postgres lia "00:00" como 00:00 UTC, ou seja
    // 21:00 do dia anterior em America/Sao_Paulo: o filtro
    // incluía 3h do dia anterior e perdia as últimas 3h do dia
    // (21:00–24:00). O .toUtc() emite o mesmo instante com 'Z',
    // então o dia filtrado é o dia local certo.
    final rFrom = receivedDateFrom ?? dateFrom;
    final rTo = receivedDateTo ?? dateTo;
    if (rFrom != null) {
      final start =
          DateTime(rFrom.year, rFrom.month, rFrom.day).toUtc();
      query = query.gte('data_recebimento', start.toIso8601String());
    }
    if (rTo != null) {
      final nextDay =
          DateTime(rTo.year, rTo.month, rTo.day + 1).toUtc();
      query = query.lt('data_recebimento', nextDay.toIso8601String());
    }
    if (deliveredDateFrom != null) {
      final start = DateTime(
        deliveredDateFrom.year,
        deliveredDateFrom.month,
        deliveredDateFrom.day,
      ).toUtc();
      query = query.gte('data_entrega', start.toIso8601String());
    }
    if (deliveredDateTo != null) {
      final nextDay = DateTime(
        deliveredDateTo.year,
        deliveredDateTo.month,
        deliveredDateTo.day + 1,
      ).toUtc();
      query = query.lt('data_entrega', nextDay.toIso8601String());
    }
    if (notifiedDateFrom != null) {
      final start = DateTime(
        notifiedDateFrom.year,
        notifiedDateFrom.month,
        notifiedDateFrom.day,
      ).toUtc();
      query = query.gte('last_notified_at', start.toIso8601String());
    }
    if (notifiedDateTo != null) {
      final nextDay = DateTime(
        notifiedDateTo.year,
        notifiedDateTo.month,
        notifiedDateTo.day + 1,
      ).toUtc();
      query = query.lt('last_notified_at', nextDay.toIso8601String());
    }
    // Item 6 (1.0.31+32): a aba Entregues é cronológica por baixa —
    // quem recebeu baixa por último aparece por último (crescente
    // por data_entrega; sem data — ex.: cancelada — vai para o fim,
    // que é o padrão do Postgres para ASC). As demais listagens
    // seguem por recebimento, mais recente primeiro, como antes.
    // O Rastreio ainda reordena no cliente para o caminho sem
    // resumo (009), onde o status filtra no cliente.
    final orderColumn =
        status == 'entregue' ? 'data_entrega' : 'data_recebimento';
    var response = await query
        .order(orderColumn, ascending: status == 'entregue')
        .limit(limit);

    List<dynamic> packages = response;

    List<Package> result = packages
        .map((json) => Package.fromJson(json))
        .toList();

    if (searchQuery != null && searchQuery.isNotEmpty) {
      final lowerQuery = searchQuery.toLowerCase();
      result = result.where((pkg) {
        final residentName = pkg.resident?.fullName.toLowerCase() ?? '';
        final pkgBlock = pkg.resident?.block.toLowerCase() ?? '';
        final apto = pkg.resident?.apartment.toLowerCase() ?? '';
        final code = pkg.packageCode?.toLowerCase() ?? '';
        return residentName.contains(lowerQuery) ||
            pkgBlock.contains(lowerQuery) ||
            apto.contains(lowerQuery) ||
            code.contains(lowerQuery);
      }).toList();
    }

    if (block != null && block.trim().isNotEmpty) {
      final lowerBlock = block.trim().toLowerCase();
      result = result.where((pkg) {
        return (pkg.resident?.block.toLowerCase() ?? '').contains(lowerBlock);
      }).toList();
    }

    if (apartment != null && apartment.trim().isNotEmpty) {
      final lowerApt = apartment.trim().toLowerCase();
      result = result.where((pkg) {
        return (pkg.resident?.apartment.toLowerCase() ?? '').contains(lowerApt);
      }).toList();
    }

    return result;
  }

  Future<List<Package>> getPackagesByResident(String residentId) async {
    return getPackages(residentId: residentId);
  }

  Future<List<Package>> getPendingPackages() async {
    final condoId = await ensureCurrentCondominiumId();
    var query = Supabase.instance.client
        .from(SupabaseConfig.packagesTable)
        .select(packageSelect);
    if (condoId != null) query = query.eq('condominio_id', condoId);
    final response = await query.order('data_recebimento', ascending: false);

    List<dynamic> packages = response;
    packages = packages.where((p) => p['status'] == 'recebido').toList();

    return packages.map((json) => Package.fromJson(json)).toList();
  }

  // --- Contagens (P1, migration 009) ---
  //
  // As telas contavam tudo no cliente, baixando o condomínio
  // inteiro. As RPCs devolvem só os números. Sem o SQL 009 rodado
  // as RPCs não existem: cada método lança e quem chama usa o
  // caminho antigo (baixar e contar no cliente).

  /// Resumo do condomínio (Home + Rastreio): matriz status x aviso
  /// + total de moradores. Chaves: total, pendentes, entregues,
  /// avisadas, nao_avisadas, pendentes_avisadas,
  /// pendentes_nao_avisadas, entregues_avisadas,
  /// entregues_nao_avisadas, moradores.
  Future<Map<String, int>> getPackageSummary() async {
    final condoId = await ensureCurrentCondominiumId();
    if (condoId == null) return {};
    final raw = await Supabase.instance.client.rpc(
      'contagem_resumo_condominio',
      params: {'p_condominio_id': condoId},
    );
    final map = raw is Map<String, dynamic>
        ? raw
        : raw is Map
            ? Map<String, dynamic>.from(raw)
            : <String, dynamic>{};
    return map.map((key, value) => MapEntry(key, (value as num).toInt()));
  }

  /// Contagem de encomendas por morador (Moradores + R3): mapa
  /// morador_id -> (total, pendentes). Sem o SQL 009, cai para o
  /// caminho antigo (baixar as encomendas e contar no cliente).
  Future<Map<String, ({int total, int pendentes})>>
  getPackageCountsByResident() async {
    final condoId = await ensureCurrentCondominiumId();
    if (condoId == null) return {};
    try {
      final rows = await Supabase.instance.client.rpc(
        'contagem_por_morador',
        params: {'p_condominio_id': condoId},
      );
      final counts = <String, ({int total, int pendentes})>{};
      for (final row in rows as List) {
        final id = row['morador_id']?.toString();
        if (id == null) continue;
        counts[id] = (
          total: (row['total'] as num).toInt(),
          pendentes: (row['pendentes'] as num).toInt(),
        );
      }
      return counts;
    } catch (_) {
      // SQL 009 não rodado: conta no cliente, como antes.
      final packages = await getPackages();
      final counts = <String, ({int total, int pendentes})>{};
      for (final pkg in packages) {
        final id = pkg.residentId;
        if (id == null) continue;
        final current = counts[id] ?? (total: 0, pendentes: 0);
        counts[id] = (
          total: current.total + 1,
          pendentes:
              current.pendentes + (pkg.status == 'recebido' ? 1 : 0),
        );
      }
      return counts;
    }
  }

  /// Total de encomendas de um morador (R3 — pré-checagem antes de
  /// excluir). Usa a contagem por morador; sem o SQL 009, cai para
  /// o caminho antigo.
  Future<int> countPackagesByResident(String residentId) async {
    final counts = await getPackageCountsByResident();
    return counts[residentId]?.total ?? 0;
  }

  /// Encomendas PENDENTES de um morador (item 8, 1.0.30+31): a nova
  /// regra de exclusão só barra quando há pendente — entregues não
  /// bloqueiam mais. Usa a mesma contagem por morador (009).
  Future<int> countPendingByResident(String residentId) async {
    final counts = await getPackageCountsByResident();
    return counts[residentId]?.pendentes ?? 0;
  }

  Future<Package> createPackage(Map<String, dynamic> data) async {
    final now = DateTime.now().toUtc().toIso8601String();
    data['created_at'] = now;
    data['updated_at'] = now;
    data['data_recebimento'] = now;
    data['status'] = 'recebido';
    final condoId = await ensureCurrentCondominiumId();
    if (condoId != null) data['condominio_id'] = condoId;

    final response = await Supabase.instance.client
        .from(SupabaseConfig.packagesTable)
        .insert(data)
        .select(packageSelect)
        .single();

    return Package.fromJson(response);
  }

  /// R2: registra um lote de encomendas numa SÓ chamada PostgREST
  /// (insert em lote — atômico: ou o lote inteiro entra, ou nada).
  /// Antes o app criava uma por uma e um erro no meio deixava o
  /// lote pela metade sem avisar. Devolve as encomendas criadas.
  Future<List<Package>> createPackages(List<Map<String, dynamic>> items) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final condoId = await ensureCurrentCondominiumId();
    for (final item in items) {
      item['created_at'] = now;
      item['updated_at'] = now;
      item['data_recebimento'] = now;
      item['status'] = 'recebido';
      if (condoId != null) item['condominio_id'] = condoId;
    }

    final response = await Supabase.instance.client
        .from(SupabaseConfig.packagesTable)
        .insert(items)
        .select(packageSelect);

    return (response as List)
        .map((json) => Package.fromJson(json))
        .toList();
  }

  Future<Package> updatePackage(String id, Map<String, dynamic> data) async {
    data['updated_at'] = DateTime.now().toUtc().toIso8601String();

    final condoId = await ensureCurrentCondominiumId();
    var query = Supabase.instance.client
        .from(SupabaseConfig.packagesTable)
        .update(data)
        .eq('id', id);
    if (condoId != null) query = query.eq('condominio_id', condoId);
    final response = await query.select(packageSelect).single();

    return Package.fromJson(response);
  }

  /// S2: exclusão de protocolo pela RPC delete_protocolo (007,
  /// 010) — apaga notificações + confirmações e registra na
  /// auditoria. O DELETE direto em protocolos virou admin-only na
  /// 010; o porteiro continua excluindo no Rastreio por aqui.
  Future<void> deletePackage(String id) async {
    await Supabase.instance.client.rpc(
      'delete_protocolo',
      params: {'p_protocolo_id': id},
    );
  }

  Future<Package> markAsDelivered(String id) async {
    return updatePackage(id, {
      'status': 'entregue',
      'data_entrega': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<Package> markAsReceived(String id) async {
    return updatePackage(id, {'status': 'recebido', 'data_entrega': null});
  }

  // --- Delivery Types ---
  Future<List<Map<String, dynamic>>> getDeliveryTypes() async {
    final response = await Supabase.instance.client
        .from(SupabaseConfig.deliveryTypesTable)
        .select()
        .order('nome');

    return (response as List).cast<Map<String, dynamic>>();
  }

  /// Garante que um tipo de entrega existe no banco e retorna seu UUID.
  /// Se ja existe, retorna o UUID. Se nao existe, tenta criar ou usa 'Outro'.
  Future<String> ensureDeliveryType(String name, {Color? color}) async {
    final normalizedName = name == 'Outros' ? 'Outro' : name;

    // Tentar buscar no cache primeiro
    final cachedId =
        _deliveryTypeNameToId[normalizedName] ?? _deliveryTypeNameToId[name];
    if (cachedId != null) return cachedId;

    // Tentar buscar no banco
    await loadDeliveryTypes();
    final fromCache =
        _deliveryTypeNameToId[normalizedName] ?? _deliveryTypeNameToId[name];
    if (fromCache != null) return fromCache;

    // Tentar criar novo tipo de entrega (sem coluna 'cor', conforme schema)
    try {
      final response = await Supabase.instance.client
          .from(SupabaseConfig.deliveryTypesTable)
          .insert({'nome': normalizedName})
          .select()
          .single();

      final newId = response['id'] as String;
      _deliveryTypeNameToId[normalizedName] = newId;
      _deliveryTypeIdToName[newId] = normalizedName;
      _typesLoaded = true;
      return newId;
    } catch (_) {
      // Fallback para 'Outro' se RLS impedir insert em tipos_entrega
      final outroId = _deliveryTypeNameToId['Outro'];
      if (outroId != null) return outroId;
      rethrow;
    }
  }

  /// Registra uma notificacao no historico e atualiza last_notified_at do pacote
  Future<void> recordNotification({
    required String packageId,
    required String residentId,
    String tipo = 'whatsapp',
    bool sucesso = true,
    String? mensagem,
  }) async {
    final now = DateTime.now().toUtc().toIso8601String();
    await Supabase.instance.client
        .from(SupabaseConfig.notificationsTable)
        .insert({
          'protocolo_id': packageId,
          'morador_id': residentId,
          'tipo': tipo,
          'sucesso': sucesso,
          'mensagem': mensagem,
        });

    // Update last_notified_at on the package
    try {
      await Supabase.instance.client
          .from(SupabaseConfig.packagesTable)
          .update({'last_notified_at': now})
          .eq('id', packageId);
    } catch (_) {
      // If column doesn't exist yet, silently ignore
    }
  }

  // --- Solicitações de redefinição de senha (U1, migration 011) ---
  //
  // Sem e-mail/SMS: o porteiro pede no login e o síndico/master
  // aprova na área do admin. Sem o SQL 011 rodado, a RPC não
  // existe e solicitarRedefinicaoSenha lança uma mensagem clara.

  /// Pede a redefinição de senha (login, sem estar logado): resolve
  /// o condomínio e o usuário pelos códigos. Devolve true quando o
  /// pedido foi registrado (ou já existia um pendente).
  Future<bool> solicitarRedefinicaoSenha({
    required String condoCode,
    required int codigo,
  }) async {
    try {
      final raw = await Supabase.instance.client.rpc(
        'solicitar_redefinicao_senha',
        params: {'p_codigo_condominio': condoCode, 'p_codigo': codigo},
      );
      final map = raw is Map<String, dynamic>
          ? raw
          : raw is Map
              ? Map<String, dynamic>.from(raw)
              : <String, dynamic>{};
      return map['ok'] == true;
    } on PostgrestException catch (e) {
      if (e.message.contains('solicitar_redefinicao_senha')) {
        throw Exception(
          'Falta rodar o SQL novo no Supabase (função solicitar_redefinicao_senha).',
        );
      }
      throw Exception(e.message);
    }
  }

  /// Pedidos de redefinição pendentes. O RLS (011) já restringe:
  /// o síndico vê só o condomínio dele, o master vê todos.
  Future<List<Map<String, dynamic>>> listPasswordRequests() async {
    try {
      final response = await Supabase.instance.client
          .from('solicitacoes_senha')
          .select()
          .eq('status', 'pendente')
          .order('created_at');
      return (response as List)
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList();
    } catch (_) {
      // SQL 011 não rodado: sem pedidos.
      return [];
    }
  }

  /// Resolve um pedido (aprovar ou recusar). A auditoria da
  /// decisão é registrada por quem chama (AdminScreen).
  Future<void> resolvePasswordRequest({
    required String requestId,
    required bool approved,
  }) async {
    final profile = await getCurrentUserProfile();
    await Supabase.instance.client
        .from('solicitacoes_senha')
        .update({
          'status': approved ? 'aprovada' : 'recusada',
          'resolvido_por': profile?.id,
          'resolvido_em': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', requestId);
  }

  // --- WhatsApp Config ---
  Future<Map<String, String?>> getWhatsAppSettings() async {
    try {
      final response = await Supabase.instance.client
          .from('configuracoes')
          .select('chave, valor')
          .inFilter('chave', ['whatsapp_portaria', 'whatsapp_mensagem']);
      final Map<String, String?> settings = {};
      for (final item in response as List) {
        settings[item['chave'] as String] = item['valor'] as String?;
      }
      return settings;
    } catch (e) {
      return {};
    }
  }

  Future<void> saveWhatsAppSettings({
    required String phone,
    required String message,
  }) async {
    await Supabase.instance.client.from('configuracoes').upsert([
      {'chave': 'whatsapp_portaria', 'valor': phone},
      {'chave': 'whatsapp_mensagem', 'valor': message},
    ], onConflict: 'chave');
  }

}
