import 'dart:async';
import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import '../config/supabase_config.dart';
import '../models/resident.dart';
import '../models/delivery_type.dart';
import '../services/supabase_service.dart';
import '../services/barcode_service.dart';
import '../services/delivery_service.dart';
import '../services/resident_notifier.dart';
import '../services/session_service.dart';
import '../utils/text_normalize.dart';
import '../widgets/resident_register_popup.dart';
import '../widgets/barcode_scanner.dart';
import '../widgets/package_type_selector.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Ação escolhida no diálogo pós-registro.
enum _PostRegisterAction { again, tracking, notify }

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
  // Tipo de entrega POR encomenda: cada linha tem o seu (antes era um
  // único tipo para o lote todo, então um Mercado Livre + um Shopee
  // precisavam de dois registros).
  //
  // Item 6 ("default inteligente"): a linha já nasce com o primeiro
  // tipo da lista (Correios) pré-selecionado — o porteiro só muda
  // quando for outra transportadora. Não há dado de "mais usado" no
  // código, então o primeiro da lista é o default, como especificado.
  final List<String> _rowTypeIds = [DeliveryType.defaults.first.id];
  final List<TextEditingController> _rowCustomControllers = [
    TextEditingController()
  ];
  final _destinatarioController = TextEditingController();

  Resident? _selectedResident;
  List<Resident> _searchResults = [];
  bool _isLoading = false;
  bool _isSearching = false;
  Timer? _searchDebounce;
  int _searchToken = 0;
  String? _errorMessage;

  /// Passo atual do assistente (item 1 — Hick): 0 encomendas,
  /// 1 morador, 2 tipo de entrega, 3 confirmar.
  int _step = 0;

  /// Seção "Dados avançados" do passo Confirmar, aberta ou
  /// fechada (item 1, 1.0.30+31 — ver _buildConfirmStep).
  bool _showAdvanced = false;

  /// Quem está registrando (sessão por turno): nome + código do
  /// porteiro logado. Null = perfil não carregou — mostra
  /// "Porteiro não identificado" e NÃO bloqueia o cadastro.
  String? _registrarNome;
  int? _registrarCodigo;

  @override
  void initState() {
    super.initState();
    _loadRegistrar();
  }

  Future<void> _loadRegistrar() async {
    final profile = await SupabaseService().getCurrentUserProfile();
    if (!mounted) return;
    setState(() {
      _registrarNome = profile?.displayName.trim();
      _registrarCodigo = profile?.codigo;
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    for (final c in _codeControllers) {
      c.dispose();
    }
    for (final c in _rowCustomControllers) {
      c.dispose();
    }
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
    setState(() {
      _codeControllers.add(controller);
      _rowTypeIds.add(DeliveryType.defaults.first.id);
      _rowCustomControllers.add(TextEditingController());
    });
    if (scan) await _scanBarcode(index);
  }

  void _removePackageRow(int index) {
    if (_codeControllers.length <= 1) return;
    setState(() {
      _codeControllers[index].dispose();
      _codeControllers.removeAt(index);
      _rowTypeIds.removeAt(index);
      _rowCustomControllers[index].dispose();
      _rowCustomControllers.removeAt(index);
    });
  }

  Future<void> _scanBarcode([int? index]) async {
    final code = await BarcodeScannerWidget.showPicker(context);
    if (code != null && code.isNotEmpty) {
      // Última garantia: se o escaneado for um JSON (ex. QR de
      // logística {"id":"...","t":"lm"}), salva só o id como código.
      final cleanCode = BarcodeService.extractTrackingCode(code);
      // Sem índice: bipa na primeira linha vazia, ou cria uma nova.
      final target = index ?? _firstEmptyOrNewRow();
      setState(() {
        _codeControllers[target].text = cleanCode;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Código lido: $cleanCode'),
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
    _rowTypeIds.add(DeliveryType.defaults.first.id);
    _rowCustomControllers.add(TextEditingController());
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
    // Cada encomenda do lote precisa do seu tipo de entrega.
    for (var i = 0; i < _codeControllers.length; i++) {
      if (_codeControllers[i].text.trim().isEmpty) continue;
      if (_rowTypeIds[i].isEmpty) {
        setState(() =>
            _errorMessage = 'Selecione o tipo de entrega de cada encomenda');
        return;
      }
      if (_rowTypeIds[i] == 'outros' &&
          _rowCustomControllers[i].text.trim().isEmpty) {
        setState(() => _errorMessage =
            'Informe o nome da transportadora (tipo Outros)');
        return;
      }
    }

    // Murphy (item 7b): turno de 12h expirado no meio do cadastro —
    // avisa antes de tentar a rede, em vez de deixar o erro cru do
    // Supabase aparecer. Não muda a lógica de sessão (sem signOut,
    // sem navegação): só o texto do erro no submit.
    if (await _shiftEnded()) {
      setState(() =>
          _errorMessage = 'Seu turno terminou. Faça login novamente.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final supabase = SupabaseService();

      // Garantir que os tipos de entrega estao carregados
      await supabase.loadDeliveryTypes();

      // Duplicidade DENTRO do lote: o mesmo código em duas linhas
      // (bipou duas vezes no botão +). A checagem contra o banco,
      // abaixo, só encontra códigos que já estavam registrados antes.
      final seen = <String>{};
      final duplicated = <String>{};
      for (final code in codes) {
        if (!seen.add(code)) duplicated.add(code);
      }
      if (duplicated.isNotEmpty) {
        if (mounted) {
          showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Encomenda duplicada'),
              content: Text(
                  'O(s) código(s) ${duplicated.join(', ')} aparece(m) mais de uma vez na lista. Remova a linha repetida para continuar.'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  // Alvo de toque 48dp (item 1).
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  child: const Text('OK'),
                ),
              ],
            ),
          );
        }
        setState(() => _isLoading = false);
        return;
      }

      // Resolve o tipo de entrega de CADA linha do lote.
      final items = <_PackageInput>[];
      for (var i = 0; i < _codeControllers.length; i++) {
        final code = _codeControllers[i].text.trim();
        if (code.isEmpty) continue;
        String tipoEntregaId;
        String tipoEntregaOutro = '';
        if (_rowTypeIds[i] == 'outros' || _rowTypeIds[i] == 'custom') {
          tipoEntregaId = await supabase.ensureDeliveryType('Outro');
          tipoEntregaOutro = _rowCustomControllers[i].text.trim();
        } else {
          final typeName = DeliveryType.defaults
              .firstWhere(
                (t) => t.id == _rowTypeIds[i],
                orElse: () => DeliveryType(
                  id: _rowTypeIds[i],
                  name: _rowTypeIds[i],
                  iconEmoji: '📦',
                  color: AppColors.marrom70,
                ),
              )
              .name;
          tipoEntregaId = await supabase.ensureDeliveryType(typeName);
        }
        items.add(_PackageInput(
          code: code,
          tipoEntregaId: tipoEntregaId,
          tipoEntregaOutro:
              tipoEntregaOutro.isNotEmpty ? tipoEntregaOutro : null,
        ));
      }

      // Verifica duplicados de uma vez, para todos os códigos do lote.
      final condoId = await supabase.ensureCurrentCondominiumId();
      var dupQuery = Supabase.instance.client
          .from(SupabaseConfig.packagesTable)
          .select('codigo_encomenda, morador_id, morador:moradores!inner(nome)')
          .inFilter('codigo_encomenda', codes);
      if (condoId != null) {
        dupQuery = dupQuery.eq('condominio_id', condoId);
      }
      final existingRows = await dupQuery;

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
                  // Alvo de toque 48dp (item 1).
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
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
                  // Alvo de toque 48dp (item 1).
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () async {
                    Navigator.of(ctx).pop();
                    // R2: o caminho "registrar mesmo assim" esperava
                    // sem await e sem try/catch — um erro no meio do
                    // lote sumia em silêncio.
                    setState(() => _isLoading = true);
                    try {
                      await _createPackages(items);
                    } catch (e) {
                      if (!mounted) return;
                      final shiftEnded = await _shiftEnded();
                      if (!mounted) return;
                      setState(() {
                        _errorMessage = shiftEnded
                            ? 'Seu turno terminou. Faça login novamente.'
                            : 'Erro ao registrar: $e';
                        _isLoading = false;
                      });
                    }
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

      await _createPackages(items);
    } catch (e) {
      // Murphy (item 7b): se o turno expirou durante o envio, a
      // mensagem é a de turno encerrado, não o erro cru.
      final shiftEnded = await _shiftEnded();
      if (!mounted) return;
      setState(() {
        _errorMessage = shiftEnded
            ? 'Seu turno terminou. Faça login novamente.'
            : 'Erro ao registrar: $e';
        _isLoading = false;
      });
    }
  }

  /// Murphy (item 7b): true se a sessão atual é de porteiro e já
  /// passou das 12h desde o login. Fail-open (SessionService): sem
  /// `login_at`, sem papel gravado ou com outro papel, nunca expira.
  Future<bool> _shiftEnded() async {
    try {
      return await SessionService().isShiftExpired();
    } catch (_) {
      return false;
    }
  }

  /// Cria o lote de pacotes no banco numa só chamada (R2 — atômico:
  /// ou o lote inteiro entra, ou nada), todos para o mesmo morador
  /// e destinatário, cada um com o seu tipo de entrega.
  Future<void> _createPackages(List<_PackageInput> items) async {
    final supabase = SupabaseService();
    final destinatario = _destinatarioController.text.trim().isNotEmpty
        ? _destinatarioController.text.trim()
        : null;
    // Item 6: registra qual porteiro fez cada encomenda (colunas
    // registrado_por / registrado_por_nome, criadas no Supabase em
    // 21/12/2026). O id do usuário (Supabase Auth) é string, por isso text.
    // Item 4 (1.0.32+33): registrado_por_nome recebia registrar?.email —
    // e o e-mail do porteiro é SINTETIZADO (u<cod>@c<cond>.pacoti.app,
    // ver AuthService.syntheticEmail), por isso a folha "Registrado por"
    // mostrava um código estranho com pacoti.app no final. Agora vai o
    // nome do perfil (o mesmo que a tela já exibe em "Registrando
    // como:"); sem perfil, grava null em vez do código — a folha só
    // mostra a linha quando há nome.
    final registrar = supabase.currentUser;
    final registrarNome = await DeliveryService().currentOperatorName();
    await supabase.createPackages([
      for (final item in items)
        {
          'morador_id': _selectedResident!.id,
          'codigo_encomenda': item.code,
          'tipo_entrega_id': item.tipoEntregaId,
          'tipo_entrega_outro': item.tipoEntregaOutro,
          'foto_url': null,
          'destinatario': destinatario,
          'registrado_por': registrar?.id,
          'registrado_por_nome': registrarNome,
          // O código de retirada de 6 dígitos nasce aqui, no registro:
          // antes ele só era criado na hora de notificar, e a mensagem
          // padrão do WhatsApp nem o incluía, então o morador nunca o
          // recebia. Cada encomenda do lote ganha o seu próprio código.
          'codigo_retirada': DeliveryService.generatePickupCode(),
        },
    ]);
    if (!mounted) return;
    final n = items.length;
    final resident = _selectedResident!;
    // Pico-fim (item 15): o diálogo de sucesso mostra o resumo do
    // que foi registrado (código + tipo de cada encomenda), não só
    // o título.
    final summaryLines = <String>[];
    for (var i = 0; i < _codeControllers.length; i++) {
      final code = _codeControllers[i].text.trim();
      if (code.isEmpty) continue;
      summaryLines.add('$code — ${_typeDisplayName(i)}');
    }
    // Pergunta antes de sair da tela: bipar outra encomenda para o
    // mesmo morador, ou ir para a tela de entregas. Antes, o app ia
    // direto para entregas e era preciso voltar ao Protocolo para
    // registrar a próxima.
    final action = await _showRegisteredDialog(n, resident, summaryLines);
    if (!mounted) return;
    switch (action) {
      case _PostRegisterAction.again:
        _resetForNextPackage();
        await _scanBarcode(0);
        break;
      case _PostRegisterAction.notify:
        // Abre o WhatsApp com o aviso das encomendas pendentes deste
        // morador (só as ainda não avisadas) e depois vai para o
        // Rastreio, como no "Ver entregas".
        await ResidentNotifier.notifyResident(context, resident);
        _resetForm();
        widget.onPackageCreated?.call();
        break;
      case _PostRegisterAction.tracking:
      case null:
        _resetForm();
        widget.onPackageCreated?.call();
        break;
    }
  }

  /// Nome de exibição do tipo de entrega de uma linha do lote
  /// (para o resumo de sucesso e o passo de confirmação).
  String _typeDisplayName(int index) {
    final id = _rowTypeIds[index];
    if (id == 'outros') {
      final custom = _rowCustomControllers[index].text.trim();
      return custom.isEmpty ? 'Outros' : 'Outros: $custom';
    }
    return DeliveryType.defaults
        .firstWhere(
          (t) => t.id == id,
          orElse: () => DeliveryType(
            id: id,
            name: id,
            iconEmoji: '📦',
            color: AppColors.marrom70,
          ),
        )
        .name;
  }

  /// Diálogo pós-registro: bipar outra encomenda para o mesmo morador
  /// (continua no Protocolo), notificar o morador no WhatsApp, ou ver
  /// as entregas (comportamento antigo).
  Future<_PostRegisterAction?> _showRegisteredDialog(
      int count, Resident resident, List<String> summaryLines) {
    return showDialog<_PostRegisterAction>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(count == 1
            ? 'Encomenda registrada!'
            : '$count encomendas registradas!'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Pico-fim (item 15): estado de sucesso claro — check +
              // resumo do que foi registrado, em vez de só fechar a
              // tela em silêncio.
              Center(
                child: Icon(
                  Icons.check_circle_rounded,
                  size: 56,
                  color: Theme.of(ctx).colorScheme.primary,
                ),
              ),
              const SizedBox(height: 12),
              Text(count == 1
                  ? 'Encomenda de ${resident.fullName} registrada com sucesso.'
                  : '$count encomendas de ${resident.fullName} registradas com sucesso.'),
              const SizedBox(height: 12),
              Text(
                'RESUMO',
                style: Theme.of(ctx).textTheme.titleSmall?.copyWith(
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 4),
              ...summaryLines.map((line) => Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text('• $line'),
                  )),
              if (_destinatarioController.text.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                      'Destinatário: ${_destinatarioController.text.trim()}'),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.of(ctx).pop(_PostRegisterAction.tracking),
            // Alvo de toque 48dp (item 1).
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
            ),
            child: const Text('Ver entregas'),
          ),
          OutlinedButton.icon(
            onPressed: () =>
                Navigator.of(ctx).pop(_PostRegisterAction.notify),
            icon: const Icon(Icons.notifications_active_rounded, size: 18),
            label: const Text('Notificar morador'),
          ),
          FilledButton.icon(
            onPressed: () =>
                Navigator.of(ctx).pop(_PostRegisterAction.again),
            icon: const Icon(Icons.qr_code_scanner, size: 18),
            label: const Text('Bipar outra encomenda'),
          ),
        ],
      ),
    );
  }

  /// Prepara o formulário para a próxima encomenda do mesmo morador:
  /// limpa os códigos e os tipos, mantém morador e destinatário.
  void _resetForNextPackage() {
    for (final c in _codeControllers) {
      c.dispose();
    }
    for (final c in _rowCustomControllers) {
      c.dispose();
    }
    _codeControllers.clear();
    _codeControllers.add(TextEditingController());
    _rowTypeIds.clear();
    _rowTypeIds.add(DeliveryType.defaults.first.id);
    _rowCustomControllers.clear();
    _rowCustomControllers.add(TextEditingController());
    setState(() {
      _isLoading = false;
      _errorMessage = null;
      _step = 0;
      _showAdvanced = false;
    });
  }

  void _resetForm() {
    for (final c in _codeControllers) {
      c.dispose();
    }
    for (final c in _rowCustomControllers) {
      c.dispose();
    }
    _codeControllers.clear();
    _codeControllers.add(TextEditingController());
    _rowTypeIds.clear();
    _rowTypeIds.add(DeliveryType.defaults.first.id);
    _rowCustomControllers.clear();
    _rowCustomControllers.add(TextEditingController());
    _destinatarioController.clear();
    setState(() {
      _selectedResident = null;
      _isLoading = false;
      _errorMessage = null;
      _step = 0;
      _showAdvanced = false;
    });
  }

  /// Hick (item 1): avança um passo do assistente, validando só o
  /// passo atual — o porteiro não precisa preencher o formulário
  /// inteiro para descobrir que faltou algo no fim.
  void _onStepContinue() {
    if (_isLoading) return;
    switch (_step) {
      case 0:
        if (_packageCodes.isEmpty) {
          setState(() =>
              _errorMessage = 'Informe ao menos um código de encomenda');
          return;
        }
        setState(() {
          _errorMessage = null;
          _step = 1;
        });
        break;
      case 1:
        if (_selectedResident == null) {
          setState(() => _errorMessage = 'Selecione um morador');
          return;
        }
        setState(() {
          _errorMessage = null;
          _step = 2;
        });
        break;
      case 2:
        for (var i = 0; i < _codeControllers.length; i++) {
          if (_codeControllers[i].text.trim().isEmpty) continue;
          if (_rowTypeIds[i].isEmpty) {
            setState(() => _errorMessage =
                'Selecione o tipo de entrega de cada encomenda');
            return;
          }
          if (_rowTypeIds[i] == 'outros' &&
              _rowCustomControllers[i].text.trim().isEmpty) {
            setState(() => _errorMessage =
                'Informe o nome da transportadora (tipo Outros)');
            return;
          }
        }
        setState(() {
          _errorMessage = null;
          _step = 3;
        });
        break;
      default:
        _submit();
    }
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
        child: SingleChildScrollView(
          // Item 1 (1.0.31+32): o botão do passo Confirmar ficava
          // abaixo da dobra e a rolagem não o revelava. Causa: o
          // Stepper é um ListView interno com física própria — o
          // gesto de arrastar sobre ele era consumido ali (o
          // ListView interno não tem o que rolar, então o arrasto
          // morria) e o SingleChildScrollView externo nunca se
          // mexia. Com NeverScrollableScrollPhysics no Stepper, só
          // o scroll externo existe. O padding inferior soma a
          // SafeArea para o botão terminar acima da bottom nav.
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            16 + MediaQuery.of(context).padding.bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Cabeçalho da seção (Figma tela 03).
              Text(
                'RECEBIMENTO',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 4),
              Text(
                'Novo registro',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                'Registre a chegada e vincule ao morador.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              // Sessão por turno: em nome de quem este protocolo vai
              // sair. Só exibição — nunca bloqueia o cadastro.
              Row(
                children: [
                  Icon(
                    Icons.badge_outlined,
                    size: 18,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _registrarNome == null || _registrarNome!.isEmpty
                          ? 'Porteiro não identificado'
                          : _registrarCodigo == null
                              ? 'Registrando como: $_registrarNome'
                              : 'Registrando como: $_registrarNome '
                                  '(código $_registrarCodigo)',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Mensagem de erro do passo atual ou do envio (fica
              // acima do Stepper para ser vista em qualquer passo).
              if (_errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Theme.of(context)
                          .colorScheme
                          .error
                          .withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.error_outline,
                          color: Theme.of(context).colorScheme.error,
                          size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(
                                  color:
                                      Theme.of(context).colorScheme.error),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
              // Hick (item 1): o formulário longo virou 4 passos —
              // escanear, morador, tipo, confirmar. Um passo por vez,
              // sem rolar por tudo de uma vez. A lógica (lote,
              // códigos, validações, diálogos) não mudou: só a
              // apresentação.
              Stepper(
                // Item 1 (1.0.31+32): ver o comentário no
                // SingleChildScrollView acima — o Stepper não rola
                // por conta própria; quem rola é o scroll externo.
                physics: const NeverScrollableScrollPhysics(),
                currentStep: _step,
                onStepTapped: (index) {
                  if (_isLoading) return;
                  if (index < _step) setState(() => _step = index);
                },
                onStepContinue: _isLoading ? null : _onStepContinue,
                onStepCancel: _isLoading || _step == 0
                    ? null
                    : () => setState(() => _step -= 1),
                controlsBuilder: (context, details) {
                  final isLast = _step == 3;
                  return Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Row(
                      children: [
                        Expanded(
                          child: FilledButton(
                            onPressed:
                                _isLoading ? null : details.onStepContinue,
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 48),
                            ),
                            // Doherty (item 4): o carregamento aparece
                            // na hora do toque — _submit já dá o
                            // setState antes do primeiro await; aqui o
                            // botão mostra spinner + "Registrando…"
                            // em vez de só um spinner sem texto.
                            child: _isLoading && isLast
                                ? const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      SizedBox(
                                        height: 20,
                                        width: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      ),
                                      SizedBox(width: 12),
                                      Text('Registrando…'),
                                    ],
                                  )
                                : Text(isLast
                                    ? (_packageCodes.length > 1
                                        ? 'Registrar ${_packageCodes.length} Encomendas'
                                        : 'Registrar Encomenda')
                                    : 'Continuar'),
                          ),
                        ),
                        if (_step > 0) ...[
                          const SizedBox(width: 12),
                          TextButton(
                            onPressed:
                                _isLoading ? null : details.onStepCancel,
                            style: TextButton.styleFrom(
                              minimumSize: const Size(0, 48),
                            ),
                            child: const Text('Voltar'),
                          ),
                        ],
                      ],
                    ),
                  );
                },
                steps: [
                  Step(
                    title: const Text('Encomendas'),
                    subtitle: Text(
                      _packageCodes.isEmpty
                          ? 'Escaneie ou digite o código'
                          : _packageCodes.length == 1
                              ? '1 encomenda'
                              : '${_packageCodes.length} encomendas',
                    ),
                    content: _buildCodesStep(),
                    isActive: _step >= 0,
                    state:
                        _step > 0 ? StepState.complete : StepState.indexed,
                  ),
                  Step(
                    title: const Text('Moradores'),
                    subtitle: Text(
                        _selectedResident?.fullName ?? 'Quem vai receber'),
                    content: _buildResidentStep(),
                    isActive: _step >= 1,
                    state:
                        _step > 1 ? StepState.complete : StepState.indexed,
                  ),
                  Step(
                    title: const Text('Tipo de entrega'),
                    subtitle:
                        const Text('Transportadora de cada encomenda'),
                    content: _buildTypeStep(),
                    isActive: _step >= 2,
                    state:
                        _step > 2 ? StepState.complete : StepState.indexed,
                  ),
                  Step(
                    title: const Text('Confirmar'),
                    subtitle: const Text('Revise e registre'),
                    content: _buildConfirmStep(),
                    isActive: _step >= 3,
                    state: StepState.indexed,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Passo 0 — Encomendas: uma linha por código. O botão + adiciona
  /// outra encomenda para o mesmo morador (e já abre a câmera para
  /// bipar, como adicionar parada nos apps de corrida).
  Widget _buildCodesStep() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _codeControllers.length == 1
                  ? 'Código da Encomenda'
                  : 'Códigos das Encomendas',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            ..._codeControllers.asMap().entries.map((entry) {
              final index = entry.key;
              final controller = entry.value;
              return Padding(
                padding: EdgeInsets.only(
                    bottom: index == _codeControllers.length - 1 ? 0 : 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: controller,
                            decoration: InputDecoration(
                              hintText: 'Ex: ABC123456BR',
                              prefixIcon: const Icon(Icons.code_outlined),
                              suffixIcon: _codeControllers.length > 1
                                  ? IconButton(
                                      onPressed: () =>
                                          _removePackageRow(index),
                                      icon: const Icon(Icons.close, size: 20),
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
    );
  }

  /// Passo 1 — Morador: busca (sem acento, item 10) ou cadastro
  /// rápido quando não encontrado.
  Widget _buildResidentStep() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Moradores',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            _selectedResident != null
                ? Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .primaryContainer
                          .withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 20,
                          backgroundColor: AppColors.azul,
                          child: Text(
                            _selectedResident!.name.isNotEmpty
                                ? _selectedResident!.name[0].toUpperCase()
                                : '?',
                            style: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(color: Colors.white),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _selectedResident!.fullName,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyLarge
                                    ?.copyWith(fontWeight: FontWeight.w600),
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
                          constraints: const BoxConstraints(maxHeight: 200),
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
                                  backgroundColor: Theme.of(context)
                                      .colorScheme
                                      .primaryContainer,
                                  child: Text(
                                    resident.name.isNotEmpty
                                        ? resident.name[0].toUpperCase()
                                        : '?',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelLarge
                                        ?.copyWith(
                                            color: Theme.of(context)
                                                        .brightness ==
                                                    Brightness.dark
                                                ? AppColors.azulOnDark
                                                : AppColors.azul),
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
                            // Alvo de toque 48dp (item 1).
                            style: TextButton.styleFrom(
                              minimumSize: const Size(48, 48),
                            ),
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
    );
  }

  /// Passo 2 — Tipo de entrega: um seletor por encomenda, agrupado
  /// com o seu código (proximidade, item 11) para não trocar o tipo
  /// de uma encomenda pelo da outra. O tipo já vem pré-selecionado
  /// (item 6); o campo "Outros" só aparece quando escolhido.
  Widget _buildTypeStep() {
    final rows = <Widget>[];
    for (var i = 0; i < _codeControllers.length; i++) {
      final code = _codeControllers[i].text.trim();
      if (code.isEmpty) continue;
      rows.add(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              code,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            PackageTypeSelector(
              selectedType: _rowTypeIds[i],
              onTypeSelected: (value) {
                setState(() => _rowTypeIds[i] = value);
              },
            ),
            if (_rowTypeIds[i] == 'outros') ...[
              const SizedBox(height: 8),
              TextFormField(
                controller: _rowCustomControllers[i],
                decoration: const InputDecoration(
                  hintText: 'Nome da transportadora',
                  prefixIcon: Icon(Icons.edit_outlined),
                ),
              ),
            ],
          ],
        ),
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Tipo de entrega',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'Confira o tipo de cada encomenda — ele já vem preenchido.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            for (var j = 0; j < rows.length; j++) ...[
              rows[j],
              if (j < rows.length - 1) const SizedBox(height: 16),
            ],
          ],
        ),
      ),
    );
  }

  /// Passo 3 — Confirmar: resumo do que vai ser registrado
  /// (morador + códigos + tipos). O destinatário no rótulo, que é
  /// opcional e raramente usado, fica atrás de expansão (item 6 —
  /// progressive disclosure, mesmo padrão do app).
  Widget _buildConfirmStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Resumo',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                if (_selectedResident != null) ...[
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: AppColors.azul,
                        child: Text(
                          _selectedResident!.name.isNotEmpty
                              ? _selectedResident!.name[0].toUpperCase()
                              : '?',
                          style: Theme.of(context)
                              .textTheme
                              .labelLarge
                              ?.copyWith(color: Colors.white),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _selectedResident!.fullName,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyLarge
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            Text(
                              'Bloco ${_selectedResident!.block}, Apto ${_selectedResident!.apartment}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                ],
                for (var i = 0; i < _codeControllers.length; i++)
                  if (_codeControllers[i].text.trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          const Icon(Icons.inventory_2_outlined, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(_codeControllers[i].text.trim()),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _typeDisplayName(i),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                if (_destinatarioController.text.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Destinatário: ${_destinatarioController.text.trim()}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        // Item 1 (1.0.30+31): o ExpansionTile dentro do Stepper
        // quebrava a rolagem — o Stepper vertical é um ListView com
        // shrinkWrap por dentro, e a altura animada do tile não
        // propagava para o SingleChildScrollView externo (conteúdo
        // expandido cortado / overflow). A seção agora é um Card
        // com cabeçalho tocável + conteúdo condicional: filho
        // direto da Column do passo, cresce e rola normalmente.
        Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                onTap: () =>
                    setState(() => _showAdvanced = !_showAdvanced),
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Dados avançados (opcional)',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Destinatário no rótulo',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        _showAdvanced
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        color:
                            Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
              if (_showAdvanced)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Preencha se a encomenda está em nome de outra pessoa '
                        'que não seja o morador responsável (ex.: um parente).',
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
            ],
          ),
        ),
      ],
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
      // Postel (item 10): a busca ignora acentos — "joao" acha
      // "João" e vice-versa.
      final residents = await supabase
          .searchResidents(TextNormalize.noAccents(query));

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

/// Uma encomenda do lote do Protocolo, com o seu próprio tipo de entrega.
class _PackageInput {
  final String code;
  final String tipoEntregaId;
  final String? tipoEntregaOutro;

  const _PackageInput({
    required this.code,
    required this.tipoEntregaId,
    this.tipoEntregaOutro,
  });
}


