import '../models/package.dart';
import '../models/package_status.dart';
import 'supabase_service.dart';

/// Uma só fonte de resumo (F12): a decisão "resumo disponível?
/// usa a RPC, senão conta no cliente" vivia em três lugares —
/// Home (caminho RPC + mapa legado montado à mão), Rastreio
/// (`_statusCount` / `_notifyCount` / `build()`, cada um
/// re-decidindo) e Moradores (contagem por morador).
///
/// A RPC é a mesma (`contagem_resumo_condominio`, 009, redefinida
/// na 024) e as chaves da matriz são as mesmas de `getPackageSummary`
/// — nada aqui muda a RPC nem o SQL: `total`, `pendentes`, `entregues`,
/// `avisadas`, `nao_avisadas`, `pendentes_avisadas`,
/// `pendentes_nao_avisadas`, `entregues_avisadas`,
/// `entregues_nao_avisadas`, `moradores`.
/// Item 7 (1.0.35+36, migration 024): a chave `nao_avisadas` passou
/// a contar só pendentes não avisadas (`status = 'recebido' AND
/// last_notified_at IS NULL`) — o mesmo valor de
/// `pendentes_nao_avisadas`. As chaves cruzadas (`entregues_...`)
/// não mudaram: Entregues + Não avisadas continua contando
/// entregues nunca avisadas.
///
/// [matrix] null = RPC indisponível (SQL 009 não rodado — o
/// `load()` engole o erro, como os call sites faziam antes).
/// Matriz vazia (`{}`) = RPC respondeu sem condomínio: a Home
/// trata como indisponível (caminho legado, como antes) e o
/// Rastreio trata como disponível (matriz com zeros, como antes)
/// — por isso existem os dois testes, [hasMatrix] e [isNonEmpty].
class PackageSummary {
  const PackageSummary._(this.matrix);

  /// Matriz status x aviso da RPC, ou null quando a RPC não
  /// respondeu.
  final Map<String, int>? matrix;

  /// Sentinela para "sem resumo": as contagens caem para o
  /// cálculo sobre a lista carregada, como antes.
  static const unavailable = PackageSummary._(null);

  /// A RPC respondeu (mesmo com matriz vazia).
  bool get hasMatrix => matrix != null;

  /// A RPC respondeu com números (o teste que a Home usava:
  /// mapa não vazio).
  bool get isNonEmpty => matrix != null && matrix!.isNotEmpty;

  /// Contagens da matriz, com 0 quando a chave falta.
  int get total => matrix?['total'] ?? 0;
  int get pendentes => matrix?['pendentes'] ?? 0;
  int get entregues => matrix?['entregues'] ?? 0;
  int get avisadas => matrix?['avisadas'] ?? 0;
  /// Item 7 (1.0.35+36, migration 024): "não avisadas" = só
  /// pendentes não avisadas. Sem consumidor conhecido no app além
  /// dos chips do Rastreio (que passam por statusCount/notifyCount).
  int get naoAvisadas => matrix?['nao_avisadas'] ?? 0;
  int get moradores => matrix?['moradores'] ?? 0;

  /// O ÚNICO ponto que decide RPC vs cliente para o resumo do
  /// condomínio: tenta a RPC; qualquer erro vira [unavailable].
  static Future<PackageSummary> load() async {
    try {
      return PackageSummary._(await SupabaseService().getPackageSummary());
    } catch (_) {
      return unavailable;
    }
  }

  /// Números da Home a partir da matriz (caminho RPC).
  ({int pendentes, int entregues, int moradores}) get homeCounts => (
        pendentes: pendentes,
        entregues: entregues,
        moradores: moradores,
      );

  /// Números da Home sem a RPC (caminho legado): conta sobre as
  /// listas já baixadas — o mesmo mapa que a Home montava à mão,
  /// agora como registro tipado.
  static ({int pendentes, int entregues, int moradores}) legacyHomeCounts(
    List<Package> allPackages,
    int residentsCount,
  ) {
    return (
      pendentes: allPackages.where((p) => p.status.isPending).length,
      entregues:
          allPackages.where((p) => p.status == PackageStatus.entregue).length,
      moradores: residentsCount,
    );
  }

  /// Contagem de um chip de status, cruzada com o filtro de aviso
  /// ativo. Com a matriz, lê as chaves; sem ela, conta sobre a
  /// lista carregada, como antes.
  int statusCount(
    PackageStatus? status,
    String notifyFilter,
    List<Package> packages,
  ) {
    final s = matrix;
    if (s == null) {
      // Item 7 (1.0.35+36): a exigência de pendente em
      // _matchesNotify só vale quando nenhum status foi escolhido
      // (status null); com status explícito o cruzamento
      // status × aviso continua valendo.
      final byNotify = packages
          .where((p) => _matchesNotify(p, notifyFilter, status: status))
          .toList();
      if (status == null) return byNotify.length;
      return byNotify.where((p) => p.status == status).length;
    }
    switch (notifyFilter) {
      case 'nao_avisadas':
        return switch (status) {
          null => s['nao_avisadas'] ?? 0,
          PackageStatus.recebido => s['pendentes_nao_avisadas'] ?? 0,
          PackageStatus.entregue => s['entregues_nao_avisadas'] ?? 0,
          PackageStatus.cancelado => 0,
        };
      case 'avisadas':
        return switch (status) {
          null => s['avisadas'] ?? 0,
          PackageStatus.recebido => s['pendentes_avisadas'] ?? 0,
          PackageStatus.entregue => s['entregues_avisadas'] ?? 0,
          PackageStatus.cancelado => 0,
        };
      default:
        return switch (status) {
          null => s['total'] ?? 0,
          PackageStatus.recebido => s['pendentes'] ?? 0,
          PackageStatus.entregue => s['entregues'] ?? 0,
          PackageStatus.cancelado => 0,
        };
    }
  }

  /// Contagem de um chip de aviso, cruzada com o filtro de status
  /// ativo. Com a matriz, lê as chaves; sem ela, conta sobre a
  /// lista carregada, como antes.
  int notifyCount(
    String notify,
    String statusFilter,
    List<Package> packages,
  ) {
    final s = matrix;
    if (s == null) {
      final statusValue = PackageStatus.tryFromDbValue(statusFilter);
      final byStatus = statusFilter == 'todos'
          ? packages
          : packages.where((p) => p.status == statusValue).toList();
      switch (notify) {
        case 'nao_avisadas':
          // Item 7 (1.0.35+36): espelha _matchesNotify — pendente
          // exigida só quando nenhum status foi escolhido.
          return byStatus
              .where((p) =>
                  _matchesNotify(p, notify, status: statusValue))
              .length;
        case 'avisadas':
          return byStatus.where((p) => p.lastNotifiedAt != null).length;
        default:
          return byStatus.length;
      }
    }
    switch (PackageStatus.tryFromDbValue(statusFilter)) {
      case PackageStatus.recebido:
        return switch (notify) {
          'todos' => s['pendentes'] ?? 0,
          'nao_avisadas' => s['pendentes_nao_avisadas'] ?? 0,
          'avisadas' => s['pendentes_avisadas'] ?? 0,
          _ => 0,
        };
      case PackageStatus.entregue:
        return switch (notify) {
          'todos' => s['entregues'] ?? 0,
          'nao_avisadas' => s['entregues_nao_avisadas'] ?? 0,
          'avisadas' => s['entregues_avisadas'] ?? 0,
          _ => 0,
        };
      default:
        return switch (notify) {
          'todos' => s['total'] ?? 0,
          'nao_avisadas' => s['nao_avisadas'] ?? 0,
          'avisadas' => s['avisadas'] ?? 0,
          _ => 0,
        };
    }
  }

  /// Lista já filtrada para o `build()` do Rastreio: com a matriz,
  /// status e aviso já vieram filtrados do servidor e a lista
  /// volta como está; sem ela, filtra no cliente, como antes.
  List<Package> filterPackages(
    List<Package> packages, {
    required String statusFilter,
    required String notifyFilter,
  }) {
    if (hasMatrix) return packages;
    final byStatus = statusFilter == 'todos'
        ? packages
        : packages
            .where(
              (p) => p.status == PackageStatus.tryFromDbValue(statusFilter),
            )
            .toList();
    // Item 7 (1.0.35+36): a exigência de pendente só vale com
    // statusFilter 'todos' (status null); com status explícito o
    // cruzamento status × aviso continua valendo.
    final statusValue = statusFilter == 'todos'
        ? null
        : PackageStatus.tryFromDbValue(statusFilter);
    return byStatus
        .where((p) => _matchesNotify(p, notifyFilter, status: statusValue))
        .toList();
  }

  /// Avisada = já recebeu o WhatsApp (lastNotifiedAt preenchido
  /// pelo notifier). Item 7 (1.0.35+36): "não avisadas" = pendente
  /// E não avisada quando nenhum status foi escolhido ([status]
  /// null, i.e. filtro 'todos') — entregues/canceladas nunca
  /// avisadas não têm o que fazer e ficam fora. Com um status
  /// explícito o cruzamento status × aviso continua valendo
  /// (ex.: Entregues + Não avisadas = entregues_nao_avisadas).
  static bool _matchesNotify(
    Package pkg,
    String notifyFilter, {
    PackageStatus? status,
  }) {
    switch (notifyFilter) {
      case 'nao_avisadas':
        return pkg.lastNotifiedAt == null &&
            (status != null || pkg.status.isPending);
      case 'avisadas':
        return pkg.lastNotifiedAt != null;
      default:
        return true;
    }
  }

  /// Contagem por morador (Moradores): mapa morador_id ->
  /// (total, pendentes). A decisão RPC-vs-cliente para este mapa
  /// já vive dentro de `getPackageCountsByResident` (fallback
  /// quando o SQL 009 não rodou) — aqui é só a fonte única que as
  /// telas chamam, sem re-decidir nada.
  static Future<Map<String, ({int total, int pendentes})>>
  loadCountsByResident() {
    return SupabaseService().getPackageCountsByResident();
  }

  /// Selo "N pendentes" por morador, a partir do mapa acima.
  static Map<String, int> pendingByResident(
    Map<String, ({int total, int pendentes})> counts,
  ) {
    return <String, int>{
      for (final entry in counts.entries) entry.key: entry.value.pendentes,
    };
  }
}
