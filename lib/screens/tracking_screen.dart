import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import '../config/supabase_config.dart';
import '../services/audit_service.dart';
import '../services/supabase_service.dart';
import '../services/resident_notifier.dart';
import '../models/package.dart';
import '../models/resident.dart';
import '../widgets/package_card.dart';
import '../widgets/filter_bottom_sheet.dart';
import '../widgets/package_details_sheet.dart';
import '../widgets/delivery_sheet.dart';
import '../widgets/resident_packages_sheet.dart';
import '../widgets/batch_delivery_sheet.dart';

class TrackingScreen extends StatefulWidget {
  final ValueListenable<int>? refreshNotifier;
  final VoidCallback? onOpenDrawer;

  const TrackingScreen({super.key, this.refreshNotifier, this.onOpenDrawer});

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

  /// Modo de seleção para excluir protocolos: entra pela ação da
  /// AppBar ou por long-press num card. A seleção é por protocolo
  /// individual — nunca o grupo inteiro de um morador.
  bool _selectionMode = false;
  final Set<String> _selectedIds = {};

  @override
  void initState() {
    super.initState();
    widget.refreshNotifier?.addListener(_onRefreshRequested);
    _loadPackages();
  }

  @override
  void dispose() {
    widget.refreshNotifier?.removeListener(_onRefreshRequested);
    super.dispose();
  }

  void _onRefreshRequested() {
    if (mounted) _loadPackages();
  }

  Future<void> _loadPackages() async {
    setState(() => _isLoading = true);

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

      final packages = await supabase.getPackages(
        searchQuery: _filters['residentName']?.toString(),
        block: _filters['block']?.toString(),
        apartment: _filters['apartment']?.toString(),
        deliveryTypeId: deliveryTypeId,
        dateFrom: _filters['dateFrom'],
        dateTo: _filters['dateTo'],
      );

      if (!mounted) return;
      setState(() {
        _packages = packages;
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
                _filters['dateTo'] != null);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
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

  Future<void> _markDelivered(Package pkg) async {
    final ok = await DeliverySheet.show(context, pkg);
    if (ok == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Entrega registrada com comprovante'),
          backgroundColor: Colors.green,
        ),
      );
      _loadPackages();
    }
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
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Retirada registrada'),
              backgroundColor: Colors.green,
            ),
          );
        }
        return ok;
      },
    );
    if (changed == true && mounted) _loadPackages();
  }

  /// Aviso por WhatsApp (lógica em ResidentNotifier, compartilhada
  /// com o pop-up pós-registro do Protocolo).
  Future<void> _notifyResident(Package pkg) async {
    final resident = pkg.resident;
    if (resident == null) return;
    await ResidentNotifier.notifyResident(
      context,
      resident,
      fallbackPackage: pkg,
    );
  }

  /// Card individual de uma encomenda (usado para entregues, sem
  /// morador e demais casos fora do agrupamento por morador).
  Widget _individualCard(Package pkg) {
    return PackageCard(
      package: pkg,
      showActions: !_selectionMode && pkg.status == 'recebido',
      showSelection: _selectionMode,
      selected: _selectedIds.contains(pkg.id),
      onSelectionChanged: (_) => _toggleSelection(pkg),
      onLongPress:
          _selectionMode ? null : () => _enterSelectionMode(pkg),
      // No modo de seleção o toque no card alterna a seleção
      // (o PackageCard trata isso); fora dele, abre os detalhes.
      onTap: () => PackageDetailsSheet.show(
        context,
        pkg,
        onChanged: _loadPackages,
      ),
      onNotify: () => _notifyResident(pkg),
      onMarkDelivered: () => _markDelivered(pkg),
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
    setState(() {
      _selectionMode = true;
      _selectedIds.add(pkg.id);
    });
  }

  void _exitSelectionMode() {
    setState(() {
      _selectionMode = false;
      _selectedIds.clear();
    });
  }

  /// Exclui os protocolos selecionados. Caminho client-side (ver
  /// 005_seguranca_criticos.sql §6): a política "protocolos_tenant"
  /// é FOR ALL, então o DELETE via deletePackage funciona para o
  /// próprio condomínio/master. Antes de cada protocolo, apaga as
  /// notificações dele: notificacoes.protocolo_id NÃO tem ON DELETE
  /// CASCADE (001), então o DELETE falharia por FK; já
  /// confirmacoes_entrega tem cascade e não precisa de nada. Cada
  /// exclusão é registrada na auditoria (a RPC não é usada aqui).
  Future<void> _deleteSelected() async {
    final count = _selectedIds.length;
    if (count == 0) return;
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
    if (confirmed != true) return;

    final ids = _selectedIds.toList();
    var deleted = 0;
    var failed = 0;
    for (final id in ids) {
      try {
        await SupabaseService().client
            .from(SupabaseConfig.notificationsTable)
            .delete()
            .eq('protocolo_id', id);
        await SupabaseService().deletePackage(id);
        await AuditService.logAction(
          acao: 'excluir_protocolo',
          entidade: 'protocolo',
          entidadeId: id,
        );
        deleted++;
      } catch (_) {
        failed++;
      }
    }
    if (!mounted) return;
    setState(() {
      _selectionMode = false;
      _selectedIds.clear();
    });
    await _loadPackages();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          failed == 0
              ? deleted == 1
                  ? '1 encomenda excluída'
                  : '$deleted encomendas excluídas'
              : '$deleted excluídas, $failed falharam. Tente novamente.',
        ),
        backgroundColor: failed == 0 ? Colors.green : AppColors.error,
      ),
    );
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

  @override
  Widget build(BuildContext context) {
    // Os dois filtros combinam. As contagens de cada linha são
    // calculadas sobre a outra dimensão, para o chip selecionado
    // sempre bater com a lista visível.
    final byStatus = _statusFilter == 'todos'
        ? _packages
        : _packages.where((p) => p.status == _statusFilter).toList();
    final byNotify = _packages.where(_matchesNotify).toList();
    final filteredPackages = byStatus.where(_matchesNotify).toList();

    // Pendentes agrupadas por morador: um card por morador, com a
    // lista de encomendas e seleção na hora da retirada. Encomendas
    // entregues (e sem morador) continuam como cards individuais.
    final pending =
        filteredPackages.where((p) => p.status == 'recebido').toList();
    final others =
        filteredPackages.where((p) => p.status != 'recebido').toList();
    final groups = <String, List<Package>>{};
    for (final pkg in pending) {
      final key = pkg.residentId ?? 'sem-morador:${pkg.id}';
      groups.putIfAbsent(key, () => []).add(pkg);
    }
    final items = <Widget>[];
    for (final pkgs in groups.values) {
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
              )
            : const Text('Rastreio de Encomendas'),
        actions: [
          if (_selectionMode)
            IconButton(
              onPressed: _exitSelectionMode,
              icon: const Icon(Icons.close_rounded),
              tooltip: 'Cancelar seleção',
            )
          else ...[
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
                child: const Icon(Icons.filter_list_rounded),
              ),
              tooltip: 'Filtros',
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
                  label: 'Todas (${byNotify.length})',
                  icon: Icons.all_inbox_rounded,
                  selected: _statusFilter == 'todos',
                  onSelected: () => setState(() => _statusFilter = 'todos'),
                ),
                const SizedBox(width: 8),
                _StatusFilterChip(
                  label:
                      'Pendentes (${byNotify.where((p) => p.status == 'recebido').length})',
                  icon: Icons.schedule_rounded,
                  selected: _statusFilter == 'recebido',
                  onSelected: () => setState(() => _statusFilter = 'recebido'),
                ),
                const SizedBox(width: 8),
                _StatusFilterChip(
                  label:
                      'Entregues (${byNotify.where((p) => p.status == 'entregue').length})',
                  icon: Icons.check_circle_rounded,
                  selected: _statusFilter == 'entregue',
                  onSelected: () => setState(() => _statusFilter = 'entregue'),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Row(
              children: [
                Text(
                  'Aviso:',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(width: 8),
                _StatusFilterChip(
                  label: 'Todos (${byStatus.length})',
                  icon: Icons.notifications_rounded,
                  selected: _notifyFilter == 'todos',
                  onSelected: () => setState(() => _notifyFilter = 'todos'),
                ),
                const SizedBox(width: 8),
                _StatusFilterChip(
                  label:
                      'Não avisadas (${byStatus.where((p) => p.lastNotifiedAt == null).length})',
                  icon: Icons.notification_important_rounded,
                  selected: _notifyFilter == 'nao_avisadas',
                  onSelected: () =>
                      setState(() => _notifyFilter = 'nao_avisadas'),
                ),
                const SizedBox(width: 8),
                _StatusFilterChip(
                  label:
                      'Avisadas (${byStatus.where((p) => p.lastNotifiedAt != null).length})',
                  icon: Icons.notifications_active_rounded,
                  selected: _notifyFilter == 'avisadas',
                  onSelected: () =>
                      setState(() => _notifyFilter = 'avisadas'),
                ),
              ],
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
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
                                  color:
                                      AppColors.primary.withValues(alpha: 0.1),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.search_off_rounded,
                                  size: 48,
                                  color: AppColors.primary,
                                ),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'Nenhuma encomenda encontrada',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _hasActiveFilters ||
                                    _statusFilter != 'todos' ||
                                    _notifyFilter != 'todos'
                                    ? 'Tente ajustar os filtros'
                                    : 'Registre uma nova encomenda na aba Protocolo',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Colors.grey.shade500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _loadPackages,
                        child: ListView(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          children: items,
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: AppColors.primary,
                  child: Text(
                    resident.name.isNotEmpty
                        ? resident.name[0].toUpperCase()
                        : '?',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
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
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        'Bloco ${resident.block}, Apto ${resident.apartment}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                Text(
                  _pendingCountLabel(packages),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Colors.orange,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Divider(height: 1),
            for (final pkg in packages)
              InkWell(
                onTap: () => onToggleSelection?.call(pkg),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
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
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                      if (pkg.lastNotifiedAt == null) ...[
                        const SizedBox(width: 6),
                        Text(
                          'não avisada',
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(
                                color: Colors.orange.shade700,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ],
                      Text(
                        pkg.deliveryTypeName,
                        style: Theme.of(context).textTheme.bodySmall,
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
    final codes = packages
        .map((p) => p.packageCode ?? '')
        .where((c) => c.isNotEmpty)
        .toList();
    final preview = codes.take(2).join(', ') +
        (codes.length > 2 ? ' +${codes.length - 2}' : '');

    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: AppColors.primary,
                child: Text(
                  resident.name.isNotEmpty
                      ? resident.name[0].toUpperCase()
                      : '?',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 20,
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
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Bloco ${resident.block}, Apto ${resident.apartment}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (preview.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        preview,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Colors.grey.shade600,
                            ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _pendingCountLabel(packages),
                  style: const TextStyle(
                    color: Colors.orange,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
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
    return ChoiceChip(
      avatar: Icon(
        icon,
        size: 16,
        color: selected ? Colors.white : AppColors.primary,
      ),
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
      selectedColor: AppColors.primary,
      labelStyle: TextStyle(
        color: selected ? Colors.white : null,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        fontSize: 13,
      ),
    );
  }
}

