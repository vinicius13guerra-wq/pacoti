import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/supabase_service.dart';
import '../models/package.dart';
import '../widgets/package_card.dart';
import '../widgets/filter_bottom_sheet.dart';

class TrackingScreen extends StatefulWidget {
  const TrackingScreen({super.key});

  @override
  State<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends State<TrackingScreen> {
  List<Package> _packages = [];
  bool _isLoading = true;
  Map<String, dynamic> _filters = {};
  bool _hasActiveFilters = false;

  @override
  void initState() {
    super.initState();
    _loadPackages();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadPackages();
  }

  Future<void> _loadPackages() async {
    setState(() => _isLoading = true);

    try {
      final supabase = SupabaseService();
      final packages = await supabase.getPackages(
        searchQuery: _filters['residentName']?.toString(),
        deliveryType: _filters['deliveryType']?.toString().isEmpty ?? true
            ? null
            : _filters['deliveryType']?.toString(),
        dateFrom: _filters['dateFrom'],
        dateTo: _filters['dateTo'],
      );

      setState(() {
        _packages = packages;
        _isLoading = false;
        final hasResidentName = (_filters['residentName']?.toString().isNotEmpty ?? false);
        final hasBlock = (_filters['block']?.toString().isNotEmpty ?? false);
        final hasApartment = (_filters['apartment']?.toString().isNotEmpty ?? false);
        final hasDeliveryType = (_filters['deliveryType']?.toString().isNotEmpty ?? false);
        _hasActiveFilters = _filters.isNotEmpty &&
            (hasResidentName ||
             hasBlock ||
             hasApartment ||
             hasDeliveryType ||
             _filters['dateFrom'] != null ||
             _filters['dateTo'] != null);
      });
    } catch (e) {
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

  Future<void> _notifyWhatsApp(Package pkg) async {
    if (pkg.resident?.whatsapp == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Morador não possui WhatsApp cadastrado'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    try {
      final supabase = SupabaseService();
      await supabase.markAsNotified(pkg.id, 'whatsapp');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Notificação registrada'),
          backgroundColor: Colors.green,
        ),
      );
      _loadPackages();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erro: $e')),
      );
    }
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Encomenda marcada como entregue'),
          backgroundColor: Colors.green,
        ),
      );
      _loadPackages();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erro: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Date formatter available for future use
    DateFormat('dd/MM/yyyy');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Rastreio de Encomendas'),
        actions: [
          IconButton(
            onPressed: _showFilters,
            icon: Badge(
              isLabelVisible: _hasActiveFilters,
              child: const Icon(Icons.filter_list),
            ),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _packages.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      children: [
                        Icon(Icons.search_off_rounded,
                            size: 64, color: Colors.grey.shade400),
                        const SizedBox(height: 16),
                        Text(
                          'Nenhuma encomenda encontrada',
                          style: TextStyle(
                            fontSize: 16,
                            color: Colors.grey.shade600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _hasActiveFilters
                              ? 'Tente ajustar os filtros'
                              : 'Registre uma nova encomenda na aba Protocolo',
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
                    itemCount: _packages.length,
                    itemBuilder: (context, index) {
                      final pkg = _packages[index];
                      return PackageCard(
                        package: pkg,
                        showActions: pkg.status == 'pending',
                        onNotify: pkg.resident?.whatsapp != null
                            ? () => _notifyWhatsApp(pkg)
                            : null,
                        onMarkDelivered: () => _markDelivered(pkg),
                      );
                    },
                  ),
                ),
    );
  }
}
