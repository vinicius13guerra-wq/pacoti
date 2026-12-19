import 'dart:async';
import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import '../config/supabase_config.dart';
import '../models/resident.dart';
import '../models/delivery_type.dart';
import '../services/supabase_service.dart';
import '../services/delivery_service.dart';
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
  // Uma linha por encomenda: o porteiro pode bipar várias encomendas
  // para o mesmo morador e registrar todas de uma vez.
  final List<TextEditingController> _codeControllers = [
    TextEditingController()
  ];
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
    for (final c in _codeControllers) {
      c.dispose();
    }
    _customDeliveryTypeController.dispose();
    _destinatarioController.dispose();
    super.dispose();
  }

  /// Códigos digitados/bipados, sem os vazios e sem espaços.
  List<String> get _packageCodes => _codeControllers
      .map((c) => c.text.trim())
      .where((code) => code.isNotEmpty)
      .toList();

  /// Adiciona uma linha de encomenda. Se [scan] for true, já abre a
  /// câmera para bipar o código da nova linha (fluxo do botão +).
  Future<void> _addPackageRow({bool scan = false}) async {
    final controller = TextEditingController();
    final index = _codeControllers.length;
    setState(() => _codeControllers.add(controller));
    if (scan) await _scanBarcode(index);
  }

  void _removePackageRow(int index) {
    if (_codeControllers.length <= 1) return;
    setState(() {
      _codeControllers[index].dispose();
      _codeControllers.removeAt(index);
    });
  }

  Future<void> _scanBarcode([int? index]) async {
    final code = await BarcodeScannerWidget.showPicker(context);
    if (code != null && code.isNotEmpty) {
      // Sem índice: bipa na primeira linha vazia, ou cria uma nova.
      final target = index ?? _firstEmptyOrNewRow();
      setState(() {
        _codeControllers[target].text = code;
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

  int _firstEmptyOrNewRow() {
    for (var i = 0; i < _codeControllers.length; i++) {
      if (_codeControllers[i].text.trim().isEmpty) return i;
    }
    _codeControllers.add(TextEditingController());
    return _codeControllers.length - 1;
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
    final codes = _packageCodes;
    if (codes.isEmpty) {
      setState(() => _errorMessage = 'Informe ao menos um código de encomenda');
      return;
    }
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

      // Resolver UUID do tipo de entrega (o mesmo para todas as
      // encomendas do lote)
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

      // Verifica duplicados de uma vez, para todos os códigos do lote.
      final existingRows = await Supabase.instance.client
          .from(SupabaseConfig.packagesTable)
          .select('codigo_encomenda, morador_id, morador:moradores!inner(nome)')
          .inFilter('codigo_encomenda', codes);

      final alreadyForResident = <String>[];
      final alreadyForOther = <String, String>{};
      for (final row in (existingRows as List)) {
        final code = (row['codigo_encomenda'] ?? '').toString();
        if ((row['morador_id'] ?? '') == _selectedResident!.id) {
          alreadyForResident.add(code);
        } else {
          alreadyForOther[code] =
              (row['morador']?['nome'] ?? 'outro morador').toString();
        }
      }

      if (alreadyForResident.isNotEmpty) {
        if (mounted) {
          showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Encomenda já registrada'),
              content: Text(
                  'O(s) código(s) ${alreadyForResident.join(', ')} já foi(ram) registrado(s) para ${_selectedResident!.fullName}. Remova-o(s) da lista para continuar.'),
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

      if (alreadyForOther.isNotEmpty) {
        final detail = alreadyForOther.entries
            .map((e) => '${e.key} (para ${e.value})')
            .join(', ');
        if (mounted) {
          showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Código já registrado'),
              content: Text(
                  'O(s) código(s) $detail já foi(ram) registrado(s) para outro morador. Deseja registrar mesmo assim para ${_selectedResident!.fullName}?'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _createPackages(tipoEntregaId, tipoEntregaOutro, codes);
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

      await _createPackages(tipoEntregaId, tipoEntregaOutro, codes);
    } catch (e) {
      setState(() {
        _errorMessage = 'Erro ao registrar: $e';
        _isLoading = false;
      });
    }
  }

  /// Cria um pacote no banco para cada código do lote, todos para o
  /// mesmo morador, com o mesmo tipo de entrega e destinatário.
  Future<void> _createPackages(String tipoEntregaId,
      String? tipoEntregaOutro, List<String> codes) async {
    final supabase = SupabaseService();
    final destinatario = _destinatarioController.text.trim().isNotEmpty
        ? _destinatarioController.text.trim()
        : null;
    for (final code in codes) {
      await supabase.createPackage({
        'morador_id': _selectedResident!.id,
        'codigo_encomenda': code,
        'tipo_entrega_id': tipoEntregaId,
        'tipo_entrega_outro':
            (tipoEntregaOutro ?? '').isNotEmpty ? tipoEntregaOutro : null,
        'foto_url': null,
        'destinatario': destinatario,
        // O código de retirada de 6 dígitos nasce aqui, no registro:
        // antes ele só era criado na hora de notificar, e a mensagem
        // padrão do WhatsApp nem o incluía, então o morador nunca o
        // recebia. Cada encomenda do lote ganha o seu próprio código.
        'codigo_retirada': DeliveryService.generatePickupCode(),
      });
    }
    if (!mounted) return;
    final n = codes.length;
    final resident = _selectedResident!;
    // Pergunta antes de sair da tela: bipar outra encomenda para o
    // mesmo morador, ou ir para a tela de entregas. Antes, o app ia
    // direto para entregas e era preciso voltar ao Protocolo para
    // registrar a próxima.
    final again = await _showRegisteredDialog(n, resident);
    if (!mounted) return;
    if (again == true) {
      _resetForNextPackage();
      await _scanBarcode(0);
    } else {
      _resetForm();
      widget.onPackageCreated?.call();
    }
  }

  /// Diálogo pós-registro: bipar outra encomenda para o mesmo morador
  /// (continua no Protocolo) ou ver as entregas (comportamento antigo).
  Future<bool?> _showRegisteredDialog(int count, Resident resident) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(count == 1
            ? 'Encomenda registrada!'
            : '$count encomendas registradas!'),
        content: Text(count == 1
            ? 'Encomenda de ${resident.fullName} registrada com sucesso. Deseja bipar outra encomenda para o mesmo morador?'
            : '$count encomendas de ${resident.fullName} registradas com sucesso. Deseja bipar outra encomenda para o mesmo morador?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Ver entregas'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(ctx).pop(true),
            icon: const Icon(Icons.qr_code_scanner, size: 18),
            label: const Text('Bipar outra encomenda'),
          ),
        ],
      ),
    );
  }

  /// Prepara o formulário para a próxima encomenda do mesmo morador:
  /// limpa os códigos e o tipo de entrega, mantém morador e
  /// destinatário.
  void _resetForNextPackage() {
    for (final c in _codeControllers) {
      c.dispose();
    }
    _codeControllers.clear();
    _codeControllers.add(TextEditingController());
    _customDeliveryTypeController.clear();
    setState(() {
      _selectedDeliveryTypeId = '';
      _selectedDeliveryTypeName = '';
      _showCustomInput = false;
      _customDeliveryTypeName = '';
      _isLoading = false;
      _errorMessage = null;
    });
  }

  void _resetForm() {
    for (final c in _codeControllers) {
      c.dispose();
    }
    _codeControllers.clear();
    _codeControllers.add(TextEditingController());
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
            // Encomendas: uma linha por código. O botão + adiciona
            // outra encomenda para o mesmo morador (e já abre a câmera
            // para bipar, como adicionar parada nos apps de corrida).
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _codeControllers.length == 1
                          ? 'Código da Encomenda'
                          : 'Códigos das Encomendas',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 12),
                    ..._codeControllers.asMap().entries.map((entry) {
                      final index = entry.key;
                      final controller = entry.value;
                      return Padding(
                        padding: EdgeInsets.only(
                            bottom: index == _codeControllers.length - 1
                                ? 0
                                : 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: controller,
                                decoration: InputDecoration(
                                  hintText: 'Ex: ABC123456BR',
                                  prefixIcon:
                                      const Icon(Icons.code_outlined),
                                  suffixIcon: _codeControllers.length > 1
                                      ? IconButton(
                                          onPressed: () =>
                                              _removePackageRow(index),
                                          icon: const Icon(Icons.close,
                                              size: 20),
                                          tooltip: 'Remover encomenda',
                                        )
                                      : null,
                                ),
                                textCapitalization:
                                    TextCapitalization.characters,
                              ),
                            ),
                            const SizedBox(width: 12),
                            IconButton.filled(
                              onPressed: () => _scanBarcode(index),
                              icon: const Icon(Icons.qr_code_scanner),
                              tooltip: 'Escanear código',
                            ),
                          ],
                        ),
                      );
                    }),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () => _addPackageRow(scan: true),
                      icon: const Icon(Icons.add, size: 20),
                      label: const Text('Adicionar outra encomenda'),
                    ),
                  ],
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
                  : Text(_packageCodes.length > 1
                      ? 'Registrar ${_packageCodes.length} Encomendas'
                      : 'Registrar Encomenda'),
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
