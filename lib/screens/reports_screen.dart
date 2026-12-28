import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_theme.dart';
import '../services/admin_service.dart';
import '../services/audit_service.dart';
import '../services/role_service.dart';
import '../services/supabase_service.dart';
import '../widgets/app_grid.dart';

/// Relatórios do Pacoti (só admin_master e admin_condominio).
///
/// Item 13 (1.0.30+31): a tela virou um hub — 8 botões, um por
/// relatório específico. Cada botão abre o conteúdo que já existia
/// (nada foi recriado):
/// - Operações -> seção "Totais" (cards de contagem)
/// - Operações com restrição -> lista de auditoria (SQL 007)
/// - Moradores -> contagem + ranking por morador
/// - Entregas realizadas -> entregues + por tipo (só entregues)
/// - Entregas pendentes -> a receber + por tipo (só pendentes)
/// - Porteiros -> "Encomendas por porteiro"
/// - Condomínios (só master) -> "Encomendas por condomínio"
/// - Tipos de entrega -> "Encomendas por tipo de entrega"
///
/// Agregação no cliente, a partir das leituras que já existem:
/// - protocolos e moradores: leitura direta via PostgREST com
///   `.eq('condominio_id', ...)` — o `Package`/`Resident` não
///   carregam `condominio_id` nem `registrado_por`, então a
///   agregação por condomínio e por porteiro precisa das colunas
///   cruas (ver o relatório do lote B). O RLS (005) restringe o
///   síndico ao próprio condomínio; o master vê todos.
/// - porteiros e condomínios: AdminService.
/// - operações com restrição: AuditService.listRecent (tabela da
///   migration 007; sem ela, a seção mostra o estado vazio).
///
/// O master vê todos os condomínios (dropdown + divisão por
/// condomínio); o síndico vê só o condomínio dele. Filtro por
/// período (7/30/90 dias ou tudo) e limite de 500 encomendas
/// carregadas (P1).
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

/// Um relatório do hub (item 13).
enum _ReportKind {
  operacoes('Operações', Icons.dashboard_rounded),
  restricao('Operações com restrição', Icons.shield_rounded),
  moradores('Moradores', Icons.people_rounded),
  entregues('Entregas realizadas', Icons.check_circle_rounded),
  pendentes('Entregas pendentes', Icons.hourglass_top_rounded),
  porteiros('Porteiros', Icons.badge_rounded),
  condominios('Condomínios', Icons.apartment_rounded),
  tipos('Tipos de entrega', Icons.local_shipping_rounded);

  const _ReportKind(this.title, this.icon);
  final String title;
  final IconData icon;
}

class _ReportsScreenState extends State<ReportsScreen> {
  bool _loading = true;
  bool _isMaster = false;
  String? _ownCondoId;

  /// Condomínios (só o master carrega a lista, para o filtro).
  List<Map<String, dynamic>> _condos = [];

  /// Filtro do master: null = todos os condomínios. Para o síndico,
  /// sempre o condomínio dele.
  String? _selectedCondoId;

  /// P1: período do relatório em dias (null = tudo). Padrão 30 dias.
  int? _periodDays = 30;

  /// Linhas cruas de protocolos (só as colunas agregadas).
  List<Map<String, dynamic>> _packages = [];

  /// Linhas cruas de moradores (só id + condomínio, para a contagem).
  List<Map<String, dynamic>> _residents = [];

  /// Porteiros (profiles com papel 'porteiro'), para a contagem e
  /// para resolver o nome de quem registrou cada encomenda.
  List<Map<String, dynamic>> _porteiros = [];

  /// id do tipo de entrega -> nome.
  Map<String, String> _typeNames = {};

  /// Operações com restrição (auditoria), mais recentes primeiro.
  List<Map<String, dynamic>> _audit = [];

  /// Item 13: relatório selecionado no hub (null = o hub).
  _ReportKind? _selected;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      if (!RoleService().isLoaded) {
        await RoleService().load();
      }
      _isMaster = RoleService().isMaster;
      _ownCondoId = RoleService().condominioId;
      // O síndico sempre vê só o condomínio dele.
      _selectedCondoId = _isMaster ? null : _ownCondoId;
      if (_isMaster) {
        _condos = await AdminService().getAllCondominiums();
      }
      await _loadData();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Não foi possível carregar os relatórios.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadData() async {
    final client = Supabase.instance.client;
    final condoFilter = _selectedCondoId;

    var pkgQuery = client.from('protocolos').select(
      'id, status, condominio_id, morador_id, tipo_entrega_id, '
      'tipo_entrega_outro, registrado_por, registrado_por_nome',
    );
    if (condoFilter != null) {
      pkgQuery = pkgQuery.eq('condominio_id', condoFilter);
    }
    // P1: filtro por período + limite — antes o relatório baixava
    // todas as encomendas do condomínio.
    //
    // Item 10 (1.0.31+32): DateTime.now() é local e o
    // toIso8601String() dele NÃO traz offset — o PostgREST lia o
    // instante como UTC, 3h adiantado em America/Sao_Paulo, e o
    // período cortava 3h a mais. O .toUtc() emite o mesmo
    // instante com 'Z'.
    if (_periodDays != null) {
      final start =
          DateTime.now().subtract(Duration(days: _periodDays!)).toUtc();
      pkgQuery = pkgQuery.gte('data_recebimento', start.toIso8601String());
    }
    final pkgRows = await pkgQuery
        .order('data_recebimento', ascending: false)
        .limit(500);

    var resQuery = client
        .from('moradores')
        .select('id, condominio_id, nome, sobrenome');
    if (condoFilter != null) {
      resQuery = resQuery.eq('condominio_id', condoFilter);
    }
    final resRows = await resQuery.limit(2000);

    List<Map<String, dynamic>> porteiros;
    if (_isMaster) {
      porteiros = condoFilter != null
          ? await AdminService().getProfilesByCondominiumAndRole(
              condoFilter,
              'porteiro',
            )
          : await AdminService().getProfilesByRole('porteiro');
    } else if (_ownCondoId != null) {
      porteiros = await AdminService().getProfilesByCondominiumAndRole(
        _ownCondoId!,
        'porteiro',
      );
    } else {
      porteiros = [];
    }

    final types = await SupabaseService().getDeliveryTypes();
    final audit = await AuditService.listRecent(
      condominioId: condoFilter,
    );

    if (!mounted) return;
    setState(() {
      _packages = (pkgRows as List)
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList();
      _residents = (resRows as List)
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList();
      _porteiros = porteiros;
      _typeNames = {
        for (final t in types) (t['id'] as String): (t['nome'] as String? ?? ''),
      };
      _audit = audit;
    });
  }

  // --- Agregações (em memória, sobre os dados carregados) ---

  int get _total => _packages.length;
  int get _delivered =>
      _packages.where((p) => p['status'] == 'entregue').length;
  int get _received =>
      _packages.where((p) => p['status'] == 'recebido').length;
  int get _cancelled =>
      _packages.where((p) => p['status'] == 'cancelado').length;

  /// Encomendas por porteiro, por quem registrou (colunas
  /// registrado_por / registrado_por_nome, gravadas no cadastro).
  /// Nome: perfil do porteiro, ou o registrado_por_nome (e-mail),
  /// ou 'Não identificado' (encomendas antigas, sem registro).
  List<MapEntry<String, int>> get _byPorter {
    final counts = <String, int>{};
    for (final p in _packages) {
      final id = p['registrado_por']?.toString();
      final key = id ?? 'sem_registro';
      counts[key] = (counts[key] ?? 0) + 1;
    }
    final entries = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return entries;
  }

  String _porterName(String key) {
    if (key == 'sem_registro') return 'Não identificado';
    for (final p in _porteiros) {
      if (p['id']?.toString() == key) {
        final nome = '${p['nome'] ?? ''} ${p['sobrenome'] ?? ''}'.trim();
        if (nome.isNotEmpty) return nome;
      }
    }
    for (final p in _packages) {
      if (p['registrado_por']?.toString() == key) {
        final nome = p['registrado_por_nome']?.toString().trim();
        if (nome != null && nome.isNotEmpty) return nome;
      }
    }
    return 'Não identificado';
  }

  /// Encomendas por tipo de entrega, opcionalmente só de um status
  /// ('entregue' / 'recebido') — item 13.
  List<MapEntry<String, int>> _byTypeFor(String? status) {
    final counts = <String, int>{};
    for (final p in _packages) {
      if (status != null && p['status'] != status) continue;
      final typeId = p['tipo_entrega_id']?.toString();
      var name = typeId != null ? (_typeNames[typeId] ?? '') : '';
      if (name.isEmpty) name = 'Sem tipo';
      if (name == 'Outro') {
        final outro = p['tipo_entrega_outro']?.toString().trim();
        if (outro != null && outro.isNotEmpty) name = outro;
      }
      counts[name] = (counts[name] ?? 0) + 1;
    }
    final entries = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return entries;
  }

  List<MapEntry<String, int>> get _byType => _byTypeFor(null);

  /// Encomendas por morador (item 13): conta as encomendas
  /// carregadas por morador_id e resolve o nome nas linhas de
  /// moradores. Moradores sem encomenda no período não aparecem.
  List<MapEntry<String, int>> get _byResident {
    final counts = <String, int>{};
    for (final p in _packages) {
      final id = p['morador_id']?.toString();
      if (id == null) continue;
      counts[id] = (counts[id] ?? 0) + 1;
    }
    final entries = counts.entries
        .map((e) => MapEntry(_residentName(e.key), e.value))
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return entries;
  }

  String _residentName(String id) {
    for (final r in _residents) {
      if (r['id']?.toString() == id) {
        final nome = '${r['nome'] ?? ''} ${r['sobrenome'] ?? ''}'.trim();
        if (nome.isNotEmpty) return nome;
      }
    }
    return 'Morador';
  }

  /// Encomendas por condomínio (só o master, com todos os condomínios).
  List<MapEntry<String, int>> get _byCondo {
    final counts = <String, int>{};
    for (final p in _packages) {
      final key = p['condominio_id']?.toString() ?? 'sem_condominio';
      counts[key] = (counts[key] ?? 0) + 1;
    }
    final entries = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return entries;
  }

  String _condoName(String key) {
    if (key == 'sem_condominio') return 'Sem condomínio';
    for (final c in _condos) {
      if (c['id']?.toString() == key) {
        return (c['nome'] as String?) ?? 'Condomínio';
      }
    }
    return 'Condomínio';
  }

  String _actionLabel(String acao) {
    return switch (acao) {
      'excluir_condominio' => 'Condomínio excluído',
      'excluir_usuario' => 'Usuário excluído',
      'excluir_porteiro' => 'Porteiro excluído',
      'excluir_protocolo' => 'Protocolo excluído',
      'redefinir_senha' => 'Senha redefinida',
      'alterar_papel' => 'Papel alterado',
      'criar_condominio' => 'Condomínio criado',
      'aprovar_solicitacao_senha' => 'Pedido de senha aprovado',
      'recusar_solicitacao_senha' => 'Pedido de senha recusado',
      _ => acao,
    };
  }

  String _formatDateTime(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(dt.day)}/${two(dt.month)}/${dt.year} '
        '${two(dt.hour)}:${two(dt.minute)}';
  }

  Future<void> _onCondoFilterChanged(String? value) async {
    setState(() {
      _selectedCondoId = value;
      _loading = true;
    });
    try {
      await _loadData();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Não foi possível carregar os relatórios.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// P1: muda o período do relatório (7/30/90 dias ou tudo) e
  /// recarrega com o filtro no servidor.
  Future<void> _onPeriodChanged(int? value) async {
    setState(() {
      _periodDays = value;
      _loading = true;
    });
    try {
      await _loadData();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Não foi possível carregar os relatórios.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        // Item 13: no detalhe, o título é o relatório e a seta
        // volta ao hub; no hub, o título é "Relatórios".
        title: Text(_selected == null ? 'Relatórios' : _selected!.title),
        leading: _selected == null
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Voltar aos relatórios',
                onPressed: () => setState(() => _selected = null),
              ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Atualizar',
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(AppGrid.margin),
                children: [
                  // Item 5 (Miller): os cards e listas já vinham numa
                  // lista única e longa sem agrupar o topo — filtros
                  // e totais agora têm seção própria, como as listas
                  // abaixo (Por porteiro / Por tipo / Operações).
                  _buildSectionTitle(scheme, Icons.tune_rounded, 'Filtros'),
                  if (_isMaster) _buildCondoFilter(scheme),
                  _buildPeriodFilter(),
                  const SizedBox(height: 8),
                  // Item 13: hub de relatórios — os filtros acima
                  // valem para qualquer relatório selecionado.
                  if (_selected == null)
                    _buildHub(scheme)
                  else
                    _buildSelectedReport(scheme),
                ],
              ),
            ),
    );
  }

  /// Item 13: o hub — um botão por relatório específico, com o
  /// número principal de cada um. "Condomínios" só para o master.
  Widget _buildHub(ColorScheme scheme) {
    final kinds = _ReportKind.values.where((k) {
      if (k == _ReportKind.condominios) return _isMaster;
      return true;
    }).toList();
    // Grid de 8 colunas: 2 botões por fileira, cada um com span 4,
    // gutter do grid (era 12).
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: AppGrid.gutter,
      crossAxisSpacing: AppGrid.gutter,
      childAspectRatio: 1.6,
      children: [
        for (final kind in kinds)
          _ReportButton(
            scheme: scheme,
            title: kind.title,
            icon: kind.icon,
            value: _hubValue(kind),
            onTap: () => setState(() => _selected = kind),
          ),
      ],
    );
  }

  int _hubValue(_ReportKind kind) {
    return switch (kind) {
      _ReportKind.operacoes => _total,
      _ReportKind.restricao => _audit.length,
      _ReportKind.moradores => _residents.length,
      _ReportKind.entregues => _delivered,
      _ReportKind.pendentes => _received,
      _ReportKind.porteiros => _porteiros.length,
      _ReportKind.condominios => _condos.length,
      _ReportKind.tipos => _byType.length,
    };
  }

  /// Item 13: o conteúdo do relatório selecionado — sempre o
  /// conteúdo que já existia na tela, sem recriar nada.
  Widget _buildSelectedReport(ColorScheme scheme) {
    switch (_selected!) {
      case _ReportKind.operacoes:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionTitle(scheme, Icons.dashboard_rounded, 'Totais'),
            _buildCountCards(scheme),
          ],
        );
      case _ReportKind.restricao:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionTitle(
              scheme,
              Icons.shield_rounded,
              'Operações com restrição',
            ),
            _buildAuditList(scheme),
          ],
        );
      case _ReportKind.moradores:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionTitle(scheme, Icons.people_rounded, 'Moradores'),
            _CountCard(
              scheme: scheme,
              label: 'Moradores',
              value: _residents.length,
              icon: Icons.people_rounded,
            ),
            const SizedBox(height: 16),
            _buildSectionTitle(
              scheme,
              Icons.inventory_2_rounded,
              'Encomendas por morador',
            ),
            _buildRankedList(
              scheme,
              _byResident,
              emptyText: 'Nenhuma encomenda registrada no período.',
            ),
          ],
        );
      case _ReportKind.entregues:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionTitle(
              scheme,
              Icons.check_circle_rounded,
              'Entregas realizadas',
            ),
            _CountCard(
              scheme: scheme,
              label: 'Entregues',
              value: _delivered,
              icon: Icons.check_circle_rounded,
            ),
            const SizedBox(height: 16),
            _buildSectionTitle(
              scheme,
              Icons.local_shipping_rounded,
              'Por tipo de entrega',
            ),
            _buildRankedList(
              scheme,
              _byTypeFor('entregue'),
              emptyText: 'Nenhuma entrega no período.',
            ),
          ],
        );
      case _ReportKind.pendentes:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionTitle(
              scheme,
              Icons.hourglass_top_rounded,
              'Entregas pendentes',
            ),
            _CountCard(
              scheme: scheme,
              label: 'A receber',
              value: _received,
              icon: Icons.hourglass_top_rounded,
            ),
            const SizedBox(height: 16),
            _buildSectionTitle(
              scheme,
              Icons.local_shipping_rounded,
              'Por tipo de entrega',
            ),
            _buildRankedList(
              scheme,
              _byTypeFor('recebido'),
              emptyText: 'Nenhuma encomenda pendente no período.',
            ),
          ],
        );
      case _ReportKind.porteiros:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionTitle(
              scheme,
              Icons.inventory_2_rounded,
              'Encomendas por porteiro',
            ),
            _buildRankedList(
              scheme,
              _byPorter.map((e) => MapEntry(_porterName(e.key), e.value)),
              emptyText: 'Nenhuma encomenda registrada.',
            ),
          ],
        );
      case _ReportKind.condominios:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionTitle(
              scheme,
              Icons.apartment_rounded,
              'Encomendas por condomínio',
            ),
            _buildRankedList(
              scheme,
              _byCondo.map(
                (e) => MapEntry(_condoName(e.key), e.value),
              ),
            ),
          ],
        );
      case _ReportKind.tipos:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionTitle(
              scheme,
              Icons.local_shipping_rounded,
              'Encomendas por tipo de entrega',
            ),
            _buildRankedList(scheme, _byType),
          ],
        );
    }
  }

  Widget _buildCondoFilter(ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: DropdownButtonFormField<String?>(
        value: _selectedCondoId,
        decoration: const InputDecoration(
          labelText: 'Condomínio',
        ),
        items: [
          const DropdownMenuItem<String?>(
            value: null,
            child: Text('Todos os condomínios'),
          ),
          for (final c in _condos)
            DropdownMenuItem<String?>(
              value: c['id'] as String?,
              child: Text((c['nome'] as String?) ?? 'Condomínio'),
            ),
        ],
        onChanged: _onCondoFilterChanged,
      ),
    );
  }

  /// P1: filtro por período (o relatório mostra no máximo as
  /// 500 encomendas mais recentes do período).
  Widget _buildPeriodFilter() {
    final scheme = Theme.of(context).colorScheme;
    const periods = <(int?, String)>[
      (7, 'Últimos 7 dias'),
      (30, 'Últimos 30 dias'),
      (90, 'Últimos 90 dias'),
      (null, 'Tudo'),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'PERÍODO',
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (days, label) in periods)
                ChoiceChip(
                  label: Text(label),
                  selected: _periodDays == days,
                  onSelected: (_) => _onPeriodChanged(days),
                  side: BorderSide(color: scheme.outline),
                  labelStyle: TextStyle(
                    color: _periodDays == days
                        ? Colors.white
                        : scheme.onSurface,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCountCards(ColorScheme scheme) {
    final cards = <Widget>[
      _CountCard(
        scheme: scheme,
        label: 'Encomendas',
        value: _total,
        icon: Icons.inventory_2_rounded,
      ),
      _CountCard(
        scheme: scheme,
        label: 'Entregues',
        value: _delivered,
        icon: Icons.check_circle_rounded,
      ),
      _CountCard(
        scheme: scheme,
        label: 'A receber',
        value: _received,
        icon: Icons.hourglass_top_rounded,
      ),
      _CountCard(
        scheme: scheme,
        label: 'Canceladas',
        value: _cancelled,
        icon: Icons.cancel_rounded,
      ),
      _CountCard(
        scheme: scheme,
        label: 'Moradores',
        value: _residents.length,
        icon: Icons.people_rounded,
      ),
      _CountCard(
        scheme: scheme,
        label: 'Porteiros',
        value: _porteiros.length,
        icon: Icons.badge_rounded,
      ),
      // Quantidade de condomínios: só o master vê.
      if (_isMaster)
        _CountCard(
          scheme: scheme,
          label: 'Condomínios',
          value: _condos.length,
          icon: Icons.apartment_rounded,
        ),
    ];
    return Wrap(
      spacing: AppGrid.gutter,
      runSpacing: AppGrid.gutter,
      children: cards,
    );
  }

  Widget _buildSectionTitle(
    ColorScheme scheme,
    IconData icon,
    String title,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(
            icon,
            color: scheme.brightness == Brightness.dark
                ? AppColors.azulOnDark
                : AppColors.azul,
            size: 20,
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: scheme.onSurface,
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildRankedList(
    ColorScheme scheme,
    Iterable<MapEntry<String, int>> entries, {
    String emptyText = 'Nenhum dado.',
  }) {
    final list = entries.toList();
    if (list.isEmpty) {
      return _buildEmptyState(scheme, emptyText);
    }
    return Card(
      margin: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < list.length; i++) ...[
            ListTile(
              leading: CircleAvatar(
                backgroundColor: scheme.brightness == Brightness.dark
                    ? scheme.primaryContainer
                    : AppColors.azulContainer,
                foregroundColor: scheme.brightness == Brightness.dark
                    ? scheme.onPrimaryContainer
                    : AppColors.azul,
                child: Text(
                  '${i + 1}',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: scheme.brightness == Brightness.dark
                            ? scheme.onPrimaryContainer
                            : AppColors.azul,
                      ),
                ),
              ),
              title: Text(list[i].key),
              trailing: Text(
                '${list[i].value}',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: scheme.onSurface,
                    ),
              ),
            ),
            if (i < list.length - 1)
              Divider(height: 1, color: scheme.outlineVariant),
          ],
        ],
      ),
    );
  }

  Widget _buildAuditList(ColorScheme scheme) {
    if (_audit.isEmpty) {
      return _buildEmptyState(
        scheme,
        'Nenhuma operação com restrição registrada.',
        subtitle:
            'A auditoria começa quando o SQL 007 (auditoria e exclusões) '
            'for rodado no Supabase — a partir daí, exclusões, '
            'redefinições de senha e mudanças de papel aparecem aqui.',
      );
    }
    return Card(
      margin: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < _audit.length; i++) ...[
            ListTile(
              leading: Icon(
                Icons.shield_rounded,
                color: scheme.brightness == Brightness.dark
                    ? AppColors.darkPending
                    : AppColors.pending,
              ),
              title: Text(_actionLabel((_audit[i]['acao'] as String?) ?? '')),
              subtitle: Text(
                [
                  if ((_audit[i]['ator_nome'] as String?)?.isNotEmpty == true)
                    _audit[i]['ator_nome'] as String,
                  _formatDateTime(_audit[i]['created_at'] as String?),
                ].where((s) => s.isNotEmpty).join(' • '),
              ),
            ),
            if (i < _audit.length - 1)
              Divider(height: 1, color: scheme.outlineVariant),
          ],
        ],
      ),
    );
  }

  Widget _buildEmptyState(
    ColorScheme scheme,
    String text, {
    String? subtitle,
  }) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline_rounded, color: scheme.onSurfaceVariant),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(text,
                      style: Theme.of(context).textTheme.bodyMedium),
                  if (subtitle != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Botão do hub de relatórios (item 13): ícone + título + o número
/// principal do relatório.
class _ReportButton extends StatelessWidget {
  const _ReportButton({
    required this.scheme,
    required this.title,
    required this.icon,
    required this.value,
    required this.onTap,
  });

  final ColorScheme scheme;
  final String title;
  final IconData icon;
  final int value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        // Concêntrico com o Card (r=16, gap 0): o splash acompanha
        // o canto do card em vez de ficar 4px para dentro (era 12).
        borderRadius:
            BorderRadius.circular(AppRadii.concentric(AppRadii.card, 0)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    icon,
                    color: scheme.brightness == Brightness.dark
                        ? AppColors.azulOnDark
                        : AppColors.azul,
                    size: 22,
                  ),
                  const Spacer(),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: scheme.onSurfaceVariant,
                    size: 20,
                  ),
                ],
              ),
              const Spacer(),
              Text(
                '$value',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
              ),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CountCard extends StatelessWidget {
  const _CountCard({
    required this.scheme,
    required this.label,
    required this.value,
    required this.icon,
  });

  final ColorScheme scheme;
  final String label;
  final int value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 160,
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                icon,
                color: scheme.brightness == Brightness.dark
                    ? AppColors.azulOnDark
                    : AppColors.azul,
                size: 22,
              ),
              const SizedBox(height: 8),
              Text(
                '$value',
                style: Theme.of(context)
                    .textTheme
                    .headlineMedium
                    ?.copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
              ),
              Text(
                label,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
