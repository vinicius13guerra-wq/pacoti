import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/app_theme.dart';
import '../services/supabase_service.dart';
import '../services/resident_notifier.dart';
import '../services/role_service.dart';
import '../models/package.dart';
import '../models/resident.dart';
import '../widgets/package_card.dart';
import '../widgets/filter_bottom_sheet.dart';
import '../widgets/load_error_state.dart';
import '../widgets/package_details_sheet.dart';
import '../widgets/delivery_sheet.dart';
import '../widgets/resident_packages_sheet.dart';
import '../widgets/batch_delivery_sheet.dart';

class TrackingScreen extends StatefulWidget {
  final ValueListenable<int>? refreshNotifier;
  final VoidCallback? onOpenDrawer;

  /// Item 4 (1.0.30+31): pedido de filtro de status vindo da Home
  /// (card Pendentes/Entregues) — o MainScreen escreve o status
  /// aqui e a tela aplica. Null = sem pedido.
  final ValueListenable<String?>? statusFilterRequest;

  const TrackingScreen({
    super.key,
    this.refreshNotifier,
    this.onOpenDrawer,
    this.statusFilterRequest,
  });

  @override
  State<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends State<TrackingScreen> {
  List<Package> _packages = [];
  bool _isLoading = true;
  Map<String, dynamic> _filters = {};
  bool _hasActiveFilters = false;
  String _statusFilter = 'todos';

  /// Filtro de aviso: 'todos' | 'nao_avisadas' | 'avisadas'.
  /// Combina com o filtro de status. Avisada = lastNotifiedAt != null
  /// (o notifier grava a data quando avisa o morador).
  String _notifyFilter = 'todos';

  /// R5: a lista falhou ao carregar (sem rede, por ex.) — mostra
  /// erro com retry em vez de lista vazia.
  bool _loadError = false;

  /// Doherty (item 4): ids das encomendas com o aviso em andamento
  /// — o botão "Notificar" do card mostra "Avisando..." com spinner
  /// na hora do toque (o notifier faz várias chamadas de rede antes
  /// de qualquer retorno).
  final Set<String> _notifyingIds = {};

  /// P1: matriz status x aviso da RPC contagem_resumo_condominio
  /// (009). Null = sem o SQL 009 (ou com filtros avançados): os
  /// chips voltam a contar sobre a lista carregada, como antes.
  Map<String, int>? _summary;

  /// Modo de seleção para excluir protocolos: entra pela ação da
  /// AppBar ou por long-press num card. A seleção é por protocolo
  /// individual — nunca o grupo inteiro de um morador.
  bool _selectionMode = false;
  final Set<String> _selectedIds = {};

  /// Item 7 (1.0.31+32): só admin_master e admin_condominio excluem
  /// encomendas — o porteiro não vê a ação nem entra no modo de
  /// seleção. Mesmo padrão de residents_screen.dart (_isAdmin).
  /// RoleService sem load() cai em porteiro: sem papel carregado, a
  /// exclusão fica escondida (falha fechada).
  bool get _canDelete => RoleService().isAdmin;

  @override
  void initState() {
    super.initState();
    widget.refreshNotifier?.addListener(_onRefreshRequested);
    widget.statusFilterRequest?.addListener(_onStatusFilterRequested);
    _loadPackages();
  }

  @override
  void dispose() {
    widget.refreshNotifier?.removeListener(_onRefreshRequested);
    widget.statusFilterRequest?.removeListener(_onStatusFilterRequested);
    super.dispose();
  }

  void _onRefreshRequested() {
    if (mounted) _loadPackages();
  }

  /// Item 4 (1.0.30+31): pedido de filtro vindo da Home (card
  /// Pendentes/Entregues) — aplica o status e recarrega. Null é
  /// ignorado (o MainScreen limpa antes de repetir o mesmo filtro,
  /// para o pedido valer de novo).
  void _onStatusFilterRequested() {
    final status = widget.statusFilterRequest?.value;
    if (status == null || !mounted) return;
    setState(() => _statusFilter = status);
    _loadPackages();
  }

  /// [silent]: recarrega sem mostrar o skeleton nem o estado de
  /// erro (usado para reconciliar depois de uma atualização
  /// otimista que já está na tela: se falhar, a lista otimista
  /// fica e só aparece um aviso — nunca o erro em tela cheia).
  Future<void> _loadPackages({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = true;
        _loadError = false;
      });
    }

    try {
      final supabase = SupabaseService();
      await supabase.loadDeliveryTypes();

      // Resolver nome do tipo de entrega para UUID se necessario
      String? deliveryTypeId;
      final deliveryTypeName = _filters['deliveryType']?.toString().trim();
      if (deliveryTypeName != null && deliveryTypeName.isNotEmpty) {
        final resolvedId = supabase.getDeliveryTypeId(deliveryTypeName);
        deliveryTypeId = resolvedId;
      }

      // P1: com o resumo da RPC (009), status e aviso filtram no
      // servidor e os chips contam pela matriz. Com filtros avançados
      // (busca, bloco, tipo, datas) ou sem o SQL 009, volta ao
      // caminho antigo (carrega e filtra no cliente, chips
      // calculados na lista) — o resumo não conhece os filtros
      // avançados, então não dá para usá-lo com eles.
      final hasAdvancedFilters =
          (_filters['residentName']?.toString().trim().isNotEmpty ??
                  false) ||
              (_filters['block']?.toString().trim().isNotEmpty ?? false) ||
              (_filters['apartment']?.toString().trim().isNotEmpty ??
                  false) ||
              deliveryTypeId != null ||
              _filters['dateFrom'] != null ||
              _filters['dateTo'] != null ||
              _filters['deliveredDateFrom'] != null ||
              _filters['deliveredDateTo'] != null ||
              _filters['notifiedDateFrom'] != null ||
              _filters['notifiedDateTo'] != null;
      Map<String, int>? summary;
      if (!hasAdvancedFilters) {
        try {
          summary = await supabase.getPackageSummary();
        } catch (_) {
          summary = null;
        }
      }
      final useServerFilters = summary != null;

      final packages = await supabase.getPackages(
        searchQuery: _filters['residentName']?.toString(),
        block: _filters['block']?.toString(),
        apartment: _filters['apartment']?.toString(),
        deliveryTypeId: deliveryTypeId,
        dateFrom: _filters['dateFrom'],
        dateTo: _filters['dateTo'],
        // Item 17: cada data filtra a sua coluna.
        deliveredDateFrom: _filters['deliveredDateFrom'],
        deliveredDateTo: _filters['deliveredDateTo'],
        notifiedDateFrom: _filters['notifiedDateFrom'],
        notifiedDateTo: _filters['notifiedDateTo'],
        status: useServerFilters && _statusFilter != 'todos'
            ? _statusFilter
            : null,
        notifyFilter: useServerFilters && _notifyFilter != 'todos'
            ? _notifyFilter
            : null,
        limit: 500,
      );

      if (!mounted) return;
      setState(() {
        _packages = packages;
        _summary = summary;
        // O recarregamento silencioso também limpa um erro anterior:
        // sem isso, um _loadError antigo continuaria exibindo a tela
        // de erro mesmo com a lista nova em mãos.
        _loadError = false;
        // A seleção só vale para o que está carregado: descarta ids
        // que sumiram (ex.: após excluir ou mudar o filtro).
        _selectedIds.removeWhere(
          (id) => !packages.any((p) => p.id == id),
        );
        _isLoading = false;
        final hasResidentName =
            (_filters['residentName']?.toString().isNotEmpty ?? false);
        final hasBlock = (_filters['block']?.toString().isNotEmpty ?? false);
        final hasApartment =
            (_filters['apartment']?.toString().isNotEmpty ?? false);
        final hasDeliveryType = deliveryTypeId != null;
        _hasActiveFilters = _filters.isNotEmpty &&
            (hasResidentName ||
                hasBlock ||
                hasApartment ||
                hasDeliveryType ||
                _filters['dateFrom'] != null ||
                _filters['dateTo'] != null ||
                _filters['deliveredDateFrom'] != null ||
                _filters['deliveredDateTo'] != null ||
                _filters['notifiedDateFrom'] != null ||
                _filters['notifiedDateTo'] != null);
      });
    } catch (e) {
      if (!mounted) return;
      if (silent) {
        // A lista otimista já está na tela e é verdadeira (o
        // servidor confirmou); só avisa que a reconciliação falhou.
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Não foi possível atualizar a lista. Puxe para atualizar.',
            ),
            backgroundColor: AppColors.marrom,
          ),
        );
        return;
      }
      setState(() {
        _isLoading = false;
        _loadError = true;
      });
    }
  }

  Future<void> _showFilters() async {
    await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => FilterBottomSheet(
        initialFilters: _filters,
        onApplyFilters: (filters) {
          setState(() {
            _filters = filters;
          });
          _loadPackages();
        },
      ),
    );
  }

  /// A folha só devolve true DEPOIS que o servidor confirmou a
  /// entrega — nada aqui marca nada antes da confirmação real. O
  /// otimista é só visual: o card vira "Entregue" na hora, sem
  /// esperar o recarregamento, e o reload silencioso reconcilia
  /// com os dados reais (se ele falhar, o card continua "Entregue"
  /// porque o servidor já confirmou).
  Future<void> _markDelivered(Package pkg) async {
    final ok = await DeliverySheet.show(context, pkg);
    if (ok == true && mounted) {
      _applyDeliveredOptimistic([pkg.id]);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Entrega registrada com comprovante'),
          backgroundColor: AppColors.marrom,
        ),
      );
      _loadPackages(silent: true);
    }
  }

  /// Marca os pacotes como entregues na lista local, na hora.
  /// Usa copyWith (status + data + confirmação pendente, que a
  /// entrega confirmada no servidor sempre marca); os demais
  /// campos de entrega (retirante, comprovantes) chegam no reload
  /// silencioso que vem em seguida.
  void _applyDeliveredOptimistic(List<String> ids) {
    final now = DateTime.now();
    setState(() {
      _packages = _packages
          .map((p) => ids.contains(p.id)
              ? p.copyWith(
                    status: 'entregue',
                    deliveredAt: now,
                    confirmacaoPendente: true,
                  )
              : p)
          .toList();
    });
  }

  /// Abre a lista das encomendas pendentes de um morador (card
  /// agrupado): o porteiro marca quais vai entregar e pode notificar
  /// ou confirmar a retirada das selecionadas.
  Future<void> _openResidentPackages(
      Resident resident, List<Package> packages) async {
    final changed = await ResidentPackagesSheet.show(
      context,
      resident: resident,
      packages: packages,
      onNotify: () => _notifyResident(packages.first),
      onConfirmDelivery: (selected) async {
        final ok = await BatchDeliverySheet.show(context, selected);
        if (ok == true && mounted) {
          // O lote só devolve true para o que o servidor confirmou;
          // atualiza esses na hora e reconcilia em silêncio.
          _applyDeliveredOptimistic(selected.map((p) => p.id).toList());
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Retirada registrada'),
              backgroundColor: AppColors.marrom,
            ),
          );
        }
        return ok;
      },
    );
    if (changed == true && mounted) _loadPackages(silent: true);
  }

  /// Aviso por WhatsApp (lógica em ResidentNotifier, compartilhada
  /// com o pop-up pós-registro do Protocolo). Doherty (item 4): o
  /// botão mostra "Avisando..." com spinner na hora do toque — o
  /// notifier faz várias chamadas de rede antes de qualquer retorno,
  /// e sem isso o toque parecia não ter feito nada.
  /// Item 6 (1.0.32+33): devolve true quando o aviso foi confirmado.
  /// Nesse caso recarrega a lista em silêncio para o card mostrar
  /// "Notificado em" e desabilitar o botão na hora — antes o pacote
  /// em memória continuava com lastNotifiedAt nulo e o botão ficava
  /// habilitado até o próximo reload, permitindo tocar de novo.
  Future<bool> _notifyResident(Package pkg) async {
    final resident = pkg.resident;
    if (resident == null) return false;
    if (_notifyingIds.contains(pkg.id)) return false;
    setState(() => _notifyingIds.add(pkg.id));
    try {
      final notified = await ResidentNotifier.notifyResident(
        context,
        resident,
        fallbackPackage: pkg,
      );
      if (notified && mounted) _loadPackages(silent: true);
      return notified;
    } finally {
      if (mounted) setState(() => _notifyingIds.remove(pkg.id));
    }
  }

  /// Card individual de uma encomenda (usado para entregues, sem
  /// morador e demais casos fora do agrupamento por morador).
  Widget _individualCard(Package pkg) {
    final card = PackageCard(
      package: pkg,
      // Hero só aqui: o mesmo card existe na Home (IndexedStack
      // monta as duas telas juntas) e duas tags iguais na mesma
      // rota quebram a transição — a Home não abre detalhes.
      heroTag: 'package-code-${pkg.id}',
      showActions: !_selectionMode && pkg.status == 'recebido',
      showSelection: _selectionMode,
      selected: _selectedIds.contains(pkg.id),
      onSelectionChanged: (_) => _toggleSelection(pkg),
      // Item 7 (1.0.31+32): o porteiro não entra no modo de seleção
      // (nem por long-press) — só admin exclui.
      onLongPress: _selectionMode || !_canDelete
          ? null
          : () => _enterSelectionMode(pkg),
      // No modo de seleção o toque no card alterna a seleção
      // (o PackageCard trata isso); fora dele, abre os detalhes.
      onTap: () => PackageDetailsSheet.show(
        context,
        pkg,
        onChanged: _loadPackages,
      ),
      onNotify: () => _notifyResident(pkg),
      isNotifying: _notifyingIds.contains(pkg.id),
      onMarkDelivered: () => _markDelivered(pkg),
    );
    // Deslizar-para-excluir (item 3 Jakob): só na lista normal —
    // no modo de seleção o toque seleciona e o swipe não faz nada.
    // Item 7 (1.0.31+32): o porteiro também não tem swipe — só
    // admin exclui. O swipe abre o MESMO diálogo de confirmação e
    // a MESMA exclusão otimista com rollback do modo de seleção
    // (não há caminho novo de exclusão).
    if (_selectionMode || !_canDelete) return card;
    return Dismissible(
      key: ValueKey('dismiss-${pkg.id}'),
      direction: DismissDirection.horizontal,
      background: const _DismissBackground(
        alignment: Alignment.centerLeft,
      ),
      secondaryBackground: const _DismissBackground(
        alignment: Alignment.centerRight,
      ),
      confirmDismiss: (_) => _confirmDelete(1),
      onDismissed: (_) => _deletePackagesConfirmed([pkg.id]),
      child: card,
    );
  }

  void _toggleSelection(Package pkg) {
    setState(() {
      if (_selectedIds.contains(pkg.id)) {
        _selectedIds.remove(pkg.id);
      } else {
        _selectedIds.add(pkg.id);
      }
    });
  }

  void _enterSelectionMode(Package pkg) {
    // Item 7 (1.0.31+32): defesa em profundidade — a entrada já é
    // escondida do porteiro (AppBar e long-press), mas o método
    // também recusa.
    if (!_canDelete) return;
    setState(() {
      _selectionMode = true;
      _selectedIds.add(pkg.id);
    });
  }

  void _exitSelectionMode() {
    setState(() {
      _selectedIds.clear();
      _selectionMode = false;
    });
  }

  /// Diálogo de confirmação de exclusão, compartilhado pelo botão
  /// "Excluir" do modo de seleção e pelo deslizar-para-excluir
  /// (Dismissible): o mesmo texto, o mesmo fluxo.
  Future<bool> _confirmDelete(int count) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir encomendas'),
        content: Text(
          'Excluir $count ${count == 1 ? 'encomenda' : 'encomendas'}? '
          'Esta ação não pode ser desfeita. As notificações dessas '
          'encomendas também serão apagadas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).brightness == Brightness.dark
                  ? AppColors.azulOnDark
                  : AppColors.azul,
            ),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.error,
            ),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  /// Exclui protocolos pela RPC delete_protocolo (007, 010): ela
  /// apaga notificações + confirmações e registra na auditoria. O
  /// DELETE direto em protocolos virou admin-only na 010 — o
  /// morador é barrado na própria RPC. Item 7 (1.0.31+32): a UI
  /// esconde a exclusão do porteiro (só admin vê); a trava real
  /// vem na migration 015, que restringe a RPC a admin — até lá a
  /// UI é defesa em profundidade, não a trava.
  ///
  /// Otimista COM rollback: os itens somem da lista na hora
  /// (guardando a posição original de cada um); se a RPC de algum
  /// falhar, ele volta NA MESMA POSIÇÃO e o erro é avisado. Só o
  /// que o servidor confirmou some de verdade. Um só caminho de
  /// exclusão: usado pelo modo de seleção e pelo
  /// deslizar-para-excluir.
  Future<void> _deletePackagesConfirmed(List<String> ids) async {
    // Posição original de cada item, para o rollback exato.
    final originalIndex = <String, int>{};
    for (var i = 0; i < _packages.length; i++) {
      originalIndex[_packages[i].id] = i;
    }
    final removed = <String, Package>{
      for (final p in _packages)
        if (ids.contains(p.id)) p.id: p,
    };
    setState(() {
      _packages.removeWhere((p) => ids.contains(p.id));
      _selectionMode = false;
      _selectedIds.clear();
    });

    var deleted = 0;
    var failed = 0;
    final failedIds = <String>[];
    // Item 7 (1.0.30+31): guarda o motivo real da primeira falha
    // (ex.: 'sem permissao' da RPC) para mostrar no aviso — sem
    // ele, uma exclusão que falha no servidor parecia só "não
    // funcionar". Mesmo padrão do diálogo de excluir porteiro.
    String? firstError;
    for (final id in ids) {
      try {
        await SupabaseService().deletePackage(id);
        deleted++;
      } catch (e) {
        failed++;
        failedIds.add(id);
        firstError ??= _shortError(e);
      }
    }
    if (!mounted) return;
    if (failedIds.isNotEmpty) {
      // Rollback: os que falharam voltam na posição original
      // (ordem crescente de índice; clamp cobre o caso de a lista
      // ter encolhido enquanto isso).
      setState(() {
        failedIds.sort(
          (a, b) => (originalIndex[a] ?? 0).compareTo(originalIndex[b] ?? 0),
        );
        for (final id in failedIds) {
          final pkg = removed[id];
          if (pkg == null) continue;
          // clamp manual: int.clamp devolve num e insert exige int.
          final index = originalIndex[id] ?? _packages.length;
          _packages.insert(
            index < _packages.length ? index : _packages.length,
            pkg,
          );
        }
      });
    }
    await _loadPackages();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          failed == 0
              ? deleted == 1
                  ? '1 encomenda excluída'
                  : '$deleted encomendas excluídas'
              : '$deleted excluídas, $failed falharam e voltaram para a lista.'
                  '${firstError == null ? '' : ' Motivo: $firstError'}',
        ),
        backgroundColor: failed == 0 ? AppColors.marrom : AppColors.error,
      ),
    );
  }

  /// Mensagem curta de erro do banco (item 7): o PostgrestException
  /// traz code + message; a tela mostra só o essencial.
  String _shortError(Object e) {
    if (e is PostgrestException) {
      final code = e.code == null ? '' : ' (${e.code})';
      return '${e.message}$code';
    }
    return e.toString();
  }

  Future<void> _deleteSelected() async {
    final count = _selectedIds.length;
    if (count == 0) return;
    if (!await _confirmDelete(count)) return;
    await _deletePackagesConfirmed(_selectedIds.toList());
  }

  /// Avisada = já recebeu o WhatsApp (lastNotifiedAt preenchido pelo
  /// notifier). Vale para todos os status: uma entregue que nunca foi
  /// avisada continua como não avisada.
  bool _matchesNotify(Package pkg) {
    switch (_notifyFilter) {
      case 'nao_avisadas':
        return pkg.lastNotifiedAt == null;
      case 'avisadas':
        return pkg.lastNotifiedAt != null;
      default:
        return true;
    }
  }

  /// Rótulo do filtro de aviso ativo, exibido no título da expansão
  /// (item 5): o estado não some quando a linha está colapsada.
  String _notifyLabel() {
    switch (_notifyFilter) {
      case 'nao_avisadas':
        return 'Não avisadas (${_notifyCount('nao_avisadas')})';
      case 'avisadas':
        return 'Avisadas (${_notifyCount('avisadas')})';
      default:
        return 'Todos (${_notifyCount('todos')})';
    }
  }

  /// Contagem de um chip de status, cruzada com o filtro de aviso
  /// ativo. Com o resumo (009), lê a matriz; sem ele, conta sobre a
  /// lista carregada, como antes.
  int _statusCount(String status) {
    final s = _summary;
    if (s == null) {
      final byNotify = _packages.where(_matchesNotify).toList();
      if (status == 'todos') return byNotify.length;
      return byNotify.where((p) => p.status == status).length;
    }
    switch (_notifyFilter) {
      case 'nao_avisadas':
        return switch (status) {
          'todos' => s['nao_avisadas'] ?? 0,
          'recebido' => s['pendentes_nao_avisadas'] ?? 0,
          'entregue' => s['entregues_nao_avisadas'] ?? 0,
          _ => 0,
        };
      case 'avisadas':
        return switch (status) {
          'todos' => s['avisadas'] ?? 0,
          'recebido' => s['pendentes_avisadas'] ?? 0,
          'entregue' => s['entregues_avisadas'] ?? 0,
          _ => 0,
        };
      default:
        return switch (status) {
          'todos' => s['total'] ?? 0,
          'recebido' => s['pendentes'] ?? 0,
          'entregue' => s['entregues'] ?? 0,
          _ => 0,
        };
    }
  }

  /// Contagem de um chip de aviso, cruzada com o filtro de status
  /// ativo. Com o resumo (009), lê a matriz; sem ele, conta sobre a
  /// lista carregada, como antes.
  int _notifyCount(String notify) {
    final s = _summary;
    if (s == null) {
      final byStatus = _statusFilter == 'todos'
          ? _packages
          : _packages.where((p) => p.status == _statusFilter).toList();
      switch (notify) {
        case 'nao_avisadas':
          return byStatus.where((p) => p.lastNotifiedAt == null).length;
        case 'avisadas':
          return byStatus.where((p) => p.lastNotifiedAt != null).length;
        default:
          return byStatus.length;
      }
    }
    switch (_statusFilter) {
      case 'recebido':
        return switch (notify) {
          'todos' => s['pendentes'] ?? 0,
          'nao_avisadas' => s['pendentes_nao_avisadas'] ?? 0,
          'avisadas' => s['pendentes_avisadas'] ?? 0,
          _ => 0,
        };
      case 'entregue':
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

  /// Muda um filtro de chip. Com o resumo (009), o filtro é
  /// server-side e precisa recarregar; sem ele, o filtro é
  /// client-side e o setState basta.
  void _applyChipFilter(void Function() change) {
    setState(change);
    if (_summary != null) _loadPackages();
  }

  @override
  Widget build(BuildContext context) {
    // Os dois filtros combinam. Com o resumo da RPC (009), status e
    // aviso já vieram filtrados do servidor e os chips contam pela
    // matriz; sem ele, a lista é filtrada no cliente e os chips
    // contam sobre ela, como antes.
    final List<Package> filteredPackages;
    if (_summary != null) {
      filteredPackages = _packages;
    } else {
      final byStatus = _statusFilter == 'todos'
          ? _packages
          : _packages.where((p) => p.status == _statusFilter).toList();
      filteredPackages = byStatus.where(_matchesNotify).toList();
    }

    // Pendentes agrupadas por morador: um card por morador, com a
    // lista de encomendas e seleção na hora da retirada. Encomendas
    // entregues (e sem morador) continuam como cards individuais.
    final pending =
        filteredPackages.where((p) => p.status == 'recebido').toList();
    final others =
        filteredPackages.where((p) => p.status != 'recebido').toList();
    // Item 6 (1.0.31+32, revisto 1.0.32+33): entregues em ordem
    // cronológica de baixa — quem recebeu baixa por último aparece
    // por último. Este sort é a autoridade da ordem em TODOS os
    // caminhos: com resumo (009) o servidor já ordena por
    // data_entrega e o sort confirma (o sort do Dart é estável);
    // sem resumo, onde o status filtra no cliente e a lista vem
    // por recebimento, é ele que ordena.
    //
    // Ordem total (item 1, 1.0.32+33): a chave é o instante
    // efetivo da baixa — data_entrega, ou data_recebimento quando
    // a baixa não tem hora gravada (ex.: entregue sem
    // data_entrega). Sem o fallback, essas linhas iam para o fim
    // em ordem arbitrária — e a ordem arbitrária era diferente em
    // cada caminho (recebimento DESC sem resumo, data_entrega ASC
    // com resumo). Desempate por recebimento e id: duas baixas no
    // mesmo instante (ex.: lote) têm posição determinística.
    others.sort((a, b) {
      final da = a.deliveredAt ?? a.receivedAt;
      final db = b.deliveredAt ?? b.receivedAt;
      final byDelivered = da.compareTo(db);
      if (byDelivered != 0) return byDelivered;
      final byReceived = a.receivedAt.compareTo(b.receivedAt);
      if (byReceived != 0) return byReceived;
      return a.id.compareTo(b.id);
    });
    final groups = <String, List<Package>>{};
    for (final pkg in pending) {
      final key = pkg.residentId ?? 'sem-morador:${pkg.id}';
      groups.putIfAbsent(key, () => []).add(pkg);
    }
    // Posição serial (item 14): pendentes NÃO avisadas primeiro —
    // são as que pedem ação. Dentro de cada grupo, as não avisadas
    // também vêm antes; o resto mantém a ordem da lista (o sort do
    // Dart é estável).
    for (final pkgs in groups.values) {
      pkgs.sort(
        (a, b) => (a.lastNotifiedAt == null ? 0 : 1)
            .compareTo(b.lastNotifiedAt == null ? 0 : 1),
      );
    }
    final sortedGroups = groups.values.toList()
      ..sort(
        (a, b) =>
            (a.any((p) => p.lastNotifiedAt == null) ? 0 : 1).compareTo(
              b.any((p) => p.lastNotifiedAt == null) ? 0 : 1,
            ),
      );
    final items = <Widget>[];
    for (final pkgs in sortedGroups) {
      final resident = pkgs.first.resident;
      if (resident == null) {
        for (final pkg in pkgs) {
          items.add(_individualCard(pkg));
        }
      } else {
        items.add(_ResidentGroupCard(
          resident: resident,
          packages: pkgs,
          onTap: () => _openResidentPackages(resident, pkgs),
          selectionMode: _selectionMode,
          selectedIds: _selectedIds,
          onToggleSelection: _toggleSelection,
        ));
      }
    }
    for (final pkg in others) {
      items.add(_individualCard(pkg));
    }

    // Entrada em cascata (só os 10 primeiros; o resto entra direto
    // para não travar a rolagem nem criar centenas de animações).
    final staggeredItems = <Widget>[
      for (var i = 0; i < items.length; i++)
        if (i < 10) _StaggerIn(index: i, child: items[i]) else items[i],
    ];

    // Fundo e AppBar vêm do tema (scaffoldBackgroundColor /
    // appBarTheme): papelão + título marrom no claro, #211710 +
    // título #ECE5D8 no escuro. O backgroundColor fixo em
    // AppColors.background deixava o fundo claro nos dois temas
    // enquanto o título usava o titleTextStyle do tema — no escuro
    // o título claro sumia sobre o fundo claro.
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.menu_rounded),
          onPressed: widget.onOpenDrawer,
          tooltip: "Menu",
        ),
        title: _selectionMode
            ? Text(
                _selectedIds.isEmpty
                    ? 'Selecionar encomendas'
                    : '${_selectedIds.length} selecionadas',
                style: const TextStyle(
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              )
            : const Text('Encomendas'),
        actions: [
          if (_selectionMode)
            IconButton(
              onPressed: _exitSelectionMode,
              icon: const Icon(Icons.close_rounded),
              tooltip: 'Cancelar seleção',
            )
          else ...[
            // Item 7 (1.0.31+32): a ação de excluir só existe para
            // admin_master e admin_condominio — o porteiro não vê.
            if (_canDelete)
              IconButton(
                onPressed: () {
                  setState(() => _selectionMode = true);
                },
                icon: const Icon(Icons.delete_outline_rounded),
                tooltip: 'Excluir encomendas',
              ),
            IconButton(
              onPressed: _showFilters,
              icon: Badge(
                isLabelVisible: _hasActiveFilters,
                backgroundColor: AppColors.azul,
                // Item 5 (1.0.31+32): o ícone fica azul quando há
                // filtro ativo — reusa _hasActiveFilters, o mesmo
                // cálculo que o Badge e o texto de "lista vazia" já
                // usam (6 datas + nome/bloco/apto/tipo; status e
                // aviso são chips e já mostram o próprio estado).
                child: Icon(
                  Icons.filter_list_rounded,
                  color: _hasActiveFilters ? AppColors.azul : null,
                ),
              ),
              tooltip:
                  _hasActiveFilters ? 'Filtros ativos' : 'Filtros',
            ),
          ],
        ],
      ),
      bottomNavigationBar: _selectionMode
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: FilledButton.icon(
                  onPressed:
                      _selectedIds.isEmpty ? null : _deleteSelected,
                  icon: const Icon(Icons.delete_outline_rounded, size: 20),
                  label: Text(
                    _selectedIds.isEmpty
                        ? 'Excluir'
                        : 'Excluir (${_selectedIds.length})',
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.error,
                    minimumSize: const Size(double.infinity, 52),
                  ),
                ),
              ),
            )
          : null,
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(
              children: [
                _StatusFilterChip(
                  label: 'Todas (${_statusCount('todos')})',
                  icon: Icons.all_inbox_rounded,
                  selected: _statusFilter == 'todos',
                  onSelected: () =>
                      _applyChipFilter(() => _statusFilter = 'todos'),
                ),
                const SizedBox(width: 8),
                _StatusFilterChip(
                  label: 'Pendentes (${_statusCount('recebido')})',
                  icon: Icons.schedule_rounded,
                  selected: _statusFilter == 'recebido',
                  onSelected: () =>
                      _applyChipFilter(() => _statusFilter = 'recebido'),
                ),
                const SizedBox(width: 8),
                _StatusFilterChip(
                  label: 'Entregues (${_statusCount('entregue')})',
                  icon: Icons.check_circle_rounded,
                  selected: _statusFilter == 'entregue',
                  onSelected: () =>
                      _applyChipFilter(() => _statusFilter = 'entregue'),
                ),
              ],
            ),
          ),
          // Miller (item 5): duas linhas de chips ao mesmo tempo
          // (status × aviso) passam do limite do que se lê de uma
          // vez. A linha de status fica sempre visível; a de aviso
          // fica colapsada atrás de uma expansão que mostra o filtro
          // ativo — nenhum filtro foi removido, só organizado.
          ExpansionTile(
            title: Text(
              'Aviso: ${_notifyLabel()}',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
            ),
            tilePadding: const EdgeInsets.symmetric(horizontal: 16),
            childrenPadding: EdgeInsets.zero,
            shape: const Border(),
            collapsedShape: const Border(),
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  children: [
                    _StatusFilterChip(
                      label: 'Todos (${_notifyCount('todos')})',
                      icon: Icons.notifications_rounded,
                      selected: _notifyFilter == 'todos',
                      onSelected: () =>
                          _applyChipFilter(() => _notifyFilter = 'todos'),
                    ),
                    const SizedBox(width: 8),
                    _StatusFilterChip(
                      label: 'Não avisadas (${_notifyCount('nao_avisadas')})',
                      icon: Icons.notification_important_rounded,
                      selected: _notifyFilter == 'nao_avisadas',
                      onSelected: () => _applyChipFilter(
                        () => _notifyFilter = 'nao_avisadas',
                      ),
                    ),
                    const SizedBox(width: 8),
                    _StatusFilterChip(
                      label: 'Avisadas (${_notifyCount('avisadas')})',
                      icon: Icons.notifications_active_rounded,
                      selected: _notifyFilter == 'avisadas',
                      onSelected: () =>
                          _applyChipFilter(() => _notifyFilter = 'avisadas'),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Expanded(
            // Skeleton só no primeiro carregamento (lista vazia): num
            // recarregamento com dados, a lista fica na tela. Sem
            // rede o erro continua aparecendo (R5) — nunca lista vazia.
            child: _isLoading && _packages.isEmpty
                ? const _TrackingSkeleton()
                : _loadError
                    ? LoadErrorState(
                        message:
                            'Não foi possível carregar as encomendas. '
                            'Verifique a conexão e tente novamente.',
                        onRetry: _loadPackages,
                      )
                    : filteredPackages.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(20),
                                decoration: BoxDecoration(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerHighest,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.search_off_rounded,
                                  size: 48,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface,
                                ),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'Nenhuma encomenda encontrada',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface,
                                    ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _hasActiveFilters ||
                                    _statusFilter != 'todos' ||
                                    _notifyFilter != 'todos'
                                    ? 'Tente ajustar os filtros'
                                    : 'Registre uma nova encomenda na aba Protocolo',
                                textAlign: TextAlign.center,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _loadPackages,
                        color: AppColors.azul,
                        child: ListView(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          children: staggeredItems,
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}

/// "2 pendentes • 1 não avisada" — quando todas foram avisadas,
/// mostra só a quantidade de pendentes.
String _pendingCountLabel(List<Package> packages) {
  final pending = packages.length == 1
      ? '1 pendente'
      : '${packages.length} pendentes';
  final notNotified =
      packages.where((p) => p.lastNotifiedAt == null).length;
  if (notNotified == 0) return pending;
  return '$pending • $notNotified ${notNotified == 1 ? 'não avisada' : 'não avisadas'}';
}

/// Um card por morador com as suas encomendas pendentes: nome,
/// bloco/apto, quantidade e prévia dos códigos. Tocar abre a lista
/// com checkbox para escolher quais o morador vai retirar.
class _ResidentGroupCard extends StatelessWidget {
  final Resident resident;
  final List<Package> packages;
  final VoidCallback onTap;

  /// Modo de seleção (excluir): mostra um checkbox por encomenda
  /// dentro do grupo — a seleção é sempre individual, nunca o
  /// grupo inteiro.
  final bool selectionMode;
  final Set<String> selectedIds;
  final ValueChanged<Package>? onToggleSelection;

  const _ResidentGroupCard({
    required this.resident,
    required this.packages,
    required this.onTap,
    this.selectionMode = false,
    this.selectedIds = const {},
    this.onToggleSelection,
  });

  /// Grupo no modo de seleção: cabeçalho do morador + uma linha
  /// com checkbox por encomenda. Tocar numa linha alterna só
  /// aquela encomenda; não há "selecionar o grupo".
  Widget _buildSelectionCard(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pendingBg = isDark
        ? AppColors.darkPendingContainer
        : AppColors.pendingContainer;
    final pendingFg =
        isDark ? AppColors.darkPending : AppColors.pending;
    return Card(
      color: Theme.of(context).cardTheme.color ?? Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: colorScheme.surfaceContainerHighest,
                  child: Text(
                    resident.name.isNotEmpty
                        ? resident.name[0].toUpperCase()
                        : '?',
                    style: textTheme.titleMedium?.copyWith(
                      color: colorScheme.onSurface,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        resident.fullName,
                        style: textTheme.titleMedium?.copyWith(
                          color: colorScheme.onSurface,
                        ),
                      ),
                      Text(
                        'Bloco ${resident.block}, Apto ${resident.apartment}',
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      // Item 2 (1.0.31+32): mesmo motivo do header
                      // normal — o selo fora do Expanded media a
                      // largura intrínseca total e espremia o nome.
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: pendingBg,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          _pendingCountLabel(packages),
                          style: textTheme.labelMedium?.copyWith(
                            color: pendingFg,
                            fontFeatures: const [
                              FontFeature.tabularFigures()
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Divider(height: 1, color: colorScheme.outline),
            for (final pkg in packages)
              InkWell(
                onTap: () => onToggleSelection?.call(pkg),
                child: Padding(
                  // Altura mínima de 48dp no alvo de toque: o Checkbox
                  // compacto tem 40dp + 2x4 de padding = 48.
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Checkbox(
                        value: selectedIds.contains(pkg.id),
                        onChanged: (_) => onToggleSelection?.call(pkg),
                        visualDensity: VisualDensity.compact,
                      ),
                      Expanded(
                        child: Text(
                          pkg.packageCode ?? 'Sem código',
                          style: textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurface,
                          ),
                        ),
                      ),
                      if (pkg.lastNotifiedAt == null) ...[
                        const SizedBox(width: 6),
                        Container(
                          // Semelhança (item 12): o selo "não avisada"
                          // usa o mesmo padding do selo do card
                          // (10/4, raio 20) e o mesmo texto.
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: pendingBg,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            'Não avisada',
                            style: textTheme.labelMedium?.copyWith(
                              color: pendingFg,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: 6),
                      Text(
                        pkg.deliveryTypeName,
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (selectionMode) return _buildSelectionCard(context);
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pendingBg = isDark
        ? AppColors.darkPendingContainer
        : AppColors.pendingContainer;
    final pendingFg =
        isDark ? AppColors.darkPending : AppColors.pending;
    final codes = packages
        .map((p) => p.packageCode ?? '')
        .where((c) => c.isNotEmpty)
        .toList();
    final preview = codes.take(2).join(', ') +
        (codes.length > 2 ? ' +${codes.length - 2}' : '');

    return Card(
      color: Theme.of(context).cardTheme.color ?? Theme.of(context).colorScheme.surface,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: colorScheme.surfaceContainerHighest,
                child: Text(
                  resident.name.isNotEmpty
                      ? resident.name[0].toUpperCase()
                      : '?',
                  style: textTheme.titleMedium?.copyWith(
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      resident.fullName,
                      style: textTheme.titleMedium?.copyWith(
                        color: colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Bloco ${resident.block}, Apto ${resident.apartment}',
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (preview.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        preview,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    // Item 2 (1.0.31+32): o selo ficava no Row, fora do
                    // Expanded, e media sua largura intrínseca total
                    // antes (~200px para "2 pendentes • 1 não avisada"),
                    // deixando ~36px para o nome — o texto quebrava
                    // letra por letra. Dentro da coluna ele tem a
                    // largura cheia e o nome não é espremido.
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: pendingBg,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        _pendingCountLabel(packages),
                        style: textTheme.labelMedium?.copyWith(
                          color: pendingFg,
                          fontFeatures: const [
                            FontFeature.tabularFigures()
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusFilterChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onSelected;

  const _StatusFilterChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ChoiceChip(
      avatar: Icon(
        icon,
        size: 16,
        color: selected ? Colors.white : colorScheme.onSurface,
      ),
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
      selectedColor: AppColors.azul,
      backgroundColor: Theme.of(context).cardTheme.color ?? Theme.of(context).colorScheme.surface,
      side: BorderSide(
        color: selected ? AppColors.azul : colorScheme.outline,
      ),
      labelStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: selected ? Colors.white : colorScheme.onSurface,
            // Números tabulares: as contagens dos chips mudam sem
            // "dançar" a largura do texto.
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
    );
  }
}

/// Entrada em cascata sutil (item 6): fade + subida de 10dp.
/// O atraso vem da duração maior por índice (mesmo padrão da
/// Home), limitado aos 10 primeiros — sem controller próprio,
/// sem dependência nova, e sem replay quando a lista recarrega
/// (o tween é constante).
class _StaggerIn extends StatelessWidget {
  final int index;
  final Widget child;

  const _StaggerIn({required this.index, required this.child});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      // clamp manual: int.clamp devolve num e Duration exige int.
      duration: Duration(milliseconds: 160 + (index < 9 ? index : 9) * 30),
      curve: Curves.easeOut,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 10 * (1 - value)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

/// Skeleton inline do Rastreio (item 10): 6 cartões-placeholder no
/// formato do card real, sem pular o conteúdo enquanto carrega.
/// Estático (sem shimmer) de propósito: o mínimo que resolve.
/// Não é widget compartilhado e não toca em load_error_state.dart.
class _TrackingSkeleton extends StatelessWidget {
  const _TrackingSkeleton();

  Widget _bar(double width, double height, Color color) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(4),
      ),
    );
  }

  Widget _cardSkeleton(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHighest;
    return Card(
      color: Theme.of(context).cardTheme.color ??
          Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _bar(140, 14, color),
                      const SizedBox(height: 8),
                      _bar(100, 12, color),
                    ],
                  ),
                ),
                _bar(72, 24, color),
              ],
            ),
            const SizedBox(height: 12),
            _bar(double.infinity, 12, color),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: List.generate(6, (_) => _cardSkeleton(context)),
    );
  }
}

/// Fundo vermelho do deslizar-para-excluir: o ícone de lixeira fica
/// do lado para onde o card está sendo arrastado (o Dismissible usa
/// este widget como background e como secondaryBackground).
class _DismissBackground extends StatelessWidget {
  final Alignment alignment;

  const _DismissBackground({required this.alignment});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.error,
        borderRadius: BorderRadius.circular(16),
      ),
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: const Icon(
        Icons.delete_outline_rounded,
        color: Colors.white,
        size: 28,
      ),
    );
  }
}
