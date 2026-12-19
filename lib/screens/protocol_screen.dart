import 'dart:async';
import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import '../config/supabase_config.dart';
import '../models/resident.dart';
import '../models/delivery_type.dart';
import '../services/supabase_service.dart';
import '../widgets/package_type_selector.dart';
import '../widgets/resident_register_popup.dart';
import '../widgets/barcode_scanner.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ProtocolScreen extends StatefulWidget {
  final VoidCallback? onPackageCreated;
  final VoidCallback? onOpenDrawer;

  const ProtocolScreen({super.key, this.onPackageCreated, this.onOpenDrawer});

  @override
  State<ProtocolScreen> createState() => _ProtocolScreenState();
}

class _ProtocolScreenState extends State<ProtocolScreen> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  final _customDeliveryTypeController = TextEditingController();
  final _destinatarioController = TextEditingController();

  Resident? _selectedResident;
  String _selectedDeliveryTypeId = '';
  String _selectedDeliveryTypeName = '';
  String _customDeliveryTypeName = '';
  List<Resident> _searchResults = [];
  bool _showCustomInput = false;
  bool _isLoading = false;
  bool _isSearching = false;
  Timer? _searchDebounce;
  int _searchToken = 0;
  String? _errorMessage;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _codeController.dispose();
    _customDeliveryTypeController.dispose();
    _destinatarioController.dispose();
    super.dispose();
  }

  Future<void> _scanBarcode() async {
    final code = await BarcodeScannerWidget.showPicker(context);
    if (code != null && code.isNotEmpty) {
      setState(() {
        _codeController.text = code;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Código lido: $code'),
            backgroundColor: Colors.green,
          ),
        );
      }
    }
  }

  void _showRegisterResident() async {
    final result = await ResidentRegisterPopup.show(context);
    if (result == null) return;
    if (!mounted) return;
    try {
      final supabase = SupabaseService();
      final resident = await supabase.createResident(result);
      setState(() {
        _selectedResident = resident;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Morador cadastrado com sucesso!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao cadastrar: $e')),
        );
      }
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedResident == null) {
      setState(() => _errorMessage = 'Selecione um morador');
      return;
    }
    if (_selectedDeliveryTypeId.isEmpty) {
      setState(() => _errorMessage = 'Selecione o tipo de entrega');
      return;
    }

    final customTypeName =
        _showCustomInput && _customDeliveryTypeName.isNotEmpty
            ? _customDeliveryTypeName
            : null;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final supabase = SupabaseService();

      // Garantir que os tipos de entrega estao carregados
      await supabase.loadDeliveryTypes();

      // Resolver UUID do tipo de entrega
      String tipoEntregaId;
      String tipoEntregaOutro = '';

      if (_selectedDeliveryTypeId == 'outros' ||
          _selectedDeliveryTypeId == 'custom') {
        tipoEntregaId = await supabase.ensureDeliveryType('Outro');
        tipoEntregaOutro = customTypeName ?? _selectedDeliveryTypeName;
      } else {
        final typeName = DeliveryType.defaults
            .firstWhere(
              (t) => t.id == _selectedDeliveryTypeId,
              orElse: () => DeliveryType(
                id: _selectedDeliveryTypeId,
                name: _selectedDeliveryTypeId,
                iconEmoji: '📦',
                color: Colors.grey,
              ),
            )
            .name;
        tipoEntregaId = await supabase.ensureDeliveryType(typeName);
      }

      final rawCode = _codeController.text.trim();
      final packageCode = rawCode.isNotEmpty
          ? rawCode
          : 'PAC-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';

      // Check for duplicate package code for the same resident
      final existing = await Supabase.instance.client
          .from(SupabaseConfig.packagesTable)
          .select('id')
          .eq('morador_id', _selectedResident!.id)
          .eq('codigo_encomenda', packageCode)
          .maybeSingle();

      if (existing != null) {
        if (mounted) {
          showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Encomenda já registrada'),
              content: Text(
                  'A encomenda "$packageCode" já foi registrada para ${_selectedResident!.fullName}.'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('OK'),
                ),
              ],
            ),
          );
        }
        setState(() => _isLoading = false);
        return;
      }

      // Also check if the code exists for a different resident
      final existingOtherResident = await Supabase.instance.client
          .from(SupabaseConfig.packagesTable)
          .select('id, morador:moradores!inner(nome)')
          .eq('codigo_encomenda', packageCode)
          .neq('morador_id', _selectedResident!.id)
          .maybeSingle();

      if (existingOtherResident != null) {
        final otherName =
            existingOtherResident['morador']['nome'] ?? 'outro morador';
        if (mounted) {
          showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Código já registrado'),
              content: Text(
                  'O código "$packageCode" já foi registrado para $otherName. Deseja registrar novamente para ${_selectedResident!.fullName}?'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _confirmCreatePackage(
                        tipoEntregaId, tipoEntregaOutro, packageCode);
                  },
                  child: const Text('Registrar mesmo assim'),
                ),
              ],
            ),
          );
        }
        setState(() => _isLoading = false);
        return;
      }

      await _confirmCreatePackage(tipoEntregaId, tipoEntregaOutro, packageCode);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Encomenda registrada com sucesso!'),
            backgroundColor: Colors.green,
          ),
        );
        _resetForm();
        widget.onPackageCreated?.call();
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Erro ao registrar: $e';
        _isLoading = false;
      });
    }
  }

  Future<void> _confirmCreatePackage(String tipoEntregaId,
      String? tipoEntregaOutro, String packageCode) async {
    final supabase = SupabaseService();
    await supabase.createPackage({
      'morador_id': _selectedResident!.id,
      'codigo_encomenda': packageCode,
      'tipo_entrega_id': tipoEntregaId,
      'tipo_entrega_outro':
          (tipoEntregaOutro ?? '').isNotEmpty ? tipoEntregaOutro : null,
      'foto_url': null,
      'destinatario': _destinatarioController.text.trim().isNotEmpty
          ? _destinatarioController.text.trim()
          : null,
    });
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Encomenda registrada com sucesso!'),
        backgroundColor: Colors.green,
      ),
    );
    _resetForm();
    widget.onPackageCreated?.call();
  }

  void _resetForm() {
    _codeController.clear();
    _customDeliveryTypeController.clear();
    _destinatarioController.clear();
    setState(() {
      _selectedResident = null;
      _selectedDeliveryTypeId = '';
      _selectedDeliveryTypeName = '';
      _showCustomInput = false;
      _customDeliveryTypeName = '';
      _isLoading = false;
      _errorMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.menu_rounded),
          onPressed: widget.onOpenDrawer,
          tooltip: 'Menu',
        ),
        title: const Text('Registrar Protocolo'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Package code section
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Código da Encomenda',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _codeController,
                            decoration: const InputDecoration(
                              hintText: 'Ex: ABC123456BR',
                              prefixIcon: Icon(Icons.code_outlined),
                            ),
                            textCapitalization: TextCapitalization.characters,
                          ),
                        ),
                        const SizedBox(width: 12),
                        IconButton.filled(
                          onPressed: _scanBarcode,
                          icon: const Icon(Icons.qr_code_scanner),
                          tooltip: 'Escanear código',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            // Destinatário no rótulo (se for outra pessoa que não o morador)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Destinatário no rótulo (opcional)',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Preencha se a encomenda está em nome de outra pessoa '
                      'que não o morador responsável (ex.: um parente).',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _destinatarioController,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        hintText: 'Ex: Ana Paula Souza',
                        prefixIcon: Icon(Icons.local_shipping_outlined),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Delivery type
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: PackageTypeSelector(
                  selectedType: _selectedDeliveryTypeId,
                  onTypeSelected: (typeId) {
                    setState(() {
                      _selectedDeliveryTypeId = typeId;
                      _showCustomInput = typeId == 'outros';
                      // Buscar nome do tipo
                      if (typeId == 'outros') {
                        _selectedDeliveryTypeName = '';
                      } else {
                        _selectedDeliveryTypeName = DeliveryType.defaults
                            .firstWhere(
                              (t) => t.id == typeId,
                              orElse: () => DeliveryType(
                                id: typeId,
                                name: typeId,
                                iconEmoji: '📦',
                                color: Colors.grey,
                              ),
                            )
                            .name;
                      }
                    });
                  },
                  showCustomInput: _showCustomInput,
                ),
              ),
            ),
            if (_showCustomInput) ...[
              const SizedBox(height: 8),
              TextFormField(
                controller: _customDeliveryTypeController,
                decoration: const InputDecoration(
                  hintText: 'Nome da transportadora',
                  prefixIcon: Icon(Icons.edit_outlined),
                ),
                onChanged: (value) {
                  _customDeliveryTypeName = value;
                },
              ),
            ],
            const SizedBox(height: 16),

            // Resident search
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Morador',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 12),
                    _selectedResident != null
                        ? Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.primaryContainer
                                  .withValues(alpha: 0.3),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 20,
                                  backgroundColor: AppColors.primary,
                                  child: Text(
                                    _selectedResident!.name.isNotEmpty
                                        ? _selectedResident!.name[0]
                                            .toUpperCase()
                                        : '?',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _selectedResident!.fullName,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Text(
                                        'Bloco ${_selectedResident!.block}, Apto ${_selectedResident!.apartment}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  onPressed: () {
                                    setState(() => _selectedResident = null);
                                  },
                                  icon: const Icon(Icons.close, size: 20),
                                ),
                              ],
                            ),
                          )
                        : Column(
                            children: [
                              TextField(
                                decoration: InputDecoration(
                                  hintText:
                                      'Buscar morador por nome, bloco ou apto...',
                                  prefixIcon: const Icon(Icons.search_rounded),
                                  suffixIcon: _isSearching
                                      ? const Padding(
                                          padding: EdgeInsets.all(12),
                                          child: SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                                strokeWidth: 2),
                                          ),
                                        )
                                      : null,
                                ),
                                onChanged: (query) {
                                  _searchDebounce?.cancel();
                                  if (query.trim().isEmpty) {
                                    setState(() {
                                      _searchResults = [];
                                      _isSearching = false;
                                    });
                                    return;
                                  }
                                  _searchDebounce = Timer(
                                    const Duration(milliseconds: 300),
                                    () => _performSearch(query.trim()),
                                  );
                                },
                              ),
                              if (_searchResults.isNotEmpty)
                                Container(
                                  margin: const EdgeInsets.only(top: 8),
                                  constraints:
                                      const BoxConstraints(maxHeight: 200),
                                  decoration: BoxDecoration(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: ListView.builder(
                                    shrinkWrap: true,
                                    itemCount: _searchResults.length,
                                    itemBuilder: (context, index) {
                                      final resident = _searchResults[index];
                                      return ListTile(
                                        dense: true,
                                        leading: CircleAvatar(
                                          radius: 16,
                                          backgroundColor:
                                              AppColors.primaryContainer,
                                          child: Text(
                                            resident.name.isNotEmpty
                                                ? resident.name[0].toUpperCase()
                                                : '?',
                                            style: const TextStyle(
                                              color: AppColors.primary,
                                              fontSize: 14,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        title: Text(resident.fullName),
                                        subtitle: Text(
                                          'Bloco ${resident.block}, Apto ${resident.apartment}',
                                        ),
                                        onTap: () {
                                          setState(() {
                                            _selectedResident = resident;
                                            _searchResults = [];
                                          });
                                        },
                                      );
                                    },
                                  ),
                                ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Não encontrou o morador?',
                                      style:
                                          Theme.of(context).textTheme.bodySmall,
                                    ),
                                  ),
                                  TextButton.icon(
                                    onPressed: _showRegisterResident,
                                    icon: const Icon(Icons.add, size: 18),
                                    label: const Text('Cadastrar'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Error message
            if (_errorMessage != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.accentRed.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.accentRed.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.error_outline,
                        color: AppColors.accentRed, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: TextStyle(color: AppColors.accentRed),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            // Submit button
            FilledButton(
              onPressed: _isLoading ? null : _submit,
              style: FilledButton.styleFrom(
                minimumSize: const Size(double.infinity, 52),
              ),
              child: _isLoading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Registrar Encomenda'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _performSearch(String query) async {
    // Ignora respostas de buscas antigas: sem isso, uma busca lenta
    // por "lucas" podia chegar depois da busca por "lucas guerra" e
    // apagar o resultado certo (o morador piscava e sumia na tela).
    final token = ++_searchToken;
    setState(() {
      _isSearching = true;
      _errorMessage = null;
    });
    try {
      final supabase = SupabaseService();
      final residents = await supabase.searchResidents(query);

      if (!mounted || token != _searchToken) return;
      setState(() {
        _searchResults = residents;
        _isSearching = false;
        if (residents.isEmpty) {
          _errorMessage = 'Nenhum morador encontrado';
        }
      });
    } catch (e) {
      if (!mounted || token != _searchToken) return;
      setState(() {
        _errorMessage = 'Erro na busca';
        _isSearching = false;
      });
    }
  }
}
