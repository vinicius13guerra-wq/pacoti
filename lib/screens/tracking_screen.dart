import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../config/app_theme.dart';
import '../services/supabase_service.dart';
import '../services/delivery_service.dart';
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

  Future<void> _notifyResident(Package pkg) async {
    final resident = pkg.resident;
    if (resident == null) return;

    try {
      final supabase = SupabaseService();
      // Avisa só as encomendas ainda NÃO avisadas: cada aviso grava
      // uma linha em notificacoes por pacote, então um segundo aviso
      // (ex.: chegou uma 4ª encomenda) traz só as novas, sem repetir
      // as que já foram avisadas.
      final allPending = (await supabase.getPackagesByResident(resident.id))
          .where((p) => p.status == 'recebido')
          .toList();
      final notifiedIds = await supabase.getNotifiedPackageIds(
          allPending.map((p) => p.id).toList());
      var packages = allPending
          .where((p) => !notifiedIds.contains(p.id))
          .toList();
      if (packages.isEmpty && allPending.isEmpty) {
        // Lista desatualizada e a encomenda tocada não veio nela:
        // avisa ao menos a encomenda tocada.
        packages = [pkg];
      }
      if (packages.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'Todas as encomendas deste morador já foram avisadas.'),
          ),
        );
        return;
      }
      final codes = packages
          .map((p) => p.packageCode ?? p.deliveryTypeName)
          .where((c) => c.isNotEmpty)
          .toList();
      final pickupCodes = <String>[];
      for (final p in packages) {
        pickupCodes.add(await DeliveryService().ensurePickupCode(p.id));
      }
      final settings = await supabase.getWhatsAppSettings();
      final portariaPhone = settings['whatsapp_portaria'] ?? '';
      final messageTemplate = settings['whatsapp_mensagem'] ??
          'Olá {nome}, sua encomenda ({codigo}) chegou na portaria! Código de retirada: {codigo_retirada}';

      if (portariaPhone.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'Configure o WhatsApp da portaria em Ajustes antes de notificar.'),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }

      var message = messageTemplate
          .replaceAll('{nome}', resident.name)
          .replaceAll('{codigo}', codes.join(', '))
          .replaceAll('{codigos}', codes.join(', '))
          .replaceAll('{quantidade}', packages.length.toString())
          .replaceAll('{tipo}', pkg.deliveryTypeName)
          .replaceAll('{codigo_retirada}', pickupCodes.join(', '));
      if (packages.length > 1) {
        // Singular -> plural no texto final (vale para o modelo padrão
        // e para modelos personalizados escritos no mesmo formato).
        message = message
            .replaceAll('sua encomenda', 'suas encomendas')
            .replaceAll('Sua encomenda', 'Suas encomendas')
            .replaceAll('chegou na portaria', 'chegaram na portaria')
            .replaceAll('uma encomenda', 'encomendas')
            .replaceAll('Código de retirada', 'Códigos de retirada');
      }
      // Garante que o código de retirada sempre vai na mensagem, mesmo
      // que a mensagem salva em Ajustes seja a antiga, sem o
      // placeholder {codigo_retirada}.
      if (!messageTemplate.contains('{codigo_retirada}')) {
        message +=
            '\nCódigo${packages.length > 1 ? 's' : ''} de retirada: ${pickupCodes.join(', ')}';
      }

      final rawPhone = resident.whatsapp?.trim() ?? '';
      // Normalize: strip non-digits, ensure +55 prefix for Brazil
      final digits = rawPhone.replaceAll(RegExp(r'[^\d]'), '');
      final residentPhone = digits.isEmpty
          ? ''
          : digits.startsWith('55')
              ? '+$digits'
              : '+55$digits';
      if (residentPhone.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Morador não possui WhatsApp cadastrado.'),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }

      // Open WhatsApp with the message
      final encodedMessage = Uri.encodeComponent(message);
      final whatsappUrl = 'https://wa.me/$residentPhone?text=$encodedMessage';

      // Record notification in DB (uma por encomenda do lote)
      for (final p in packages) {
        await supabase.recordNotification(
          packageId: p.id,
          residentId: resident.id,
          mensagem: message,
        );
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(packages.length == 1
              ? 'Notificação preparada para ${resident.fullName}!'
              : 'Notificação preparada para ${resident.fullName} (${packages.length} encomendas)!'),
          backgroundColor: AppColors.whatsappGreen,
        ),
      );

      // Open WhatsApp
      await launchUrl(Uri.parse(whatsappUrl),
          mode: LaunchMode.externalApplication);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erro ao notificar: $e')),
      );
    }
  }

  /// Card individual de uma encomenda (usado para entregues, sem
  /// morador e demais casos fora do agrupamento por morador).
  Widget _individualCard(Package pkg) {
    return PackageCard(
      package: pkg,
      showActions: pkg.status == 'recebido',
      onTap: () => PackageDetailsSheet.show(
        context,
        pkg,
        onChanged: _loadPackages,
      ),
      onNotify: () => _notifyResident(pkg),
      onMarkDelivered: () => _markDelivered(pkg),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filteredPackages = _statusFilter == 'todos'
        ? _packages
        : _packages.where((p) => p.status == _statusFilter).toList();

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
        title: const Text('Rastreio de Encomendas'),
        actions: [
          IconButton(
            onPressed: _showFilters,
            icon: Badge(
              isLabelVisible: _hasActiveFilters,
              child: const Icon(Icons.filter_list_rounded),
            ),
            tooltip: 'Filtros',
          ),
        ],
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(
              children: [
                _StatusFilterChip(
                  label: 'Todas (${_packages.length})',
                  icon: Icons.all_inbox_rounded,
                  selected: _statusFilter == 'todos',
                  onSelected: () => setState(() => _statusFilter = 'todos'),
                ),
                const SizedBox(width: 8),
                _StatusFilterChip(
                  label:
                      'Pendentes (${_packages.where((p) => p.status == 'recebido').length})',
                  icon: Icons.schedule_rounded,
                  selected: _statusFilter == 'recebido',
                  onSelected: () => setState(() => _statusFilter = 'recebido'),
                ),
                const SizedBox(width: 8),
                _StatusFilterChip(
                  label:
                      'Entregues (${_packages.where((p) => p.status == 'entregue').length})',
                  icon: Icons.check_circle_rounded,
                  selected: _statusFilter == 'entregue',
                  onSelected: () => setState(() => _statusFilter = 'entregue'),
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
                                _hasActiveFilters || _statusFilter != 'todos'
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

/// Um card por morador com as suas encomendas pendentes: nome,
/// bloco/apto, quantidade e prévia dos códigos. Tocar abre a lista
/// com checkbox para escolher quais o morador vai retirar.
class _ResidentGroupCard extends StatelessWidget {
  final Resident resident;
  final List<Package> packages;
  final VoidCallback onTap;

  const _ResidentGroupCard({
    required this.resident,
    required this.packages,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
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
                  packages.length == 1
                      ? '1 pendente'
                      : '${packages.length} pendentes',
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
