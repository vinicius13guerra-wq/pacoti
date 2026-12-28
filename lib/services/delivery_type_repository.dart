import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/delivery_type.dart';
import 'supabase_common.dart';

/// Tipos de entrega (F1 — extraído de `SupabaseService`). Dono do
/// cache nome <-> UUID. Os tipos são globais (não por condomínio):
/// o cache sobrevive ao logout, como antes — o `CondoContext`
/// não o limpa.
class DeliveryTypeRepository {
  static final DeliveryTypeRepository _instance =
      DeliveryTypeRepository._internal();
  factory DeliveryTypeRepository() => _instance;
  DeliveryTypeRepository._internal();

  // --- Cache de tipos de entrega (nome -> UUID) ---
  final Map<String, String> _deliveryTypeNameToId = {};
  final Map<String, String> _deliveryTypeIdToName = {};

  /// P1: tipos de entrega carregados uma vez e reutilizados (eram
  /// baixados em toda abertura de tela). Invalide com
  /// [forceRefresh] ou depois de criar um tipo novo.
  bool _typesLoaded = false;

  /// Carrega os tipos de entrega do banco e popula o cache
  Future<void> loadDeliveryTypes({bool forceRefresh = false}) async {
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
    final norm = normalizeSearchText(trimmed);
    for (final entry in _deliveryTypeNameToId.entries) {
      if (normalizeSearchText(entry.key) == norm) return entry.value;
    }
    return null;
  }

  /// Resolve UUID para nome do tipo de entrega
  String? getDeliveryTypeName(String id) {
    return _deliveryTypeIdToName[id];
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
  Future<String> ensureDeliveryType(String name) async {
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
}
