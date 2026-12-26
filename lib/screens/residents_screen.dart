import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../config/app_theme.dart';
import '../models/resident.dart';
import '../models/delivery_proof.dart';
import '../services/role_service.dart';
import '../services/supabase_service.dart';
import '../services/delivery_service.dart';
import '../utils/text_normalize.dart';
import '../widgets/load_error_state.dart';
import '../widgets/resident_card.dart';
import '../widgets/resident_register_popup.dart';

class ResidentsScreen extends StatefulWidget {
  final ValueListenable<int>? refreshNotifier;
  final VoidCallback? onOpenDrawer;

  const ResidentsScreen({super.key, this.refreshNotifier, this.onOpenDrawer});

  @override
  State<ResidentsScreen> createState() => _ResidentsScreenState();
}

class _ResidentsScreenState extends State<ResidentsScreen> {
  List<Resident> _residents = [];
  bool _isLoading = true;
  String _searchQuery = '';

  /// R5: a lista falhou ao carregar (sem rede, por ex.) — mostra
  /// erro com retry em vez de lista vazia.
  bool _loadError = false;

  /// S2: só o admin edita/exclui moradores (a 010 restringe UPDATE
  /// e DELETE de moradores a admin; o porteiro continua podendo
  /// cadastrar, definir PIN e gerenciar autorizados).
  bool get _isAdmin => RoleService().isAdmin;

  /// Encomendas aguardando retirada por morador (morador_id -> qtd).
  Map<String, int> _pendingByResident = {};

  @override
  void initState() {
    super.initState();
    widget.refreshNotifier?.addListener(_onRefreshRequested);
    _loadResidents();
  }

  @override
  void dispose() {
    widget.refreshNotifier?.removeListener(_onRefreshRequested);
    super.dispose();
  }

  void _onRefreshRequested() {
    if (mounted) _loadResidents();
  }

  Future<void> _loadResidents() async {
    setState(() {
      _isLoading = true;
      _loadError = false;
    });
    try {
      final supabase = SupabaseService();
      // P1: o selo "N pendentes" por morador vinha de um getPackages()
      // que baixava o condomínio inteiro; agora é uma RPC de contagem
      // (009), com fallback para o caminho antigo sem o SQL.
      final results = await Future.wait([
        supabase.getResidents(
          // Postel (item 10): busca sem acento — "João" acha "Joao"
          // e vice-versa; o utilitário tira acentos e baixa a caixa.
          searchQuery: _searchQuery.isEmpty
              ? null
              : TextNormalize.noAccents(_searchQuery),
        ),
        supabase.getPackageCountsByResident(),
      ]);
      final residents = results[0] as List<Resident>;
      final counts =
          results[1] as Map<String, ({int total, int pendentes})>;
      final pendingByResident = <String, int>{
        for (final entry in counts.entries) entry.key: entry.value.pendentes,
      };
      setState(() {
        _residents = residents;
        _pendingByResident = pendingByResident;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
        _loadError = true;
      });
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
        _residents = [resident, ..._residents];
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Morador cadastrado com sucesso!'),
            backgroundColor: AppColors.marrom,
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

  Future<void> _setResidentPin(Resident resident) async {
    final ctrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('PIN de retirada — ${resident.name}'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'PIN de 4 dígitos usado como alternativa de segurança na retirada. '
                'Compartilhe apenas com o morador (ou configure com ele na portaria).',
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: ctrl,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 4,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                ],
                decoration: const InputDecoration(
                  labelText: 'Novo PIN (4 dígitos)',
                  prefixIcon: Icon(Icons.lock_outline_rounded),
                  counterText: '',
                ),
                validator: (v) =>
                    (v == null || v.length != 4) ? 'Informe 4 dígitos' : null,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.of(ctx).pop(true);
              }
            },
            child: const Text('Salvar PIN'),
          ),
        ],
      ),
    );
    if (ok == true) {
      try {
        await DeliveryService().savePin(resident.id, ctrl.text.trim());
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('PIN salvo com segurança (hash SHA-256).'),
            backgroundColor: AppColors.marrom,
          ),
        );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Erro: $e')));
      }
    }
    ctrl.dispose();
  }

  Future<void> _manageAuthorized(Resident resident) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AuthorizedSheet(resident: resident),
    );
  }

  void _editResident(Resident resident) {
    showDialog(
      context: context,
      builder: (context) => _EditResidentDialog(
        resident: resident,
        onUpdated: (updated) {
          setState(() {
            final index = _residents.indexWhere((r) => r.id == updated.id);
            if (index >= 0) {
              _residents[index] = updated;
            }
          });
        },
      ),
    );
  }

  Future<void> _deleteResident(Resident resident) async {
    // S2: só o admin exclui moradores (o botão já não aparece para
    // o porteiro, mas a trava vale também aqui).
    if (!_isAdmin) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Só o síndico ou o master pode excluir moradores.'),
        ),
      );
      return;
    }

    // R3: checa ANTES — moradores com encomendas não podem ser
    // excluídos (as FKs de protocolos/notificacoes não têm
    // ON DELETE) e o erro do banco não explicava isso.
    int total;
    try {
      total = await SupabaseService().countPackagesByResident(resident.id);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não foi possível verificar as encomendas do morador. '
            'Verifique a conexão e tente novamente.',
          ),
        ),
      );
      return;
    }
    if (!mounted) return;
    if (total > 0) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Não é possível excluir'),
          content: Text(
            'Este morador tem $total encomenda${total == 1 ? '' : 's'} '
            'registrada${total == 1 ? '' : 's'} — exclua ou arquive as '
            'encomendas primeiro.',
            style: AppText.tabular(Theme.of(context).textTheme.bodyMedium),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Entendi'),
            ),
          ],
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir Morador'),
        content: Text(
          'Deseja excluir "${resident.fullName}"? Esta ação não pode ser desfeita.',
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

    try {
      final supabase = SupabaseService();
      await supabase.deleteResident(resident.id);
      setState(() {
        _residents.removeWhere((r) => r.id == resident.id);
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Morador excluído'),
            backgroundColor: AppColors.marrom,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao excluir: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.menu_rounded),
          onPressed: widget.onOpenDrawer,
          tooltip: "Menu",
        ),
        title: const Text('Moradores'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Buscar morador...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        onPressed: () {
                          setState(() => _searchQuery = '');
                          _loadResidents();
                        },
                        icon: const Icon(Icons.clear),
                      )
                    : null,
              ),
              onChanged: (value) {
                _searchQuery = value;
                _loadResidents();
              },
            ),
          ),
          Expanded(
            child: _isLoading
                ? const _ResidentsSkeleton()
                : _loadError
                    ? LoadErrorState(
                        message:
                            'Não foi possível carregar os moradores. '
                            'Verifique a conexão e tente novamente.',
                        onRetry: _loadResidents,
                      )
                    : _residents.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Column(
                            children: [
                              Icon(Icons.people_outline,
                                  size: 64,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant),
                              const SizedBox(height: 16),
                              Text(
                                _searchQuery.isEmpty
                                    ? 'Nenhum morador cadastrado'
                                    : 'Nenhum resultado para "$_searchQuery"',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyLarge
                                    ?.copyWith(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant),
                              ),
                              if (_searchQuery.isEmpty) ...[
                                const SizedBox(height: 12),
                                FilledButton.icon(
                                  onPressed: _showRegisterResident,
                                  icon: const Icon(Icons.add),
                                  label:
                                      const Text('Cadastrar Primeiro Morador'),
                                ),
                              ],
                            ],
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: _residents.length,
                        itemBuilder: (context, index) {
                          final resident = _residents[index];
                          return _StaggeredItem(
                            index: index,
                            child: ResidentCard(
                              resident: resident,
                              pendingCount:
                                  _pendingByResident[resident.id] ?? 0,
                              // S2: editar/excluir moradores é só para
                              // admin (o menu some para o porteiro).
                              onEdit: _isAdmin
                                  ? () => _editResident(resident)
                                  : null,
                              onDelete: _isAdmin
                                  ? () => _deleteResident(resident)
                                  : null,
                              onSetPin: () => _setResidentPin(resident),
                              onAuthorized: () => _manageAuthorized(resident),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showRegisterResident,
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _EditResidentDialog extends StatefulWidget {
  final Resident resident;
  final Function(Resident) onUpdated;

  const _EditResidentDialog({
    required this.resident,
    required this.onUpdated,
  });

  @override
  State<_EditResidentDialog> createState() => _EditResidentDialogState();
}

class _EditResidentDialogState extends State<_EditResidentDialog> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late TextEditingController _surnameController;
  late TextEditingController _blockController;
  late TextEditingController _apartmentController;
  late TextEditingController _whatsappController;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.resident.name);
    _surnameController = TextEditingController(text: widget.resident.surname);
    _blockController = TextEditingController(text: widget.resident.block);
    _apartmentController =
        TextEditingController(text: widget.resident.apartment);
    // Normalize WhatsApp to always have +55 prefix for Brazil
    final raw = widget.resident.whatsapp ?? '';
    final cleaned = raw.replaceAll(RegExp(r'[^\d]'), '');
    final normalized = cleaned.isEmpty
        ? ''
        : cleaned.startsWith('55')
            ? '+$cleaned'
            : '+55$cleaned';
    _whatsappController = TextEditingController(text: normalized);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _surnameController.dispose();
    _blockController.dispose();
    _apartmentController.dispose();
    _whatsappController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final supabase = SupabaseService();
      final updated = await supabase.updateResident(widget.resident.id, {
        'nome': _nameController.text.trim(),
        'sobrenome': _surnameController.text.trim(),
        'bloco': _blockController.text.trim(),
        'apartamento': _apartmentController.text.trim(),
        'whatsapp': _whatsappController.text.trim(),
      });

      widget.onUpdated(updated);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Editar Morador'),
      content: SizedBox(
        width: MediaQuery.of(context).size.width * 0.9,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _nameController,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(labelText: 'Nome'),
                        validator: (v) =>
                            (v == null || v.isEmpty) ? 'Obrigatório' : null,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _surnameController,
                        textCapitalization: TextCapitalization.words,
                        decoration:
                            const InputDecoration(labelText: 'Sobrenome'),
                        validator: (v) =>
                            (v == null || v.isEmpty) ? 'Obrigatório' : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _blockController,
                        decoration: const InputDecoration(labelText: 'Bloco'),
                        validator: (v) =>
                            (v == null || v.isEmpty) ? 'Obrigatório' : null,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _apartmentController,
                        decoration: const InputDecoration(labelText: 'Apto'),
                        validator: (v) =>
                            (v == null || v.isEmpty) ? 'Obrigatório' : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _whatsappController,
                  decoration:
                      const InputDecoration(labelText: 'WhatsApp (opcional)'),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _isLoading ? null : _save,
          child: _isLoading
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white),
                )
              : const Text('Salvar'),
        ),
      ],
    );
  }
}

/// Gerencia pessoas autorizadas a retirar encomendas em nome do morador.
class _AuthorizedSheet extends StatefulWidget {
  final Resident resident;
  const _AuthorizedSheet({required this.resident});

  @override
  State<_AuthorizedSheet> createState() => _AuthorizedSheetState();
}

class _AuthorizedSheetState extends State<_AuthorizedSheet> {
  final _service = DeliveryService();
  List<AuthorizedPerson> _people = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await _service.getAuthorizedPeople(widget.resident.id);
    if (!mounted) return;
    setState(() {
      _people = list;
      _loading = false;
    });
  }

  Future<void> _add() async {
    final nome = TextEditingController();
    final parentesco = TextEditingController();
    final telefone = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Autorizar retirada'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nome,
              decoration: const InputDecoration(
                labelText: 'Nome *',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: parentesco,
              decoration: const InputDecoration(
                labelText: 'Parentesco (ex.: filho, cônjuge)',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: telefone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Telefone (opcional)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Autorizar'),
          ),
        ],
      ),
    );
    if (ok == true && nome.text.trim().isNotEmpty) {
      await _service.addAuthorizedPerson(
        residentId: widget.resident.id,
        nome: nome.text.trim(),
        parentesco:
            parentesco.text.trim().isEmpty ? null : parentesco.text.trim(),
        telefone: telefone.text.trim().isEmpty ? null : telefone.text.trim(),
      );
      _load();
    }
    nome.dispose();
    parentesco.dispose();
    telefone.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.7,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 12),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.outline,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Autorizados a retirar — ${widget.resident.fullName}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _people.isEmpty
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'Nenhuma pessoa autorizada cadastrada.\n'
                            'Use o botão abaixo para autorizar.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    : ListView.builder(
                        itemCount: _people.length,
                        itemBuilder: (ctx, i) {
                          final p = _people[i];
                          return ListTile(
                            leading: const Icon(Icons.verified_user_outlined),
                            title: Text(p.nome),
                            subtitle: Text([
                              if (p.parentesco != null &&
                                  p.parentesco!.isNotEmpty)
                                p.parentesco!,
                              if (p.telefone != null && p.telefone!.isNotEmpty)
                                p.telefone!,
                            ].join(' • ')),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () async {
                                await _service.removeAuthorizedPerson(p.id);
                                _load();
                              },
                            ),
                          );
                        },
                      ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton.icon(
              onPressed: _add,
              style: FilledButton.styleFrom(
                minimumSize: const Size(double.infinity, 48),
              ),
              icon: const Icon(Icons.person_add_alt_1_outlined),
              label: const Text('Adicionar autorizado'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Entrada em cascata sutil (item 6): fade + subida de 10dp.
/// Duração base 150ms + 35ms por índice, limitada aos 10 primeiros
/// itens — não atrasa a rolagem. TweenAnimationBuilder, sem
/// controller e sem dependência nova.
class _StaggeredItem extends StatelessWidget {
  final int index;
  final Widget child;

  const _StaggeredItem({required this.index, required this.child});

  @override
  Widget build(BuildContext context) {
    final step = index > 9 ? 9 : index;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 150 + step * 35),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 10 * (1 - value)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

/// Skeleton estático (item 10): caixa cinza no lugar do conteúdo
/// enquanto carrega. Sem animação/shimmer — sem dependência nova.
class _SkeletonBox extends StatelessWidget {
  final double? width;
  final double height;
  final double radius;

  const _SkeletonBox({this.width, required this.height, this.radius = 8});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// Skeleton da lista de moradores (item 10): 6 cartões no formato
/// do ResidentCard (avatar + 2 linhas) enquanto carrega. Só aparece
/// com `_isLoading`; sem rede continua caindo no `LoadErrorState`
/// com "Tentar novamente" (R5 preservado).
class _ResidentsSkeleton extends StatelessWidget {
  const _ResidentsSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: 6,
      itemBuilder: (context, index) => const Padding(
        padding: EdgeInsets.only(bottom: 8),
        child: _ResidentSkeletonCard(),
      ),
    );
  }
}

class _ResidentSkeletonCard extends StatelessWidget {
  const _ResidentSkeletonCard();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final cardColor =
        Theme.of(context).cardTheme.color ?? colorScheme.surface;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outline),
      ),
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 16),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SkeletonBox(width: 160, height: 16),
                SizedBox(height: 8),
                _SkeletonBox(width: 200, height: 12),
                SizedBox(height: 8),
                _SkeletonBox(width: 140, height: 12),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
