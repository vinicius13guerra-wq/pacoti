import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:icons_d2/vadivam.dart';
import '../config/app_theme.dart';
import '../models/resident.dart';
import '../services/package_summary.dart';
import '../services/role_service.dart';
import '../services/supabase_service.dart';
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

  /// S2 (1.0.35+36, item 1): só o admin exclui moradores; editar
  /// é para todos os papéis (a 023 libera UPDATE de moradores
  /// para porteiro + admins do próprio condomínio).
  /// Task 13 (1.0.36+37): PIN do morador e autorizados não
  /// existem mais — o porteiro só cadastra e edita.
  /// Task 8 (1.0.38+39): normalizado para
  /// [RoleService.canDeleteResidents] — o porteiro passou a excluir
  /// PACOTES, mas excluir morador continua só admin.
  bool get _canDeleteResidents => RoleService().canDeleteResidents;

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
        PackageSummary.loadCountsByResident(),
      ]);
      final residents = results[0] as List<Resident>;
      final counts =
          results[1] as Map<String, ({int total, int pendentes})>;
      final pendingByResident = PackageSummary.pendingByResident(counts);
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
    if (!_canDeleteResidents) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Só o síndico ou o master pode excluir moradores.'),
        ),
      );
      return;
    }

    // Item 8 (1.0.30+31): a regra mudou — só encomenda PENDENTE
    // barra a exclusão. As entregues ficam no histórico, sem o
    // morador vinculado (SQL 013; sem ele, a exclusão falha na FK
    // e o erro real aparece no aviso).
    int pending;
    try {
      pending = await SupabaseService().countPendingByResident(resident.id);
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
    if (pending > 0) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Não é possível excluir'),
          content: Text(
            'Este morador tem $pending encomenda${pending == 1 ? '' : 's'} '
            'pendente${pending == 1 ? '' : 's'} aguardando retirada — '
            'entregue ${pending == 1 ? 'a encomenda' : 'as encomendas'} primeiro.',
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
          'Deseja excluir "${resident.fullName}"? Esta ação não pode ser desfeita. '
          'O histórico das encomendas já entregues fica registrado, sem o morador vinculado.',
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
          icon: const VadivamIcon(VadivamIcons.menu, size: 20),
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
                // Adendo (1.0.40+41): a lupa seguia gigante no aparelho
                // mesmo com size 16 + slot 36×36 — causa raiz provada:
                // o slot prefixIcon envolve o ícone num ConstrainedBox
                // com o mínimo do prefixIconConstraints (36×36; sem
                // constraints o padrão é 48) e o RenderConstrainedBox
                // prende o SizedBox de 16 PARA CIMA até o mínimo, então
                // o glifo renderizava a 36dp (antes: 48dp). O Center
                // absorve o mínimo do slot e entrega constraints soltas
                // ao SizedBox, que fica em 16 e o glifo em 16. NÃO usar
                // prefixIconConstraints tight(16) — o ícone grudaria na
                // borda. As constraints 36×36 ficam: agora só definem
                // a largura do slot (o recuo do texto), não o glifo.
                prefixIcon: const Center(
                  child: VadivamIcon(VadivamIcons.search, size: 16),
                ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 36,
                  minHeight: 36,
                ),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        onPressed: () {
                          setState(() => _searchQuery = '');
                          _loadResidents();
                        },
                        icon: const VadivamIcon(VadivamIcons.x, size: 20),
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
                              VadivamIcon(VadivamIcons.usersRound,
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
                                  icon: const VadivamIcon(VadivamIcons.plus, size: 20),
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
                              // S2 (1.0.35+36, item 1): editar é para
                              // todos os papéis; só excluir é admin
                              // (o item Excluir some para o porteiro).
                              onEdit: () => _editResident(resident),
                              onDelete: _canDeleteResidents
                                  ? () => _deleteResident(resident)
                                  : null,
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showRegisterResident,
        child: const VadivamIcon(VadivamIcons.plus, size: 20),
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
    // Item 3 (1.0.32+33): exibe a máscara nacional "(31) 99999-9999"
    // e salva a forma canônica com 55 — o mesmo normalizador do
    // cadastro. Antes a edição remontava "+55..." com startsWith('55'),
    // que confundia DDD 55 com código do país.
    _whatsappController = TextEditingController(
      text: TextNormalize.formatWhatsapp(widget.resident.whatsapp ?? ''),
    );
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
        // Item 3: forma canônica com 55 (13 dígitos no celular),
        // igual à do cadastro — nunca "+55..." nem DDD cortado.
        'whatsapp':
            TextNormalize.normalizeWhatsapp(_whatsappController.text),
      });

      widget.onUpdated(updated);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao salvar: $e')),
        );
      }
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
                  keyboardType: TextInputType.phone,
                  decoration:
                      const InputDecoration(labelText: 'WhatsApp (opcional)'),
                  validator: (v) => TextNormalize.validateWhatsapp(v),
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

