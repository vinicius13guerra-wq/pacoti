import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import '../models/resident.dart';
import '../services/supabase_service.dart';
import '../widgets/package_type_selector.dart';
import '../widgets/resident_register_popup.dart';
import '../widgets/barcode_scanner.dart';

class ProtocolScreen extends StatefulWidget {
  const ProtocolScreen({super.key});

  @override
  State<ProtocolScreen> createState() => _ProtocolScreenState();
}

class _ProtocolScreenState extends State<ProtocolScreen> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  final _trackingController = TextEditingController();

  Resident? _selectedResident;
  String _selectedDeliveryType = '';
  String _customDeliveryType = '';
  List<Resident> _searchResults = [];
  bool _showCustomInput = false;
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _codeController.dispose();
    _trackingController.dispose();
    super.dispose();
  }

  Future<void> _scanBarcode() async {
    final code = await BarcodeScannerWidget.showPicker(context);
    if (code != null) {
      setState(() {
        _codeController.text = code;
      });
    }
  }

  void _onResidentSelected(Resident resident) {
    setState(() {
      _selectedResident = resident;
    });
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
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedResident == null) {
      setState(() => _errorMessage = 'Selecione um morador');
      return;
    }
    if (_selectedDeliveryType.isEmpty) {
      setState(() => _errorMessage = 'Selecione o tipo de entrega');
      return;
    }

    final deliveryType = _showCustomInput && _customDeliveryType.isNotEmpty
        ? _customDeliveryType
        : _selectedDeliveryType;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final supabase = SupabaseService();
      await supabase.createPackage({
        'resident_id': _selectedResident!.id,
        'package_code': _codeController.text.trim().isNotEmpty
            ? _codeController.text.trim()
            : null,
        'delivery_type': deliveryType,
        'tracking_code': _trackingController.text.trim().isNotEmpty
            ? _trackingController.text.trim()
            : null,
        'received_at': DateTime.now().toIso8601String(),
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Encomenda registrada com sucesso!'),
            backgroundColor: Colors.green,
          ),
        );
        _resetForm();
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Erro ao registrar: $e';
        _isLoading = false;
      });
    }
  }

  void _resetForm() {
    _codeController.clear();
    _trackingController.clear();
    setState(() {
      _selectedResident = null;
      _selectedDeliveryType = '';
      _showCustomInput = false;
      _customDeliveryType = '';
      _isLoading = false;
      _errorMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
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

            // Delivery type
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: PackageTypeSelector(
                  selectedType: _selectedDeliveryType,
                  onTypeSelected: (type) {
                    setState(() {
                      _selectedDeliveryType = type;
                      _showCustomInput = type == 'outros';
                    });
                  },
                  showCustomInput: _showCustomInput,
                ),
              ),
            ),
            if (_showCustomInput) ...[
              const SizedBox(height: 8),
              TextFormField(
                decoration: const InputDecoration(
                  hintText: 'Nome da transportadora',
                  prefixIcon: Icon(Icons.edit_outlined),
                ),
                onChanged: (value) {
                  _customDeliveryType = value;
                },
              ),
            ],
            const SizedBox(height: 16),

            // Tracking code (optional)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: TextFormField(
                  controller: _trackingController,
                  decoration: const InputDecoration(
                    hintText: 'Código de rastreamento (opcional)',
                    prefixIcon: Icon(Icons.local_shipping_outlined),
                  ),
                ),
              ),
            ),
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
                              color: AppColors.primaryContainer.withOpacity(0.3),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 20,
                                  backgroundColor: AppColors.primary,
                                  child: Text(
                                    _selectedResident!.name[0].toUpperCase(),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _selectedResident!.fullName,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Text(
                                        'Bloco ${_selectedResident!.block}, Apto ${_selectedResident!.apartment}',
                                        style: Theme.of(context).textTheme.bodySmall,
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
                                decoration: const InputDecoration(
                                  hintText: 'Buscar morador...',
                                  prefixIcon: Icon(Icons.search),
                                ),
                                onChanged: (query) {
                                  if (query.isNotEmpty) {
                                    _performSearch(query);
                                  } else {
                                    setState(() => _searchResults = []);
                                  }
                                },
                              ),
                              if (_searchResults.isNotEmpty)
                                Container(
                                  constraints: const BoxConstraints(maxHeight: 200),
                                  decoration: BoxDecoration(
                                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(8),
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
                                          backgroundColor: AppColors.primaryContainer,
                                          child: Text(
                                            resident.name[0].toUpperCase(),
                                            style: TextStyle(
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
                                      style: Theme.of(context).textTheme.bodySmall,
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
                  color: AppColors.accentRed.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.accentRed.withOpacity(0.3),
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
    setState(() => _isLoading = true);
    try {
      final supabase = SupabaseService();
      final residents = await supabase.searchResidents(query);

      if (!mounted) return;

      if (residents.isEmpty) {
        setState(() => _errorMessage = 'Nenhum morador encontrado');
      } else if (residents.length == 1) {
        _onResidentSelected(residents.first);
      } else {
        // Show selection dialog
        _showResidentSelection(residents);
      }
    } catch (e) {
      setState(() => _errorMessage = 'Erro na busca');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  void _showResidentSelection(List<Resident> residents) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Selecione o Morador'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: residents.length,
            itemBuilder: (context, index) {
              final resident = residents[index];
              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: AppColors.primaryContainer,
                  child: Text(
                    resident.name[0].toUpperCase(),
                    style: TextStyle(color: AppColors.primary),
                  ),
                ),
                title: Text(resident.fullName),
                subtitle: Text(
                  'Bloco ${resident.block}, Apto ${resident.apartment}',
                ),
                onTap: () {
                  _onResidentSelected(resident);
                  Navigator.of(context).pop();
                },
              );
            },
          ),
        ),
      ),
    );
  }
}
