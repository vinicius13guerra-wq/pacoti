import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../services/auth_service.dart';
import '../services/supabase_service.dart';
import '../models/package.dart';
import '../models/user_profile.dart';
import '../widgets/app_grid.dart';
import '../widgets/load_error_state.dart';
import '../widgets/package_card.dart';
import '../config/app_theme.dart';

class HomeScreen extends StatefulWidget {
  final ValueChanged<int>? onNavigateToTab;
  final ValueListenable<int>? refreshNotifier;
  final VoidCallback? onOpenDrawer;

  /// Item 4 (1.0.30+31): navegar ao Rastreio já com um filtro de
  /// status ('recebido' / 'entregue' / 'todos'). O MainScreen
  /// escuta e repassa à TrackingScreen.
  final ValueChanged<String>? onNavigateToTrackingWithFilter;

  const HomeScreen({
    super.key,
    this.onNavigateToTab,
    this.refreshNotifier,
    this.onOpenDrawer,
    this.onNavigateToTrackingWithFilter,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Package> _recentPackages = [];
  int _pendingCount = 0;
  int _deliveredCount = 0;
  int _residentsCount = 0;
  bool _isLoading = true;
  String? _firstName;

  /// Zeigarnik (item 16): pendências que pedem atenção sem abrir
  /// outra tela — encomendas aguardando retirada há 7+ dias e
  /// solicitações de senha aguardando aprovação do síndico.
  /// 0 = nada a mostrar (o card some).
  static const int _oldPendingDays = 7;
  int _oldPendingCount = 0;
  int _passwordRequestCount = 0;

  /// R5: os dados falharam ao carregar (sem rede, por ex.) — mostra
  /// erro com retry em vez de uma Home vazia.
  bool _loadError = false;

  @override
  void initState() {
    super.initState();
    widget.refreshNotifier?.addListener(_onRefreshRequested);
    _loadData();
  }

  @override
  void dispose() {
    widget.refreshNotifier?.removeListener(_onRefreshRequested);
    super.dispose();
  }

  /// Item 4 (1.0.30+31): abre o Rastreio com o filtro pedido; sem
  /// o callback (uso isolado da tela), cai no comportamento antigo
  /// (aba 2, filtro "todas").
  void _openTrackingWithFilter(String status) {
    final cb = widget.onNavigateToTrackingWithFilter;
    if (cb != null) {
      cb(status);
    } else {
      widget.onNavigateToTab?.call(2);
    }
  }

  void _onRefreshRequested() {
    if (mounted) _loadData();
  }

  Future<void> _loadData() async {
    if (_recentPackages.isEmpty && _pendingCount == 0 && _deliveredCount == 0) {
      setState(() => _isLoading = true);
    }

    try {
      final supabase = SupabaseService();
      // P1: contagens pela RPC (009) + só as 5 recentes — antes o
      // app baixava o condomínio inteiro (encomendas + moradores)
      // só para contar. Sem o SQL 009, cai para o caminho antigo.
      Map<String, int> summary;
      try {
        summary = await supabase.getPackageSummary();
      } catch (_) {
        summary = {};
      }
      final List<Package> recent;
      final UserProfile? profile;
      if (summary.isNotEmpty) {
        final results = await Future.wait([
          supabase.getPackages(limit: 5),
          supabase.getCurrentUserProfile(),
        ]);
        recent = results[0] as List<Package>;
        profile = results[1] as UserProfile?;
      } else {
        final results = await Future.wait([
          supabase.getPackages(),
          supabase.getResidents(),
          supabase.getCurrentUserProfile(),
        ]);
        final allPackages = results[0] as List<Package>;
        final residents = results[1] as List;
        profile = results[2] as UserProfile?;
        recent = allPackages.take(5).toList();
        summary = {
          'pendentes':
              allPackages.where((p) => p.status == 'recebido').length,
          'entregues':
              allPackages.where((p) => p.status == 'entregue').length,
          'moradores': residents.length,
        };
      }
      // Só o primeiro nome; sem nome no perfil, saudação genérica.
      final nome = profile?.nome.trim() ?? '';
      final greetingName =
          nome.isEmpty ? null : nome.split(RegExp(r'\s+')).first;

      // Zeigarnik (item 16): as contagens de pendência. Falha aqui
      // não derruba a Home: cada contagem cai para 0 e o card some.
      final pendingCounts = await Future.wait<int>([
        _countOldPending(),
        _countPasswordRequests(),
      ]);

      if (!mounted) return;
      setState(() {
        _pendingCount = summary['pendentes'] ?? 0;
        _deliveredCount = summary['entregues'] ?? 0;
        _residentsCount = summary['moradores'] ?? 0;
        _recentPackages = recent;
        _firstName = greetingName;
        _oldPendingCount = pendingCounts[0];
        _passwordRequestCount = pendingCounts[1];
        _isLoading = false;
        _loadError = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = true;
      });
    }
  }

  /// Zeigarnik (item 16): encomendas com status 'recebido' cuja
  /// data de recebimento é de 7+ dias atrás. O filtro de data é no
  /// servidor (getPackages/dateTo); o limite de 500 é teto de
  /// segurança — encomenda parada há 7+ dias é exceção, não regra.
  Future<int> _countOldPending() async {
    try {
      final cutoff =
          DateTime.now().subtract(const Duration(days: _oldPendingDays));
      final old = await SupabaseService().getPackages(
        status: 'recebido',
        dateTo: cutoff,
        limit: 500,
      );
      return old.length;
    } catch (_) {
      return 0;
    }
  }

  /// Zeigarnik (item 16): solicitações de redefinição de senha com
  /// status 'pendente' (tabela solicitacoes_senha, via service
  /// existente — nenhum service novo). O RLS (011) já restringe:
  /// o síndico vê só o condomínio dele, o master vê todos; para o
  /// porteiro a lista vem vazia e o item some.
  Future<int> _countPasswordRequests() async {
    try {
      final requests = await SupabaseService().listPasswordRequests();
      return requests.length;
    } catch (_) {
      return 0;
    }
  }

  /// Encerra o turno de quem está logado (troca de porteiro no
  /// celular compartilhado): confirma, desloga e volta para o login.
  /// Mesma ação do "Sair da conta" do drawer.
  Future<void> _endShift() async {
    final nome = _firstName ?? 'Porteiro';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Encerrar turno'),
        content: Text('Encerrar o turno de $nome?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Encerrar turno'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    SupabaseService().clearCondominiumCache();
    await AuthService().signOut();
    if (!mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil('/auth', (route) => false);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;
    // Azul de texto/link: #2879E4 no claro, #6FA8F0 no escuro
    // (o azul claro tem contraste insuficiente sobre fundo escuro).
    final linkColor = isDark ? AppColors.azulOnDark : AppColors.azul;
    // Cor de card do tema (cardTheme.color: branco no claro,
    // #2C2015 no escuro). NÃO usar Theme.of(context).cardColor aqui:
    // ele cai para colorScheme.surface (papelão / #211710).
    final cardColor =
        Theme.of(context).cardTheme.color ?? colorScheme.surface;

    return Scaffold(
      // Hero full bleed (Reel): a AppBar É o topo do hero — mesmo
      // marrom (#4A3122), sem elevação e sem costura, do topo da
      // tela (atrás da barra de status) até o banner. Por isso o
      // logo aqui é só o símbolo azul nos dois temas: o wordmark
      // azul-marinho da logo colorida some sobre o marrom. Os ícones
      // da barra de status são claros (SystemUiOverlayStyle.light)
      // porque o topo é sempre marrom, mesmo rolando a tela.
      appBar: AppBar(
        backgroundColor: AppColors.marrom,
        foregroundColor: AppColors.papelao,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        leading: IconButton(
          icon: const Icon(Icons.menu_rounded),
          onPressed: widget.onOpenDrawer,
          tooltip: 'Menu',
        ),
        title: SvgPicture.asset(
          'assets/images/simbolo.svg',
          height: 28,
          placeholderBuilder: (_) => const Text(
            'Pacoti',
            style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 0.3),
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _loadData,
        color: AppColors.azul,
        child: _isLoading
            ? const _HomeSkeleton()
            : _loadError
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      SizedBox(
                        height: MediaQuery.of(context).size.height * 0.7,
                        child: LoadErrorState(
                          message:
                              'Não foi possível carregar os dados. '
                              'Verifique a conexão e tente novamente.',
                          onRetry: _loadData,
                        ),
                      ),
                    ],
                  )
                : SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Hero full bleed: largura total, sem margem e
                    // sem raio no topo — o marrom da AppBar continua
                    // aqui, do topo da tela até o fim do banner.
                    _HeroBanner(
                      pendingCount: _pendingCount,
                      firstName: _firstName,
                      onQuickRegister: () => widget.onNavigateToTab?.call(1),
                    ),
                    // O resto do conteúdo volta para a margem do grid.
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: AppGrid.margin),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 20),

                          // Quick stats with count-up animation
                          Row(
                            children: [
                              Expanded(
                                child: _StaggeredItem(
                                  index: 0,
                                  child: _StatCard(
                                    icon: Icons.inventory_2_rounded,
                                    label: 'Pendentes',
                                    value: _pendingCount,
                                    color: isDark
                                        ? AppColors.darkPending
                                        : AppColors.pending,
                                    onTap: () =>
                                        _openTrackingWithFilter('recebido'),
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppGrid.gutter),
                              Expanded(
                                child: _StaggeredItem(
                                  index: 1,
                                  child: _StatCard(
                                    icon: Icons.verified_rounded,
                                    label: 'Entregues',
                                    value: _deliveredCount,
                                    color: colorScheme.onSurfaceVariant,
                                    onTap: () =>
                                        _openTrackingWithFilter('entregue'),
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppGrid.gutter),
                              Expanded(
                                child: _StaggeredItem(
                                  index: 2,
                                  child: _StatCard(
                                    icon: Icons.groups_rounded,
                                    label: 'Moradores',
                                    value: _residentsCount,
                                    color: linkColor,
                                    onTap: () => widget.onNavigateToTab?.call(3),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 24),

                          // Zeigarnik (item 16): indicador de pendências
                          // visível sem abrir outra tela. Só aparece quando
                          // há algo pendente; o toque leva à lista
                          // correspondente (Rastreio para as encomendas
                          // paradas, área de administração para os pedidos
                          // de senha).
                          if (_oldPendingCount > 0 || _passwordRequestCount > 0) ...[
                            _PendingAttentionCard(
                              oldPendingCount: _oldPendingCount,
                              passwordRequestCount: _passwordRequestCount,
                              onOldPendingTap: () =>
                                  _openTrackingWithFilter('recebido'),
                              onPasswordRequestsTap: () {
                                // AppRoutes.admin ('/admin'): rota nomeada
                                // existente. Sem importar routes.dart aqui
                                // para não criar ciclo (routes.dart importa
                                // home_screen.dart).
                                Navigator.of(context).pushNamed('/admin');
                              },
                            ),
                            const SizedBox(height: 24),
                          ],

                          // Sessão por turno: quem está logado e o botão
                          // para encerrar o turno na troca de porteiro
                          // (o celular é compartilhado entre os turnos).
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: _endShift,
                              icon: const Icon(Icons.logout_rounded, size: 20),
                              label: Text(
                                _firstName == null
                                    ? 'Encerrar turno'
                                    : 'Logado como $_firstName — Encerrar turno',
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: colorScheme.onSurfaceVariant,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(13),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),

                          // Recent packages
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Encomendas Recentes',
                                style: AppDisplay.sectionTitle(
                                  color: colorScheme.onSurface,
                                ),
                              ),
                              TextButton.icon(
                                onPressed: () =>
                                    _openTrackingWithFilter('todos'),
                                style: TextButton.styleFrom(
                                  foregroundColor: linkColor,
                                  // Item 5: altura mínima 48dp de alvo de
                                  // toque (o padrão do TextButton é menor).
                                  minimumSize: const Size(0, 48),
                                ),
                                icon:
                                    const Icon(Icons.arrow_forward_rounded, size: 16),
                                label: const Text('Ver todas'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (_recentPackages.isEmpty)
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(28),
                              decoration: BoxDecoration(
                                color: cardColor,
                                borderRadius: BorderRadius.circular(AppRadii.card),
                                border: Border.all(
                                  color: colorScheme.outline,
                                ),
                              ),
                              child: Column(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(
                                      color: colorScheme.onSurface
                                          .withValues(alpha: 0.08),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      Icons.inbox_rounded,
                                      size: 40,
                                      color: colorScheme.onSurface,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  Text(
                                    'Nenhuma encomenda registrada',
                                    style: textTheme.titleSmall,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Toque em Novo Protocolo para começar',
                                    style: textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            )
                          else
                            ..._recentPackages.asMap().entries.map((entry) {
                              final idx = entry.key;
                              final pkg = entry.value;
                              return TweenAnimationBuilder<double>(
                                tween: Tween(begin: 0, end: 1),
                                duration: Duration(milliseconds: 250 + (idx * 70)),
                                curve: Curves.easeOutCubic,
                                builder: (context, value, child) {
                                  return Opacity(
                                    opacity: value,
                                    child: Transform.translate(
                                      offset: Offset(0, 14 * (1 - value)),
                                      child: child,
                                    ),
                                  );
                                },
                                child: Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: PackageCard(
                                    package: pkg,
                                    showActions: false,
                                    onTap: () =>
                                        _openTrackingWithFilter('todos'),
                                  ),
                                ),
                              );
                            }),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _HeroBanner extends StatelessWidget {
  final int pendingCount;
  final String? firstName;
  final VoidCallback onQuickRegister;

  const _HeroBanner({
    required this.pendingCount,
    this.firstName,
    required this.onQuickRegister,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    // Full bleed: sem raio — o bloco marrom vai de borda a borda.
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: AppColors.marrom,
      ),
      child: Stack(
        children: [
          Positioned(
            right: -24,
            top: -24,
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.papelao.withValues(alpha: 0.08),
              ),
            ),
          ),
          Positioned(
            right: 36,
            bottom: -32,
            child: Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.papelao.withValues(alpha: 0.06),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppColors.papelao.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.bolt_rounded,
                              color: AppColors.papelao, size: 15),
                          const SizedBox(width: 4),
                          Text(
                            pendingCount == 0
                                ? 'Tudo em dia'
                                : '$pendingCount aguardando retirada',
                            style: AppText.tabular(
                              textTheme.labelMedium?.copyWith(
                                color: AppColors.papelao,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  firstName == null ? 'Olá!' : 'Olá, $firstName!',
                  style: AppDisplay.greeting(color: AppColors.cardLight),
                ),
                const SizedBox(height: 4),
                Text(
                  'Controle inteligente das encomendas do condomínio',
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.papelao.withValues(alpha: 0.85),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: onQuickRegister,
                  icon: const Icon(Icons.add_box_rounded, size: 18),
                  label: const Text('+ Registrar Encomenda'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.azul,
                    foregroundColor: AppColors.cardLight,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final int value;
  final Color color;
  final VoidCallback? onTap;

  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final cardColor =
        Theme.of(context).cardTheme.color ?? colorScheme.surface;

    return Material(
      color: cardColor,
      borderRadius: BorderRadius.circular(AppRadii.card),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.card),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.card),
            border: Border.all(
              color: colorScheme.outline,
            ),
          ),
          child: Column(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(height: 10),
              TweenAnimationBuilder<int>(
                tween: IntTween(begin: 0, end: value),
                duration: const Duration(milliseconds: 550),
                builder: (context, animatedValue, _) {
                  return Text(
                    animatedValue.toString(),
                    style: AppText.tabular(textTheme.titleLarge),
                  );
                },
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Zeigarnik (item 16): card de pendências na Home — visível sem
/// abrir outra tela. Cada linha é tocável e leva à lista
/// correspondente. Só é instanciado quando há ao menos uma pendência.
class _PendingAttentionCard extends StatelessWidget {
  final int oldPendingCount;
  final int passwordRequestCount;
  final VoidCallback onOldPendingTap;
  final VoidCallback onPasswordRequestsTap;

  const _PendingAttentionCard({
    required this.oldPendingCount,
    required this.passwordRequestCount,
    required this.onOldPendingTap,
    required this.onPasswordRequestsTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final cardColor =
        Theme.of(context).cardTheme.color ?? colorScheme.surface;

    return Container(
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(
          color: colorScheme.outline,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Row(
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 20,
                  color: colorScheme.error,
                ),
                const SizedBox(width: 8),
                Text(
                  'Pendências',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ],
            ),
          ),
          if (oldPendingCount > 0)
            _PendingRow(
              icon: Icons.inventory_2_rounded,
              label: oldPendingCount == 1
                  ? '1 encomenda aguardando retirada há 7+ dias'
                  : '$oldPendingCount encomendas aguardando retirada há 7+ dias',
              onTap: onOldPendingTap,
            ),
          if (passwordRequestCount > 0)
            _PendingRow(
              icon: Icons.key_rounded,
              label: passwordRequestCount == 1
                  ? '1 solicitação de senha aguardando aprovação'
                  : '$passwordRequestCount solicitações de senha aguardando aprovação',
              onTap: onPasswordRequestsTap,
            ),
        ],
      ),
    );
  }
}

class _PendingRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _PendingRow({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.card),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Icon(icon, size: 20, color: colorScheme.onSurfaceVariant),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Entrada em cascata sutil (item 6): fade + subida de 10dp.
/// Duração base 150ms + 35ms por índice, limitada aos 10 primeiros
/// itens — não atrasa a rolagem. TweenAnimationBuilder, sem
/// controller e sem dependência nova. Os cards de encomendas
/// recentes já tinham a mesma técnica e foram mantidos como estão.
/// O Expanded fica FORA daqui (Expanded só funciona como filho
/// direto do Row).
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

/// Skeleton da Home (item 10): espelha o layout real (banner,
/// 3 stats, botão de turno, 3 ações rápidas, 3 encomendas)
/// enquanto `_isLoading`. Só aparece no primeiro carregamento;
/// sem rede continua caindo no `LoadErrorState` com
/// "Tentar novamente" (R5 preservado).
class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton();

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Hero full bleed: largura total, sem raio no topo.
          const _SkeletonBox(height: 194, radius: 0),
          Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: AppGrid.margin),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 20),
                const Row(
                  children: [
                    Expanded(child: _SkeletonBox(height: 140, radius: 16)),
                    SizedBox(width: AppGrid.gutter),
                    Expanded(child: _SkeletonBox(height: 140, radius: 16)),
                    SizedBox(width: AppGrid.gutter),
                    Expanded(child: _SkeletonBox(height: 140, radius: 16)),
                  ],
                ),
                const SizedBox(height: 24),
                const _SkeletonBox(height: 48, radius: 13),
                const SizedBox(height: 24),
                const _SkeletonBox(width: 180, height: 20),
                const SizedBox(height: 8),
                const _SkeletonBox(height: 104, radius: 16),
                const SizedBox(height: 8),
                const _SkeletonBox(height: 104, radius: 16),
                const SizedBox(height: 8),
                const _SkeletonBox(height: 104, radius: 16),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
