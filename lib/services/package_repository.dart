import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/package.dart';
import '../models/package_filters.dart';
import '../models/package_status.dart';
import '../utils/app_datetime.dart';
import '../utils/sql_fallback.dart';
import 'condominium_repository.dart';
import 'supabase_common.dart';

/// Encomendas / protocolos e suas contagens (F1 — extraído de
/// `SupabaseService`).
class PackageRepository {
  static final PackageRepository _instance = PackageRepository._internal();
  factory PackageRepository() => _instance;
  PackageRepository._internal();

  // --- Packages (Protocolos) ---
  /// P1: status, aviso, morador, tipo e datas são filtrados no
  /// servidor (PostgREST) — antes o app baixava o condomínio
  /// inteiro e filtrava em memória. A busca por texto, o bloco e o
  /// apartamento continuam no cliente (eles atravessam o join com
  /// moradores), sobre o conjunto já limitado.
  /// [notifyFilter]: 'avisadas' (last_notified_at não nulo) ou
  /// 'nao_avisadas' (nulo + pendente — item 7, 1.0.35+36: sem status
  /// escolhido, entregues/canceladas nunca avisadas ficam fora).
  /// [limit]: teto de linhas (padrão 500).
  ///
  /// Item 17 (1.0.30+31): cada situação tem o seu próprio campo de
  /// data — recebimento (data_recebimento), entrega (data_entrega)
  /// e aviso (last_notified_at). [dateFrom]/[dateTo] continuam
  /// valendo para o recebimento (compat: a Home usa dateTo para
  /// contar pendentes antigas).
  Future<List<Package>> getPackages(
    PackageFilters filters, {
    String? residentId,
    PackageStatus? status,
    String? notifyFilter,
    int limit = 500,
  }) async {
    // Join com moradores e tipos_entrega
    final condoId =
        await CondominiumRepository().ensureCurrentCondominiumId();
    var query = Supabase.instance.client
        .from(SupabaseConfig.packagesTable)
        .select(SupabaseColumns.packageSelect);
    if (condoId != null) query = query.eq('condominio_id', condoId);
    if (residentId != null) query = query.eq('morador_id', residentId);
    final deliveryTypeId = filters.deliveryTypeId;
    if (deliveryTypeId != null) {
      query = query.eq('tipo_entrega_id', deliveryTypeId);
    }
    if (status != null) query = query.eq('status', status.dbValue);
    if (notifyFilter == 'nao_avisadas') {
      query = query.isFilter('last_notified_at', null);
      // Item 7 (1.0.35+36): "não avisadas" = pendente E não avisada.
      // Sem status escolhido, somar status = 'recebido' (o literal
      // de pendente é 'recebido', nunca 'pendente'): entregues e
      // canceladas nunca avisadas não têm o que fazer — o botão
      // Notificar só existe para pendentes. Com status explícito
      // (ex.: Entregues + Não avisadas) o eq('status', ...) acima
      // já restringe, e o cruzamento continua valendo.
      if (status == null) query = query.eq('status', 'recebido');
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
    final rFrom = filters.dateFrom;
    final rTo = filters.dateTo;
    if (rFrom != null) {
      final start = AppDateTime.dayStartUtc(rFrom);
      query = query.gte('data_recebimento', start.toIso8601String());
    }
    if (rTo != null) {
      final nextDay = AppDateTime.dayAfterUtc(rTo);
      query = query.lt('data_recebimento', nextDay.toIso8601String());
    }
    final deliveredDateFrom = filters.deliveredDateFrom;
    if (deliveredDateFrom != null) {
      final start = AppDateTime.dayStartUtc(deliveredDateFrom);
      query = query.gte('data_entrega', start.toIso8601String());
    }
    final deliveredDateTo = filters.deliveredDateTo;
    if (deliveredDateTo != null) {
      final nextDay = AppDateTime.dayAfterUtc(deliveredDateTo);
      query = query.lt('data_entrega', nextDay.toIso8601String());
    }
    final notifiedDateFrom = filters.notifiedDateFrom;
    if (notifiedDateFrom != null) {
      final start = AppDateTime.dayStartUtc(notifiedDateFrom);
      query = query.gte('last_notified_at', start.toIso8601String());
    }
    final notifiedDateTo = filters.notifiedDateTo;
    if (notifiedDateTo != null) {
      final nextDay = AppDateTime.dayAfterUtc(notifiedDateTo);
      query = query.lt('last_notified_at', nextDay.toIso8601String());
    }
    // Item 6 (1.0.31+32), invertido pelo item 2 (1.0.35+36): a aba
    // Entregues passa a ser cronológica DECRESCENTE por baixa —
    // quem recebeu baixa por último aparece primeiro. As demais
    // listagens seguem por recebimento, mais recente primeiro, como
    // antes (já eram DESC — a inversão só muda as Entregues).
    // Efeito colateral: com limit(500) o servidor passa a devolver
    // as 500 entregues mais recentes, não as mais antigas.
    // O Rastreio ainda reordena no cliente (a autoridade da ordem),
    // com o fallback deliveredAt ?? receivedAt — é ele que resolve
    // as linhas sem data_entrega, não o ORDER BY do servidor.
    final orderColumn = status == PackageStatus.entregue
        ? 'data_entrega'
        : 'data_recebimento';
    var response = await query
        .order(orderColumn, ascending: false)
        .limit(limit);

    List<dynamic> packages = response;

    List<Package> result = packages
        .map((json) => Package.fromJson(json))
        .toList();

    final searchQuery = filters.residentName;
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

    final block = filters.block;
    if (block != null && block.trim().isNotEmpty) {
      final lowerBlock = block.trim().toLowerCase();
      result = result.where((pkg) {
        return (pkg.resident?.block.toLowerCase() ?? '').contains(lowerBlock);
      }).toList();
    }

    final apartment = filters.apartment;
    if (apartment != null && apartment.trim().isNotEmpty) {
      final lowerApt = apartment.trim().toLowerCase();
      result = result.where((pkg) {
        return (pkg.resident?.apartment.toLowerCase() ?? '').contains(lowerApt);
      }).toList();
    }

    return result;
  }

  Future<List<Package>> getPackagesByResident(String residentId) async {
    return getPackages(const PackageFilters(), residentId: residentId);
  }

  /// Encomendas pendentes (status recebido), com o filtro no
  /// servidor via [getPackages] — antes baixava o condomínio
  /// inteiro e filtrava `status == 'recebido'` em memória. Mesma
  /// ordem (recebimento mais recente primeiro) e mesmo resultado;
  /// o teto de 500 linhas é o mesmo de [getPackages] (o caminho
  /// antigo não tinha teto, mas nenhum caller existe hoje).
  Future<List<Package>> getPendingPackages() async {
    return getPackages(
      const PackageFilters(),
      status: PackageStatus.recebido,
    );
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
    final condoId =
        await CondominiumRepository().ensureCurrentCondominiumId();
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
    final condoId =
        await CondominiumRepository().ensureCurrentCondominiumId();
    if (condoId == null) return {};
    final counts = await SqlFallback.runOrFallback<
        Map<String, ({int total, int pendentes})>>(
      operation: () async {
        final rows = await Supabase.instance.client.rpc(
          'contagem_por_morador',
          params: {'p_condominio_id': condoId},
        );
        final rpcCounts = <String, ({int total, int pendentes})>{};
        for (final row in rows as List) {
          final id = row['morador_id']?.toString();
          if (id == null) continue;
          rpcCounts[id] = (
            total: (row['total'] as num).toInt(),
            pendentes: (row['pendentes'] as num).toInt(),
          );
        }
        return rpcCounts;
      },
      missingToken: 'contagem_por_morador',
      fallbackOnAnyError: true,
      fallback: () async {
        // SQL 009 não rodado: conta no cliente, como antes.
        final packages = await getPackages(const PackageFilters());
        final clientCounts = <String, ({int total, int pendentes})>{};
        for (final pkg in packages) {
          final id = pkg.residentId;
          if (id == null) continue;
          final current = clientCounts[id] ?? (total: 0, pendentes: 0);
          clientCounts[id] = (
            total: current.total + 1,
            pendentes:
                current.pendentes + (pkg.status.isPending ? 1 : 0),
          );
        }
        return clientCounts;
      },
    );
    return counts;
  }

  /// Total de encomendas de um morador (R3 — pré-checagem antes de
  /// excluir). Usa a contagem por morador; sem o SQL 009, cai para
  /// o caminho antigo.
  ///
  /// Carrega o mapa inteiro para responder sobre um morador só
  /// porque não existe RPC de um morador só: `contagem_por_morador`
  /// devolve o mapa do condomínio inteiro e criar uma RPC nova é
  /// mudança de SQL, fora deste refactor. O valor devolvido é o
  /// mesmo de antes.
  Future<int> countPackagesByResident(String residentId) async {
    final counts = await getPackageCountsByResident();
    return counts[residentId]?.total ?? 0;
  }

  /// Encomendas PENDENTES de um morador (item 8, 1.0.30+31): a nova
  /// regra de exclusão só barra quando há pendente — entregues não
  /// bloqueiam mais. Usa a mesma contagem por morador (009).
  ///
  /// Mesmo motivo de [countPackagesByResident]: sem RPC de um
  /// morador só, a resposta vem do mapa inteiro.
  Future<int> countPendingByResident(String residentId) async {
    final counts = await getPackageCountsByResident();
    return counts[residentId]?.pendentes ?? 0;
  }

  Future<Package> createPackage(Map<String, dynamic> data) async {
    final now = AppDateTime.nowUtcIso();
    data['created_at'] = now;
    data['updated_at'] = now;
    data['data_recebimento'] = now;
    data['status'] = 'recebido';
    final condoId =
        await CondominiumRepository().ensureCurrentCondominiumId();
    if (condoId != null) data['condominio_id'] = condoId;

    final response = await Supabase.instance.client
        .from(SupabaseConfig.packagesTable)
        .insert(data)
        .select(SupabaseColumns.packageSelect)
        .single();

    return Package.fromJson(response);
  }

  /// R2: registra um lote de encomendas numa SÓ chamada PostgREST
  /// (insert em lote — atômico: ou o lote inteiro entra, ou nada).
  /// Antes o app criava uma por uma e um erro no meio deixava o
  /// lote pela metade sem avisar. Devolve as encomendas criadas.
  Future<List<Package>> createPackages(List<Map<String, dynamic>> items) async {
    final now = AppDateTime.nowUtcIso();
    final condoId =
        await CondominiumRepository().ensureCurrentCondominiumId();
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
        .select(SupabaseColumns.packageSelect);

    return (response as List)
        .map((json) => Package.fromJson(json))
        .toList();
  }

  Future<Package> updatePackage(String id, Map<String, dynamic> data) async {
    data['updated_at'] = AppDateTime.nowUtcIso();

    final condoId =
        await CondominiumRepository().ensureCurrentCondominiumId();
    var query = Supabase.instance.client
        .from(SupabaseConfig.packagesTable)
        .update(data)
        .eq('id', id);
    if (condoId != null) query = query.eq('condominio_id', condoId);
    final response =
        await query.select(SupabaseColumns.packageSelect).single();

    return Package.fromJson(response);
  }

  /// S2: exclusão de protocolo pela RPC delete_protocolo (007,
  /// 010) — apaga notificações + confirmações e registra na
  /// auditoria. O DELETE direto em protocolos virou admin-only na
  /// 010; a RPC virou admin-only na 015. Task 8 (1.0.38+39): a UI
  /// libera o porteiro no Rastreio por aqui, mas a RPC só libera
  /// depois da SQL 029 — até lá ela barra com 'sem permissao'.
  Future<void> deletePackage(String id) async {
    await Supabase.instance.client.rpc(
      'delete_protocolo',
      params: {'p_protocolo_id': id},
    );
  }

  Future<Package> markAsDelivered(String id) async {
    return updatePackage(id, {
      'status': 'entregue',
      'data_entrega': AppDateTime.nowUtcIso(),
    });
  }

  Future<Package> markAsReceived(String id) async {
    return updatePackage(id, {'status': 'recebido', 'data_entrega': null});
  }
}
