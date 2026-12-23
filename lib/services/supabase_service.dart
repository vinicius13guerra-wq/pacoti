import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/resident.dart';
import '../models/package.dart';
import '../models/user_profile.dart';
import '../models/delivery_type.dart';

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
      'foto_entrega_url, entregue_por, observacao_entrega, '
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

  bool get _isReady => true;

  /// Carrega os tipos de entrega do banco e popula o cache
  Future<void> loadDeliveryTypes() async {
    if (!_isReady) return;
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

  /// Resolve o nome do tipo de entrega para UUID
  String? getDeliveryTypeId(String name) {
    return _deliveryTypeNameToId[name];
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
        // Auto-create profile for Supabase Auth user
        return await _createProfileForUser(user.id);
      }
      return UserProfile.fromJson(response);
    } catch (e) {
      return null;
    }
  }

  Future<UserProfile> _createProfileForUser(String userId) async {
    final now = DateTime.now().toIso8601String();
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
    final now = DateTime.now().toIso8601String();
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
    data['updated_at'] = DateTime.now().toIso8601String();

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
  Future<List<Resident>> getResidents({String? searchQuery}) async {
    final condoId = await ensureCurrentCondominiumId();
    var query = Supabase.instance.client
        .from(SupabaseConfig.residentsTable)
        .select(residentColumns);
    if (condoId != null) query = query.eq('condominio_id', condoId);
    final response = await query.order('nome');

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
    final now = DateTime.now().toIso8601String();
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
    data['updated_at'] = DateTime.now().toIso8601String();

    final condoId = await ensureCurrentCondominiumId();
    var query = Supabase.instance.client
        .from(SupabaseConfig.residentsTable)
        .update(data)
        .eq('id', id);
    if (condoId != null) query = query.eq('condominio_id', condoId);
    final response = await query.select(residentColumns).single();

    return Resident.fromJson(response);
  }

  Future<void> deleteResident(String id) async {
    final condoId = await ensureCurrentCondominiumId();
    var query = Supabase.instance.client
        .from(SupabaseConfig.residentsTable)
        .delete()
        .eq('id', id);
    if (condoId != null) query = query.eq('condominio_id', condoId);
    await query;
  }

  // --- Packages (Protocolos) ---
  Future<List<Package>> getPackages({
    String? residentId,
    String? deliveryTypeId,
    String? searchQuery,
    String? block,
    String? apartment,
    DateTime? dateFrom,
    DateTime? dateTo,
  }) async {
    // Join com moradores e tipos_entrega
    final condoId = await ensureCurrentCondominiumId();
    var query = Supabase.instance.client
        .from(SupabaseConfig.packagesTable)
        .select(packageSelect);
    if (condoId != null) query = query.eq('condominio_id', condoId);
    var response = await query.order('data_recebimento', ascending: false);

    List<dynamic> packages = response;

    if (residentId != null) {
      packages = packages.where((p) => p['morador_id'] == residentId).toList();
    }

    if (deliveryTypeId != null) {
      packages = packages
          .where((p) => p['tipo_entrega_id'] == deliveryTypeId)
          .toList();
    }

    if (dateFrom != null) {
      packages = packages.where((p) {
        final dataRecebimento =
            DateTime.tryParse(p['data_recebimento']?.toString() ?? '') ??
            DateTime.now();
        return dataRecebimento.isAfter(
          dateFrom.subtract(const Duration(days: 1)),
        );
      }).toList();
    }

    if (dateTo != null) {
      final endOfDay = DateTime(
        dateTo.year,
        dateTo.month,
        dateTo.day,
        23,
        59,
        59,
      );
      packages = packages.where((p) {
        final dataRecebimento =
            DateTime.tryParse(p['data_recebimento']?.toString() ?? '') ??
            DateTime.now();
        return dataRecebimento.isBefore(endOfDay.add(const Duration(days: 1)));
      }).toList();
    }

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

  Future<Package> createPackage(Map<String, dynamic> data) async {
    final now = DateTime.now().toIso8601String();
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

  Future<Package> updatePackage(String id, Map<String, dynamic> data) async {
    data['updated_at'] = DateTime.now().toIso8601String();

    final condoId = await ensureCurrentCondominiumId();
    var query = Supabase.instance.client
        .from(SupabaseConfig.packagesTable)
        .update(data)
        .eq('id', id);
    if (condoId != null) query = query.eq('condominio_id', condoId);
    final response = await query.select(packageSelect).single();

    return Package.fromJson(response);
  }

  Future<void> deletePackage(String id) async {
    final condoId = await ensureCurrentCondominiumId();
    var query = Supabase.instance.client
        .from(SupabaseConfig.packagesTable)
        .delete()
        .eq('id', id);
    if (condoId != null) query = query.eq('condominio_id', condoId);
    await query;
  }

  Future<Package> markAsDelivered(String id) async {
    return updatePackage(id, {
      'status': 'entregue',
      'data_entrega': DateTime.now().toIso8601String(),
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
    final now = DateTime.now().toIso8601String();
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

  // --- Storage ---
  Future<String?> uploadAvatar(String filePath, String fileName) async {
    try {
      final bytes = await _getFileBytes(filePath);
      final path = '${SupabaseConfig.packagePhotosBucket}/$fileName';

      await Supabase.instance.client.storage
          .from(SupabaseConfig.packagePhotosBucket)
          .uploadBinary(
            path,
            Uint8List.fromList(bytes),
            fileOptions: const FileOptions(upsert: true),
          );

      final publicUrl = Supabase.instance.client.storage
          .from(SupabaseConfig.packagePhotosBucket)
          .getPublicUrl(path);

      return publicUrl;
    } catch (e) {
      return null;
    }
  }

  Future<void> deleteAvatar(String url) async {
    try {
      final path = _extractPathFromUrl(url, SupabaseConfig.packagePhotosBucket);
      if (path != null) {
        await Supabase.instance.client.storage
            .from(SupabaseConfig.packagePhotosBucket)
            .remove([path]);
      }
    } catch (e) {
      // ignore
    }
  }

  Future<String?> uploadPackagePhoto(String filePath, String packageId) async {
    try {
      final bytes = await _getFileBytes(filePath);
      final path =
          'packages/$packageId/${DateTime.now().millisecondsSinceEpoch}.jpg';

      await Supabase.instance.client.storage
          .from(SupabaseConfig.packagePhotosBucket)
          .uploadBinary(
            path,
            Uint8List.fromList(bytes),
            fileOptions: const FileOptions(upsert: true),
          );

      final publicUrl = Supabase.instance.client.storage
          .from(SupabaseConfig.packagePhotosBucket)
          .getPublicUrl(path);

      return publicUrl;
    } catch (e) {
      return null;
    }
  }

  Future<List<int>> _getFileBytes(String filePath) async {
    return XFile(filePath).readAsBytes();
  }

  String? _extractPathFromUrl(String url, String bucket) {
    final prefix = Supabase.instance.client.storage
        .from(bucket)
        .getPublicUrl('');
    if (url.startsWith(prefix)) {
      return url.substring(prefix.length);
    }
    return null;
  }
}
