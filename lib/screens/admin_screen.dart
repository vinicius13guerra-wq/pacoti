import 'package:flutter/material.dart';
import 'package:icons_d2/vadivam.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_theme.dart';
import '../models/user_role.dart';
import '../services/admin_service.dart';
import '../services/audit_service.dart';
import '../services/auth_service.dart';
import '../services/role_service.dart';
import '../services/supabase_service.dart';

/// Seção da área de administração aberta a partir de Ajustes:
/// Condomínios, Porteiros ou Síndicos (só o master vê as três).
enum AdminSection { condominios, porteiros, sindicos }

/// Ids do Supabase Auth são UUIDs. Contas antigas (era Firebase) têm
/// id texto (ex.: 'xrqzFIdCSy...') e não existem no novo login: para
/// elas não há redefinição de senha nem login por códigos.
bool _isSupabaseAccountId(String id) {
  return RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  ).hasMatch(id);
}

/// Azul de texto/ícone: #2879E4 no claro, #6FA8F0 no escuro — o azul
/// claro não tem contraste suficiente sobre fundo escuro.
Color _azulTexto(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? AppColors.azulOnDark
        : AppColors.azul;

/// Área de administração (rota /admin, protegida por login):
/// - admin_master: vê todos os condomínios com os códigos de convite,
///   cria condomínio novo e, por condomínio, promove um usuário a
///   admin_condominio (ou remove o admin, voltando a porteiro). Nas seções
///   Porteiros e Síndicos vê todos os usuários daquele papel, cadastra
///   porteiro novo e redefine a senha de qualquer usuário por código.
/// - admin_condominio: vê o código do seu condomínio e a lista de
///   usuários dele, cadastra morador e redefine senhas.
/// O drawer só mostra o acesso para quem tem o papel; os botões de
/// ação só existem para quem pode usar. As seções também são
/// acessadas pela tela de Ajustes.
class AdminScreen extends StatefulWidget {
  final AdminSection initialSection;

  const AdminScreen({
    super.key,
    this.initialSection = AdminSection.condominios,
  });

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  bool _isLoading = true;
  String? _errorMessage;
  String? _ownCondoName;
  String? _ownCondoCode;

  late AdminSection _section;

  List<Map<String, dynamic>> _condos = [];
  Map<String, String> _condoNames = {};
  String? _selectedCondoId;
  List<Map<String, dynamic>> _users = [];
  bool _loadingUsers = false;

  /// Usuários da seção atual (Porteiros ou Síndicos, só master).
  List<Map<String, dynamic>> _sectionUsers = [];
  bool _loadingSectionUsers = false;

  /// U1: pedidos de redefinição de senha pendentes.
  List<Map<String, dynamic>> _passwordRequests = [];

  final _nameController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _section = widget.initialSection;
    _load();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      if (RoleService().isMaster) {
        _condos = await AdminService().getAllCondominiums();
        _condoNames = {
          for (final c in _condos)
            (c['id'] as String): (c['nome'] as String? ?? 'Sem nome'),
        };
        await _loadSectionUsers();
      } else if (RoleService().isCondoAdmin) {
        final condo = await SupabaseService().getCurrentCondominium();
        _ownCondoName = condo?['nome'] as String?;
        _ownCondoCode = condo?['codigo_convite'] as String?;
        final condoId = RoleService().condominioId;
        if (condoId != null) {
          _users = await AdminService().getProfilesByCondominium(condoId);
        }
      }
      // U1: pedidos de redefinição de senha pendentes (o RLS já
      // restringe: o síndico vê só o condomínio dele).
      await _loadPasswordRequests();
    } catch (_) {
      _errorMessage = 'Não foi possível carregar os dados.';
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadSectionUsers() async {
    if (!RoleService().isMaster) return;
    if (_section == AdminSection.condominios) return;
    setState(() => _loadingSectionUsers = true);
    try {
      final papel = _section == AdminSection.porteiros
          ? 'porteiro'
          : 'admin_condominio';
      _sectionUsers = await AdminService().getProfilesByRole(papel);
    } catch (_) {
      _sectionUsers = [];
    } finally {
      if (mounted) setState(() => _loadingSectionUsers = false);
    }
  }

  /// U1: carrega os pedidos de redefinição de senha pendentes
  /// (sem o SQL 011, a lista vem vazia).
  Future<void> _loadPasswordRequests() async {
    final requests = await SupabaseService().listPasswordRequests();
    if (!mounted) return;
    setState(() => _passwordRequests = requests);
  }

  /// U1: aprova um pedido — abre o diálogo de reset para definir a
  /// senha temporária e só então marca o pedido como aprovado.
  Future<void> _approvePasswordRequest(Map<String, dynamic> req) async {
    final done = await _showResetPasswordDialog({
      'id': req['user_id'],
      'nome': req['nome'],
      'sobrenome': '',
      'codigo': req['codigo'],
      'condominio_id': req['condominio_id'],
    });
    if (!done) return;
    try {
      await SupabaseService().resolvePasswordRequest(
        requestId: req['id'] as String,
        approved: true,
      );
      // R6: a decisão entra na auditoria (o reset em si já é logado
      // em _showResetPasswordDialog como 'redefinir_senha').
      await AuditService.logAction(
        acao: 'aprovar_solicitacao_senha',
        entidade: 'usuario',
        entidadeId: req['user_id'] as String,
        condominioId: req['condominio_id'] as String?,
        detalhes: {'nome': req['nome']},
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível aprovar o pedido. Tente novamente.'),
        ),
      );
      return;
    }
    await _loadPasswordRequests();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Pedido aprovado e senha temporária definida. Avise o usuário.',
        ),
        duration: Duration(seconds: 5),
      ),
    );
  }

  /// U1: recusa um pedido de redefinição de senha.
  Future<void> _rejectPasswordRequest(Map<String, dynamic> req) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Recusar pedido'),
        content: Text(
          'Recusar o pedido de redefinição de senha de '
          '${(req['nome'] as String?) ?? 'usuário'}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Recusar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await SupabaseService().resolvePasswordRequest(
        requestId: req['id'] as String,
        approved: false,
      );
      await AuditService.logAction(
        acao: 'recusar_solicitacao_senha',
        entidade: 'usuario',
        entidadeId: req['user_id'] as String,
        condominioId: req['condominio_id'] as String?,
        detalhes: {'nome': req['nome']},
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível recusar o pedido. Tente novamente.'),
        ),
      );
      return;
    }
    await _loadPasswordRequests();
  }

  String _requestCondoName(Map<String, dynamic> req) {
    final condoId = req['condominio_id'] as String?;
    if (condoId == null) return '';
    if (RoleService().isMaster) return _condoNames[condoId] ?? '';
    return _ownCondoName ?? '';
  }

  /// U1: seção de pedidos de redefinição de senha pendentes. Sem
  /// pedidos, não aparece nada.
  List<Widget> _passwordRequestsSection() {
    if (_passwordRequests.isEmpty) return [];
    return [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  VadivamIcon(VadivamIcons.keyRound, color: _azulTexto(context), size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Pedidos de redefinição de senha (${_passwordRequests.length})',
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Um porteiro esqueceu a senha. Aprove para definir uma '
                'senha temporária para ele.',
              ),
              const SizedBox(height: 12),
              for (final req in _passwordRequests) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text((req['nome'] as String?) ?? 'Usuário'),
                  subtitle: Text([
                    if (req['codigo'] != null) 'Código ${req['codigo']}',
                    _requestCondoName(req),
                  ].where((s) => s.isNotEmpty).join(' • ')),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton(
                        onPressed: () => _rejectPasswordRequest(req),
                        child: const Text('Recusar'),
                      ),
                      const SizedBox(width: 4),
                      FilledButton(
                        onPressed: () => _approvePasswordRequest(req),
                        child: const Text('Aprovar'),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
              ],
            ],
          ),
        ),
      ),
      const SizedBox(height: 16),
    ];
  }

  void _switchSection(AdminSection section) {
    setState(() {
      _section = section;
      _selectedCondoId = null;
      _users = [];
    });
    _loadSectionUsers();
  }

  Future<void> _selectCondo(String condoId) async {
    setState(() {
      _selectedCondoId = condoId;
      _loadingUsers = true;
    });
    try {
      _users = await AdminService().getProfilesByCondominium(condoId);
    } catch (_) {
      _users = [];
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Não foi possível carregar os usuários.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingUsers = false);
    }
  }

  Future<void> _createCondominium() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Informe o nome do condomínio')),
      );
      return;
    }
    // Trava no código: só o master cria condomínio (o botão nem
    // aparece para os outros papéis).
    if (!RoleService().canCreateCondominium) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Somente o administrador master pode criar condomínios.',
          ),
        ),
      );
      return;
    }
    try {
      final condo = await SupabaseService().createCondominium(name);
      // R6: criação de condomínio entra na auditoria.
      await AuditService.logAction(
        acao: 'criar_condominio',
        entidade: 'condominio',
        entidadeId: condo['id'] as String?,
        condominioId: condo['id'] as String?,
        detalhes: {'nome': name},
      );
      _nameController.clear();
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Condomínio criado! Código de convite: ${condo['codigo_convite']}',
          ),
          duration: const Duration(seconds: 5),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não foi possível criar o condomínio.')),
      );
    }
  }

  Future<void> _setRole(Map<String, dynamic> user, UserRole role) async {
    final userId = user['id'] as String;
    final oldRole = UserRole.fromString(user['papel'] as String?);
    try {
      await AdminService().setUserRole(userId, role.value);
      // R6: mudança de papel entra na auditoria.
      final name =
          '${(user['nome'] as String? ?? '').trim()} ${(user['sobrenome'] as String? ?? '').trim()}'
              .trim();
      await AuditService.logAction(
        acao: 'alterar_papel',
        entidade: 'usuario',
        entidadeId: userId,
        condominioId: user['condominio_id'] as String?,
        detalhes: {
          'nome': name,
          'papel_anterior': oldRole.value,
          'papel_novo': role.value,
        },
      );
      if (_selectedCondoId != null) {
        await _selectCondo(_selectedCondoId!);
      } else if (RoleService().isMaster &&
          _section != AdminSection.condominios) {
        await _loadSectionUsers();
      } else if (RoleService().isCondoAdmin) {
        final condoId = RoleService().condominioId;
        if (condoId != null) {
          _users = await AdminService().getProfilesByCondominium(condoId);
        }
        if (mounted) setState(() {});
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não foi possível alterar o papel.')),
      );
    }
  }

  /// Recarrega a lista de usuários da visão atual (condomínio
  /// expandido, seção Porteiros/Síndicos ou condomínio do síndico).
  Future<void> _reloadUsers() async {
    if (_selectedCondoId != null) {
      await _selectCondo(_selectedCondoId!);
    } else if (RoleService().isMaster &&
        _section != AdminSection.condominios) {
      await _loadSectionUsers();
    } else if (RoleService().isCondoAdmin) {
      final condoId = RoleService().condominioId;
      if (condoId != null) {
        _users = await AdminService().getProfilesByCondominium(condoId);
      }
      if (mounted) setState(() {});
    }
  }

  /// Exclusão de condomínio (só master): o diálogo mostra o que
  /// será apagado e exige digitar CONFIRMAR. A exclusão é feita
  /// pela RPC delete_condominio (SECURITY DEFINER, já registra na
  /// auditoria — nada é logado no cliente) e apaga o condomínio
  /// E todos os dados dele.
  Future<void> _showDeleteCondominiumDialog(
    Map<String, dynamic> condo,
  ) async {
    final deleted = await showDialog<bool>(
      context: context,
      builder: (_) => _DeleteCondominiumDialog(
        condoId: condo['id'] as String,
        condoName: (condo['nome'] as String?) ?? 'Sem nome',
      ),
    );
    if (deleted != true) return;
    // O condomínio excluído podia estar expandido: limpa a seleção.
    if (_selectedCondoId == condo['id']) {
      _selectedCondoId = null;
      _users = [];
    }
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Condomínio excluído.'),
        backgroundColor: AppColors.marrom,
      ),
    );
  }

  /// Exclusão de porteiro (só porteiros têm excluir aqui): o
  /// diálogo exige digitar CONFIRMAR. A exclusão é feita pela RPC
  /// delete_usuario (SECURITY DEFINER, já registra na auditoria —
  /// nada é logado no cliente) e apaga só o perfil/login; o
  /// histórico de encomendas fica (entregue_por é o nome gravado
  /// na encomenda, não um join — a exibição não quebra).
  Future<void> _showDeleteUserDialog(Map<String, dynamic> user) async {
    final name =
        '${(user['nome'] as String? ?? '').trim()} ${(user['sobrenome'] as String? ?? '').trim()}'
            .trim();
    final deleted = await showDialog<bool>(
      context: context,
      builder: (_) => _DeleteUserDialog(
        userId: user['id'] as String,
        userName: name.isEmpty
            ? 'Usuário ${user['codigo'] as int? ?? ''}'
            : name,
      ),
    );
    if (deleted != true) return;
    try {
      await _reloadUsers();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Porteiro excluído.'),
          backgroundColor: AppColors.marrom,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não foi possível recarregar a lista.')),
      );
    }
  }

  /// Abre o diálogo de cadastro de usuário (síndico/master). O
  /// usuário criado ganha o próximo código sequencial do condomínio;
  /// a conta é criada num cliente Supabase separado, então a
  /// sessão de quem cadastra não muda. Devolve o código gerado.
  Future<void> _showRegisterUserDialog({
    String? fixedCondoId,
    String? fixedPapel,
  }) async {
    final created = await showDialog<int>(
      context: context,
      builder: (_) => _RegisterUserDialog(
        fixedCondoId: fixedCondoId,
        fixedPapel: fixedPapel,
        condos: _condos,
      ),
    );
    if (created != null && mounted) {
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Usuário criado! Código: $created — anote e passe para ele.',
          ),
          duration: const Duration(seconds: 6),
        ),
      );
    }
  }

  /// Explica por que não dá para redefinir a senha de uma conta
  /// antiga (era Firebase): ela não existe no Supabase Auth. A
  /// pessoa precisa criar uma conta nova no app, com o código do
  /// condomínio.
  Future<void> _showLegacyAccountDialog(Map<String, dynamic> user) async {
    final name =
        '${(user['nome'] as String? ?? '').trim()} ${(user['sobrenome'] as String? ?? '').trim()}'
            .trim();
    final displayName = name.isEmpty ? 'Este usuário' : name;
    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Conta antiga'),
        content: Text(
          '$displayName criou a conta antes da mudança para o novo login (por códigos). Essa conta não existe no novo sistema, então não dá para redefinir a senha dela.\n\nPeça para a pessoa criar uma conta nova no app, com o código do condomínio.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Entendi'),
          ),
        ],
      ),
    );
  }

  /// Abre o diálogo de redefinição de senha. Devolve true quando a
  /// senha temporária foi definida (aí quem chamou avisa o usuário).
  Future<bool> _showResetPasswordDialog(Map<String, dynamic> user) async {
    // Defesa extra: nunca abrir o diálogo de reset para conta antiga
    // (o botão já não aparece, mas o diálogo pode ganhar outro
    // chamador no futuro).
    if (!_isSupabaseAccountId(user['id'] as String)) {
      await _showLegacyAccountDialog(user);
      return false;
    }
    final name =
        '${(user['nome'] as String? ?? '').trim()} ${(user['sobrenome'] as String? ?? '').trim()}'
            .trim();
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => _ResetPasswordDialog(
        userId: user['id'] as String,
        userName: name.isEmpty
            ? 'Usuário ${user['codigo'] as int? ?? ''}'
            : name,
      ),
    );
    if (done == true) {
      // R6: redefinição de senha entra na auditoria.
      await AuditService.logAction(
        acao: 'redefinir_senha',
        entidade: 'usuario',
        entidadeId: user['id'] as String,
        condominioId: user['condominio_id'] as String?,
        detalhes: {'nome': name},
      );
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final role = RoleService().role;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          role == UserRole.adminMaster ? 'Área do master' : 'Meu condomínio',
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
          ? Center(child: Text(_errorMessage!))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // Rótulo da seção (Figma tela 11). O título da tela
                  // ('Área do master' / 'Meu condomínio') fica só no AppBar.
                  Text(
                    'ADMINISTRAÇÃO',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: Theme.of(context)
                              .colorScheme
                              .onSurfaceVariant,
                        ),
                  ),
                  if (role == UserRole.adminMaster) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Gerencie os condomínios e suas equipes.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                  const SizedBox(height: 16),
                  // U1: pedidos de redefinição de senha pendentes
                  // (só aparece quando há pedidos).
                  ..._passwordRequestsSection(),
                  if (role == UserRole.adminMaster) ...[
                    SegmentedButton<AdminSection>(
                      segments: const [
                        ButtonSegment<AdminSection>(
                          value: AdminSection.condominios,
                          icon: VadivamIcon(VadivamIcons.building, size: 15),
                          label: Text('Condomínios'),
                        ),
                        ButtonSegment<AdminSection>(
                          value: AdminSection.porteiros,
                          icon: VadivamIcon(VadivamIcons.shield, size: 15),
                          label: Text('Porteiros'),
                        ),
                        ButtonSegment<AdminSection>(
                          value: AdminSection.sindicos,
                          icon: VadivamIcon(VadivamIcons.shieldCog,
                            size: 15,
                          ),
                          label: Text('Síndicos'),
                        ),
                      ],
                      // Sem style: o segmentedButtonTheme do tema já
                      // resolve selecionado/não selecionado nos dois temas.
                      selected: {_section},
                      onSelectionChanged: (selection) =>
                          _switchSection(selection.first),
                    ),
                    const SizedBox(height: 16),
                    if (_section == AdminSection.condominios)
                      ..._masterCondominiosSection(),
                    if (_section == AdminSection.porteiros)
                      ..._roleListSection(
                        title: 'Porteiros',
                        users: _sectionUsers,
                        loading: _loadingSectionUsers,
                        showRegister: true,
                        fixedPapel: 'porteiro',
                      ),
                    if (_section == AdminSection.sindicos)
                      ..._roleListSection(
                        title: 'Síndicos',
                        users: _sectionUsers,
                        loading: _loadingSectionUsers,
                        showRegister: false,
                      ),
                  ],
                  if (role == UserRole.adminCondominio) ..._condoAdminSection(),
                  if (role != UserRole.adminMaster &&
                      role != UserRole.adminCondominio)
                    const Center(
                      child: Text('Você não tem acesso a esta área.'),
                    ),
                ],
              ),
            ),
    );
  }

  List<Widget> _masterCondominiosSection() {
    return [
      // Criar condomínio (só o master vê esta tela).
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Novo condomínio',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: 'Nome do novo condomínio',
                  hintText: 'Ex: Residencial das Flores',
                  prefixIcon: VadivamIcon(VadivamIcons.building, size: 20),
                ),
                onSubmitted: (_) => _createCondominium(),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _createCondominium,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(double.infinity, 48),
                ),
                icon: const VadivamIcon(VadivamIcons.buildingComplexPlus, size: 17),
                label: const Text('+ Criar condomínio'),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 24),
      Text(
        'Condomínios (${_condos.length})',
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 8),
      if (_condos.isEmpty) const Text('Nenhum condomínio cadastrado ainda.'),
      for (final condo in _condos) ...[
        Card(
          child: ListTile(
            leading: VadivamIcon(VadivamIcons.building,
              color: _azulTexto(context),
size: 20
            ),
            title: Text((condo['nome'] as String?) ?? 'Sem nome'),
            subtitle: Text(
              'Código: ${(condo['codigo_convite'] as String?) ?? '-'}',
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const VadivamIcon(VadivamIcons.copy, size: 17),
                  tooltip: 'Copiar código de convite',
                  onPressed: () async {
                    final code =
                        (condo['codigo_convite'] as String?) ?? '';
                    if (code.isEmpty) return;
                    await Clipboard.setData(ClipboardData(text: code));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Código $code copiado!'),
                        ),
                      );
                    }
                  },
                ),
                IconButton(
                  icon: VadivamIcon(VadivamIcons.trash,
                    size: 17,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  tooltip: 'Excluir condomínio',
                  onPressed: () => _showDeleteCondominiumDialog(condo),
                ),
                VadivamIcon(
                  _selectedCondoId == condo['id']
                      ? VadivamIcons.chevronUp
                      : VadivamIcons.chevronDown,
                  size: 20
                ),
              ],
            ),
            selected: _selectedCondoId == condo['id'],
            onTap: () {
              final id = condo['id'] as String;
              if (_selectedCondoId == id) {
                setState(() {
                  _selectedCondoId = null;
                  _users = [];
                });
              } else {
                _selectCondo(id);
              }
            },
          ),
        ),
        if (_selectedCondoId == condo['id']) ...[
          const SizedBox(height: 8),
          _usersSection(canManageRole: true, canResetPassword: true),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () =>
                _showRegisterUserDialog(fixedCondoId: condo['id'] as String),
            icon: const VadivamIcon(VadivamIcons.userPlus, size: 17),
            label: const Text('Cadastrar usuário neste condomínio'),
          ),
        ],
      ],
    ];
  }

  /// Lista de usuários de um papel (Porteiros ou Síndicos, só master).
  List<Widget> _roleListSection({
    required String title,
    required List<Map<String, dynamic>> users,
    required bool loading,
    required bool showRegister,
    String? fixedPapel,
  }) {
    return [
      Row(
        children: [
          Expanded(
            child: Text(
              '$title (${users.length})',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          if (showRegister)
            FilledButton.icon(
              onPressed: () => _showRegisterUserDialog(fixedPapel: fixedPapel),
              icon: const VadivamIcon(VadivamIcons.userPlus, size: 17),
              label: Text(
                fixedPapel == 'porteiro' ? 'Cadastrar porteiro' : 'Cadastrar',
              ),
            ),
        ],
      ),
      const SizedBox(height: 8),
      if (loading)
        const Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (users.isEmpty)
        const Text('Nenhum usuário com este papel ainda.')
      else
        Column(
          children: [
            for (final user in users)
              _userTile(user, canManageRole: true, canResetPassword: true),
          ],
        ),
    ];
  }

  List<Widget> _condoAdminSection() {
    // Quando vem de Ajustes > Porteiros, mostra só os porteiros do
    // condomínio (com botão de cadastrar porteiro); senão, todos os
    // usuários (com botão de cadastrar morador).
    final showingPorteiros = _section == AdminSection.porteiros;
    final users = showingPorteiros
        ? _users.where((u) => (u['papel'] as String?) == 'porteiro').toList()
        : _users;
    return [
      Card(
        child: ListTile(
          leading: VadivamIcon(VadivamIcons.building,
            color: _azulTexto(context),
size: 20
          ),
          title: Text(_ownCondoName ?? 'Seu condomínio'),
          subtitle: Text('Código de convite: ${_ownCondoCode ?? '-'}'),
        ),
      ),
      const SizedBox(height: 16),
      Row(
        children: [
          Expanded(
            child: Text(
              showingPorteiros
                  ? 'Porteiros do condomínio (${users.length})'
                  : 'Usuários do condomínio (${users.length})',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          FilledButton.icon(
            onPressed: () => _showRegisterUserDialog(
              fixedCondoId: RoleService().condominioId,
              fixedPapel: showingPorteiros ? 'porteiro' : 'morador',
            ),
            icon: const VadivamIcon(VadivamIcons.userPlus, size: 17),
            label: Text(
              showingPorteiros ? 'Cadastrar porteiro' : 'Cadastrar morador',
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      _usersList(users, canManageRole: false, canResetPassword: true),
    ];
  }

  Widget _usersList(
    List<Map<String, dynamic>> users, {
    required bool canManageRole,
    required bool canResetPassword,
  }) {
    if (_loadingUsers) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (users.isEmpty) {
      return const Text('Nenhum usuário vinculado a este condomínio.');
    }
    return Column(
      children: [
        for (final user in users)
          _userTile(
            user,
            canManageRole: canManageRole,
            canResetPassword: canResetPassword,
          ),
      ],
    );
  }

  Widget _usersSection({
    required bool canManageRole,
    required bool canResetPassword,
  }) {
    return _usersList(
      _users,
      canManageRole: canManageRole,
      canResetPassword: canResetPassword,
    );
  }

  Widget _userTile(
    Map<String, dynamic> user, {
    required bool canManageRole,
    required bool canResetPassword,
  }) {
    final papel = UserRole.fromString(user['papel'] as String?);
    final name =
        '${(user['nome'] as String? ?? '').trim()} ${(user['sobrenome'] as String? ?? '').trim()}'
            .trim();
    final codigo = user['codigo'] as int?;
    final condoName = _condoNames[user['condominio_id'] as String?];
    final subtitle = [
      papel.label,
      if (codigo != null) 'Código $codigo',
      if (condoName != null) condoName,
    ].join(' • ');
    final actions = _userActions(
      user,
      papel: papel,
      canManageRole: canManageRole,
      canResetPassword: canResetPassword,
    );
    // Nome + subtítulo com largura total em cima; ações numa linha
    // abaixo (Wrap), sem coluna estreita de trailing — com a fonte
    // aumentada o nome não quebra mais letra por letra.
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const VadivamIcon(VadivamIcons.user, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name.isEmpty ? 'Sem nome' : name,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: actions,
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Ações do card de usuário: redefinir senha, Tornar admin /
  /// Remover admin e excluir (só porteiro). Devolve a lista de
  /// widgets para a linha de ações abaixo do nome.
  List<Widget> _userActions(
    Map<String, dynamic> user, {
    required UserRole papel,
    required bool canManageRole,
    required bool canResetPassword,
  }) {
    // O master nunca é rebaixado, não tem a senha redefinida por
    // aqui nem é excluído por aqui.
    if (papel == UserRole.adminMaster) return [];
    final userId = user['id'] as String;
    final actions = <Widget>[];
    if (canResetPassword) {
      // Contas antigas (era Firebase) não existem no Supabase Auth:
      // não há senha para redefinir. Mostra o porquê em vez do botão.
      if (_isSupabaseAccountId(userId)) {
        actions.add(
          IconButton(
            icon: const VadivamIcon(VadivamIcons.keyRound, size: 20),
            tooltip: 'Redefinir senha',
            onPressed: () async {
              if (await _showResetPasswordDialog(user) &&
                  context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Senha temporária definida. Avise o usuário e peça '
                      'para trocar a senha no Perfil.',
                    ),
                    duration: Duration(seconds: 5),
                  ),
                );
              }
            },
          ),
        );
      } else {
        actions.add(
          IconButton(
            icon: const VadivamIcon(VadivamIcons.userX, size: 20),
            tooltip: 'Conta antiga',
            onPressed: () => _showLegacyAccountDialog(user),
          ),
        );
      }
    }
    if (canManageRole) {
      if (papel == UserRole.adminCondominio) {
        // Remover o admin devolve o papel anterior (porteiro): o
        // síndico era porteiro antes de ser promovido. Rebaixar para
        // morador tirava a pessoa de todas as listas (Porteiros e
        // Síndicos filtram por papel; Moradores é outra tabela).
        actions.add(
          TextButton(
            onPressed: () => _setRole(user, UserRole.porteiro),
            child: const Text('Remover admin'),
          ),
        );
      } else {
        actions.add(
          TextButton(
            onPressed: () => _setRole(user, UserRole.adminCondominio),
            child: const Text('Tornar admin'),
          ),
        );
      }
    }
    // Excluir: só porteiros (síndicos e master não têm excluir
    // aqui; moradores, nunca). Só quem pode gerenciar papéis vê o
    // botão — a RPC também barra quem não é master, mas o botão não
    // deve aparecer para o síndico. Apaga só o perfil/login; o
    // histórico de encomendas fica.
    if (canManageRole && papel == UserRole.porteiro) {
      actions.add(
        TextButton.icon(
          onPressed: () => _showDeleteUserDialog(user),
          icon: const VadivamIcon(VadivamIcons.trash, size: 15),
          label: const Text('Excluir'),
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
        ),
      );
    }
    return actions;
  }
}

/// Diálogo para cadastrar um usuário (síndico/master): nome + senha
/// inicial (+ confirmação). O usuário ganha o próximo código
/// sequencial do condomínio automaticamente. [fixedCondoId] trava o
/// condomínio (síndico); sem ele, o master escolhe numa lista.
/// [fixedPapel] trava o papel; sem ele, mostra os ChoiceChips
/// porteiro/morador. Devolve o código gerado.
class _RegisterUserDialog extends StatefulWidget {
  final String? fixedCondoId;
  final String? fixedPapel;
  final List<Map<String, dynamic>> condos;

  const _RegisterUserDialog({
    this.fixedCondoId,
    this.fixedPapel,
    required this.condos,
  });

  @override
  State<_RegisterUserDialog> createState() => _RegisterUserDialogState();
}

class _RegisterUserDialogState extends State<_RegisterUserDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  String? _selectedCondoId;
  String? _papel;
  bool _isLoading = false;
  bool _passwordVisible = false;
  String? _errorMessage;
  int? _createdCode;

  @override
  void initState() {
    super.initState();
    _selectedCondoId = widget.fixedCondoId;
    _papel = widget.fixedPapel;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final condoId = _selectedCondoId;
    if (condoId == null) {
      setState(() => _errorMessage = 'Escolha o condomínio');
      return;
    }
    if (_papel == null) {
      setState(() => _errorMessage = 'Escolha se é porteiro ou morador');
      return;
    }
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final codigo = await AuthService().signUpWithCode(
        condoId: condoId,
        nome: _nameController.text.trim(),
        senha: _passwordController.text,
        papel: _papel!,
        useSecondaryInstance: true,
      );
      if (!mounted) return;
      setState(() {
        _createdCode = codigo;
        _isLoading = false;
      });
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceAll('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final created = _createdCode != null;
    return AlertDialog(
      title: Text(created ? 'Usuário criado!' : 'Cadastrar usuário'),
      scrollable: true,
      content: created ? _successView() : _formView(),
      actions: created
          ? [
              FilledButton(
                onPressed: () => Navigator.of(context).pop(_createdCode),
                child: const Text('Concluir'),
              ),
            ]
          : [
              TextButton(
                onPressed: _isLoading
                    ? null
                    : () => Navigator.of(context).pop(),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: _isLoading ? null : _submit,
                child: _isLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Cadastrar'),
              ),
            ],
    );
  }

  Widget _successView() {
    final code = _createdCode!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Anote o código do usuário — ele vai entrar com ele, junto com a senha:',
        ),
        const SizedBox(height: 16),
        Center(
          child: Text(
            '$code',
            style: const TextStyle(fontSize: 48, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: '$code'));
            if (context.mounted) {
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(const SnackBar(content: Text('Código copiado!')));
            }
          },
          icon: const VadivamIcon(VadivamIcons.copy, size: 15),
          label: const Text('Copiar código'),
        ),
      ],
    );
  }

  Widget _formView() {
    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_errorMessage != null)
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 16),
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
              child: Text(
                _errorMessage!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                    ),
              ),
            ),
          if (widget.fixedCondoId == null) ...[
            DropdownButtonFormField<String>(
              value: _selectedCondoId,
              decoration: const InputDecoration(
                labelText: 'Condomínio *',
                prefixIcon: VadivamIcon(VadivamIcons.building, size: 20),
              ),
              items: [
                for (final condo in widget.condos)
                  DropdownMenuItem<String>(
                    value: condo['id'] as String,
                    child: Text((condo['nome'] as String?) ?? 'Sem nome'),
                  ),
              ],
              onChanged: (value) => setState(() => _selectedCondoId = value),
              validator: (value) =>
                  value == null ? 'Escolha o condomínio' : null,
            ),
            const SizedBox(height: 16),
          ],
          TextFormField(
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Nome completo *',
              hintText: 'Ex: João Silva Santos',
              prefixIcon: VadivamIcon(VadivamIcons.user, size: 20),
            ),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Informe o nome completo';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _passwordController,
            obscureText: !_passwordVisible,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: 'Senha inicial *',
              hintText: 'Mínimo 6 caracteres',
              prefixIcon: const VadivamIcon(VadivamIcons.keyRound, size: 20),
              suffixIcon: IconButton(
                icon: VadivamIcon(
                  _passwordVisible
                      ? VadivamIcons.eyeOff
                      : VadivamIcons.eye,
                  size: 20
                ),
                onPressed: () =>
                    setState(() => _passwordVisible = !_passwordVisible),
              ),
            ),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Informe uma senha inicial';
              }
              if (value.length < 6) {
                return 'A senha deve ter no mínimo 6 caracteres';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _confirmPasswordController,
            obscureText: true,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _submit(),
            decoration: const InputDecoration(
              labelText: 'Confirmar senha *',
              prefixIcon: VadivamIcon(VadivamIcons.keyRound, size: 20),
            ),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Confirme a senha';
              }
              if (value != _passwordController.text) {
                return 'As senhas não coincidem';
              }
              return null;
            },
          ),
          if (widget.fixedPapel == null) ...[
            const SizedBox(height: 20),
            Text(
              'Papel *',
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    label: const Text('Porteiro'),
                    avatar: const VadivamIcon(VadivamIcons.shield, size: 15),
                    selected: _papel == 'porteiro',
                    onSelected: (_) => setState(() => _papel = 'porteiro'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ChoiceChip(
                    label: const Text('Morador'),
                    avatar: const VadivamIcon(VadivamIcons.house, size: 15),
                    selected: _papel == 'morador',
                    onSelected: (_) => setState(() => _papel = 'morador'),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Text(
            'O usuário entra com o código gerado + esta senha. Avise os dois a ele.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        ],
      ),
    );
  }
}

/// Diálogo para redefinir a senha de um usuário (síndico/master):
/// define uma senha temporária — o usuário entra com ela e troca
/// depois no Perfil.
class _ResetPasswordDialog extends StatefulWidget {
  final String userId;
  final String userName;

  const _ResetPasswordDialog({required this.userId, required this.userName});

  @override
  State<_ResetPasswordDialog> createState() => _ResetPasswordDialogState();
}

class _ResetPasswordDialogState extends State<_ResetPasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _isLoading = false;
  bool _passwordVisible = false;
  String? _errorMessage;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      await AuthService().resetUserPassword(
        userId: widget.userId,
        newPassword: _passwordController.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceAll('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Redefinir senha de ${widget.userName}'),
      scrollable: true,
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_errorMessage != null)
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 16),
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
                child: Text(
                  _errorMessage!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.error,
                      ),
                ),
              ),
            TextFormField(
              controller: _passwordController,
              obscureText: !_passwordVisible,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: 'Senha temporária *',
                hintText: 'Mínimo 6 caracteres',
                prefixIcon: const VadivamIcon(VadivamIcons.keyRound, size: 20),
                suffixIcon: IconButton(
                  icon: VadivamIcon(
                    _passwordVisible
                        ? VadivamIcons.eyeOff
                        : VadivamIcons.eye,
                    size: 20
                  ),
                  onPressed: () =>
                      setState(() => _passwordVisible = !_passwordVisible),
                ),
              ),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Informe a senha temporária';
                }
                if (value.length < 6) {
                  return 'A senha deve ter no mínimo 6 caracteres';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _confirmPasswordController,
              obscureText: true,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              decoration: const InputDecoration(
                labelText: 'Confirmar senha *',
                prefixIcon: VadivamIcon(VadivamIcons.keyRound, size: 20),
              ),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Confirme a senha';
                }
                if (value != _passwordController.text) {
                  return 'As senhas não coincidem';
                }
                return null;
              },
            ),
            const SizedBox(height: 8),
            Text(
              'Avise a senha ao usuário e peça para ele trocar no Perfil depois.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isLoading ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _isLoading ? null : _submit,
          child: _isLoading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Redefinir'),
        ),
      ],
    );
  }
}

/// Diálogo de exclusão de condomínio (só master): busca as
/// contagens pela RPC contagem_condominio (jsonb {moradores,
/// protocolos, usuarios, notificacoes}), mostra o que será apagado
/// e exige digitar CONFIRMAR. Ao confirmar, chama a RPC
/// delete_condominio, que apaga o condomínio e todos os dados dele
/// e já registra na auditoria (nada é logado no cliente).
/// Devolve true quando excluiu.
class _DeleteCondominiumDialog extends StatefulWidget {
  final String condoId;
  final String condoName;

  const _DeleteCondominiumDialog({
    required this.condoId,
    required this.condoName,
  });

  @override
  State<_DeleteCondominiumDialog> createState() =>
      _DeleteCondominiumDialogState();
}

class _DeleteCondominiumDialogState extends State<_DeleteCondominiumDialog> {
  final _confirmController = TextEditingController();
  bool _loadingCounts = true;
  bool _deleting = false;
  Map<String, dynamic>? _counts;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadCounts();
  }

  @override
  void dispose() {
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _loadCounts() async {
    try {
      final raw = await SupabaseService().client.rpc(
        'contagem_condominio',
        params: {'p_condominio_id': widget.condoId},
      );
      final map = raw is Map<String, dynamic>
          ? raw
          : raw is Map
              ? Map<String, dynamic>.from(raw)
              : <String, dynamic>{};
      if (!mounted) return;
      setState(() {
        _counts = map;
        _loadingCounts = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage =
            'Não foi possível carregar o que será apagado. Tente novamente.';
        _loadingCounts = false;
      });
    }
  }

  int _count(String key) =>
      (_counts?[key] as num?)?.toInt() ?? 0;

  Future<void> _delete() async {
    setState(() {
      _deleting = true;
      _errorMessage = null;
    });
    try {
      await SupabaseService().client.rpc(
        'delete_condominio',
        params: {'p_condominio_id': widget.condoId},
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on PostgrestException catch (e) {
      // Mostra o erro real do banco (ex.: PGRST202 função não
      // encontrada, 42883, 'sem permissao') em vez de engolir tudo
      // numa mensagem genérica — sem ele não dá para diagnosticar.
      debugPrint('delete_condominio falhou: $e');
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Não foi possível excluir o condomínio.'
            ' (${e.code ?? ''} ${e.message})';
        _deleting = false;
      });
    } catch (e) {
      debugPrint('delete_condominio falhou: $e');
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Não foi possível excluir o condomínio. ($e)';
        _deleting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final confirmed = _confirmController.text == 'CONFIRMAR';
    return AlertDialog(
      title: const Text('Excluir condomínio'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Excluir "${widget.condoName}" apagará o condomínio e '
            'TODOS os dados dele. Esta ação não pode ser desfeita.',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 16),
          if (_loadingCounts)
            const Center(child: CircularProgressIndicator())
          else if (_counts != null) ...[
            Text('• ${_count('moradores')} moradores'),
            Text('• ${_count('protocolos')} encomendas'),
            Text('• ${_count('usuarios')} usuários'),
            Text('• ${_count('notificacoes')} notificações'),
          ],
          if (_errorMessage != null) ...[
            const SizedBox(height: 12),
            Text(
              _errorMessage!,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 16),
          TextField(
            controller: _confirmController,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'Digite CONFIRMAR para excluir',
              hintText: 'CONFIRMAR',
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed:
              _deleting ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _deleting || _loadingCounts || !confirmed
              ? null
              : _delete,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.error,
          ),
          child: _deleting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Excluir condomínio'),
        ),
      ],
    );
  }
}

/// Diálogo de exclusão de porteiro: exige digitar CONFIRMAR. Ao
/// confirmar, chama a RPC delete_usuario, que apaga só o
/// perfil/login (o histórico de encomendas fica) e já registra na
/// auditoria (nada é logado no cliente). Devolve true quando excluiu.
class _DeleteUserDialog extends StatefulWidget {
  final String userId;
  final String userName;

  const _DeleteUserDialog({required this.userId, required this.userName});

  @override
  State<_DeleteUserDialog> createState() => _DeleteUserDialogState();
}

class _DeleteUserDialogState extends State<_DeleteUserDialog> {
  final _confirmController = TextEditingController();
  bool _deleting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    setState(() {
      _deleting = true;
      _errorMessage = null;
    });
    try {
      await SupabaseService().client.rpc(
        'delete_usuario',
        params: {'p_user_id': widget.userId},
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on PostgrestException catch (e) {
      // Mostra o erro real do banco (ex.: PGRST202 função não
      // encontrada, 42883, 'sem permissao') em vez de engolir tudo
      // numa mensagem genérica — sem ele não dá para diagnosticar.
      debugPrint('delete_usuario falhou: $e');
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Não foi possível excluir o porteiro.'
            ' (${e.code ?? ''} ${e.message})';
        _deleting = false;
      });
    } catch (e) {
      debugPrint('delete_usuario falhou: $e');
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Não foi possível excluir o porteiro. ($e)';
        _deleting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final confirmed = _confirmController.text == 'CONFIRMAR';
    return AlertDialog(
      title: const Text('Excluir porteiro'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Excluir "${widget.userName}" apagará o perfil e o login '
            'dele. O histórico de encomendas fica registrado.',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          const Text('Esta ação não pode ser desfeita.'),
          if (_errorMessage != null) ...[
            const SizedBox(height: 12),
            Text(
              _errorMessage!,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 16),
          TextField(
            controller: _confirmController,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'Digite CONFIRMAR para excluir',
              hintText: 'CONFIRMAR',
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed:
              _deleting ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _deleting || !confirmed ? null : _delete,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.error,
          ),
          child: _deleting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Excluir porteiro'),
        ),
      ],
    );
  }
}
