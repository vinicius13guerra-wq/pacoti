import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../config/app_theme.dart';
import '../services/supabase_service.dart';
import '../models/package.dart';
import '../widgets/package_card.dart';
import '../widgets/filter_bottom_sheet.dart';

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
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirmar Entrega'),
        content: Text(
          'Confirmar entrega para ${pkg.resident?.fullName ?? 'morador'}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      final supabase = SupabaseService();
      await supabase.markAsDelivered(pkg.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Encomenda marcada como entregue'),
          backgroundColor: Colors.green,
        ),
      );
      _loadPackages();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erro: $e')),
      );
    }
  }

  Future<void> _notifyResident(Package pkg) async {
    final resident = pkg.resident;
    if (resident == null) return;

    try {
      final supabase = SupabaseService();
      final settings = await supabase.getWhatsAppSettings();
      final portariaPhone = settings['whatsapp_portaria'] ?? '';
      final messageTemplate =
          settings['whatsapp_mensagem'] ??
              'Olá {nome}, sua encomenda ({codigo}) chegou na portaria!';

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

      final message = messageTemplate
          .replaceAll('{nome}', resident.name)
          .replaceAll('{codigo}', pkg.packageCode ?? pkg.deliveryTypeName)
          .replaceAll('{tipo}', pkg.deliveryTypeName);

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
            content: Text(
                'Morador não possui WhatsApp cadastrado.'),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }

      // Open WhatsApp with the message
      final encodedMessage = Uri.encodeComponent(message);
      final whatsappUrl =
          'https://wa.me/$residentPhone?text=$encodedMessage';

      // Record notification in DB
      await supabase.recordNotification(
        packageId: pkg.id,
        residentId: resident.id,
        mensagem: message,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'Notificação preparada para ${resident.fullName}!'),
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

  @override
  Widget build(BuildContext context) {
    final filteredPackages = _statusFilter == 'todos'
        ? _packages
        : _packages.where((p) => p.status == _statusFilter).toList();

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
                        child: ListView.builder(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          itemCount: filteredPackages.length,
                          itemBuilder: (context, index) {
                            final pkg = filteredPackages[index];
                            return PackageCard(
                              package: pkg,
                              showActions: pkg.status == 'recebido',
                              onNotify: () => _notifyResident(pkg),
                              onMarkDelivered: () => _markDelivered(pkg),
                            );
                          },
                        ),
                      ),
          ),
        ],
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
