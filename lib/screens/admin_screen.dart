import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../models/user_role.dart';
import '../services/admin_service.dart';
import '../services/role_service.dart';
import '../services/supabase_service.dart';

/// Área de administração (rota /admin, protegida por login):
/// - admin_master: vê todos os condomínios com os códigos de convite,
///   cria condomínio novo e, por condomínio, promove um usuário a
///   admin_condominio (ou rebaixa de volta a morador).
/// - admin_condominio: vê o código do seu condomínio e a lista de
///   usuários dele (somente leitura).
/// O drawer só mostra o acesso para quem tem o papel; os botões de
/// ação só existem na visão do master.
class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  bool _isLoading = true;
  String? _errorMessage;
  String? _ownCondoName;
  String? _ownCondoCode;

  List<Map<String, dynamic>> _condos = [];
  String? _selectedCondoId;
  List<Map<String, dynamic>> _users = [];
  bool _loadingUsers = false;

  final _nameController = TextEditingController();

  @override
  void initState() {
    super.initState();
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
      } else if (RoleService().isCondoAdmin) {
        final condo = await SupabaseService().getCurrentCondominium();
        _ownCondoName = condo?['nome'] as String?;
        _ownCondoCode = condo?['codigo_convite'] as String?;
        final condoId = RoleService().condominioId;
        if (condoId != null) {
          _users = await AdminService().getProfilesByCondominium(condoId);
        }
      }
    } catch (_) {
      _errorMessage = 'Não foi possível carregar os dados.';
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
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

  Future<void> _setRole(String userId, UserRole role) async {
    try {
      await AdminService().setUserRole(userId, role.value);
      if (_selectedCondoId != null) await _selectCondo(_selectedCondoId!);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não foi possível alterar o papel.')),
      );
    }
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
                  if (role == UserRole.adminMaster) ..._masterSection(),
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

  List<Widget> _masterSection() {
    return [
      // Criar condomínio (só o master vê esta tela).
      TextField(
        controller: _nameController,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.done,
        decoration: const InputDecoration(
          labelText: 'Nome do novo condomínio',
          hintText: 'Ex: Residencial das Flores',
          prefixIcon: Icon(Icons.apartment_outlined),
        ),
        onSubmitted: (_) => _createCondominium(),
      ),
      const SizedBox(height: 12),
      FilledButton.icon(
        onPressed: _createCondominium,
        icon: const Icon(Icons.add_business_rounded, size: 20),
        label: const Text('Criar condomínio'),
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
            leading: const Icon(
              Icons.apartment_rounded,
              color: AppColors.primary,
            ),
            title: Text((condo['nome'] as String?) ?? 'Sem nome'),
            subtitle: Text(
              'Código: ${(condo['codigo_convite'] as String?) ?? '-'}',
            ),
            trailing: Icon(
              _selectedCondoId == condo['id']
                  ? Icons.expand_less_rounded
                  : Icons.expand_more_rounded,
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
          _usersSection(canManage: true),
        ],
      ],
    ];
  }

  List<Widget> _condoAdminSection() {
    return [
      Card(
        child: ListTile(
          leading: const Icon(
            Icons.apartment_rounded,
            color: AppColors.primary,
          ),
          title: Text(_ownCondoName ?? 'Seu condomínio'),
          subtitle: Text('Código de convite: ${_ownCondoCode ?? '-'}'),
        ),
      ),
      const SizedBox(height: 16),
      Text(
        'Usuários do condomínio (${_users.length})',
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 8),
      _usersSection(canManage: false),
    ];
  }

  Widget _usersSection({required bool canManage}) {
    if (_loadingUsers) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_users.isEmpty) {
      return const Text('Nenhum usuário vinculado a este condomínio.');
    }
    return Column(
      children: [
        for (final user in _users)
          Card(
            child: ListTile(
              leading: const Icon(Icons.person_outlined),
              title: Text(
                '${(user['nome'] as String? ?? '').trim()} ${(user['sobrenome'] as String? ?? '').trim()}'
                    .trim(),
              ),
              subtitle: Text(
                UserRole.fromString(user['papel'] as String?).label,
              ),
              trailing: canManage ? _roleAction(user) : null,
            ),
          ),
      ],
    );
  }

  Widget? _roleAction(Map<String, dynamic> user) {
    final papel = UserRole.fromString(user['papel'] as String?);
    final userId = user['id'] as String;
    // O master nunca é rebaixado por aqui.
    if (papel == UserRole.adminMaster) return null;
    if (papel == UserRole.adminCondominio) {
      return TextButton(
        onPressed: () => _setRole(userId, UserRole.morador),
        child: const Text('Voltar a morador'),
      );
    }
    return TextButton(
      onPressed: () => _setRole(userId, UserRole.adminCondominio),
      child: const Text('Tornar admin'),
    );
  }
}
