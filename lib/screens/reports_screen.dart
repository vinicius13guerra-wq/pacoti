import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_theme.dart';
import '../services/admin_service.dart';
import '../services/audit_service.dart';
import '../services/role_service.dart';
import '../services/supabase_service.dart';

/// Relatórios do Pacoti (só admin_master e admin_condominio).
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
      'id, status, condominio_id, tipo_entrega_id, tipo_entrega_outro, '
      'registrado_por, registrado_por_nome',
    );
    if (condoFilter != null) {
      pkgQuery = pkgQuery.eq('condominio_id', condoFilter);
    }
    // P1: filtro por período + limite — antes o relatório baixava
    // todas as encomendas do condomínio.
    if (_periodDays != null) {
      final start = DateTime.now().subtract(Duration(days: _periodDays!));
      pkgQuery = pkgQuery.gte('data_recebimento', start.toIso8601String());
    }
    final pkgRows = await pkgQuery
        .order('data_recebimento', ascending: false)
        .limit(500);

    var resQuery = client.from('moradores').select('id, condominio_id');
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

  /// Encomendas por tipo de entrega.
  List<MapEntry<String, int>> get _byType {
    final counts = <String, int>{};
    for (final p in _packages) {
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
        title: const Text('Relatórios'),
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
                padding: const EdgeInsets.all(16),
                children: [
                  // Item 5 (Miller): os cards e listas já vinham numa
                  // lista única e longa sem agrupar o topo — filtros
                  // e totais agora têm seção própria, como as listas
                  // abaixo (Por porteiro / Por tipo / Operações).
                  _buildSectionTitle(scheme, Icons.tune_rounded, 'Filtros'),
                  if (_isMaster) _buildCondoFilter(scheme),
                  _buildPeriodFilter(),
                  const SizedBox(height: 8),
                  _buildSectionTitle(
                    scheme,
                    Icons.dashboard_rounded,
                    'Totais',
                  ),
                  _buildCountCards(scheme),
                  const SizedBox(height: 24),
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
                  const SizedBox(height: 24),
                  _buildSectionTitle(
                    scheme,
                    Icons.local_shipping_rounded,
                    'Encomendas por tipo de entrega',
                  ),
                  _buildRankedList(scheme, _byType),
                  if (_isMaster) ...[
                    const SizedBox(height: 24),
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
                  const SizedBox(height: 24),
                  _buildSectionTitle(
                    scheme,
                    Icons.shield_rounded,
                    'Operações com restrição',
                  ),
                  _buildAuditList(scheme),
                ],
              ),
            ),
    );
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
      spacing: 12,
      runSpacing: 12,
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
