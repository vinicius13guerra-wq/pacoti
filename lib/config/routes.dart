import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../constants/app_version.dart';
import '../config/app_theme.dart';
import '../services/auth_service.dart';
import '../services/supabase_service.dart';
import '../screens/splash_screen.dart';
import '../screens/admin_screen.dart';
import '../screens/auth_screen.dart';
import '../screens/condo_setup_screen.dart';
import '../screens/home_screen.dart';
import '../screens/protocol_screen.dart';
import '../screens/tracking_screen.dart';
import '../screens/residents_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/profile_screen.dart';
import '../screens/edit_profile_screen.dart';
import '../screens/privacy_policy_screen.dart';
import '../screens/terms_screen.dart';
import '../screens/condo_settings_screen.dart';
import '../screens/whatsapp_settings_screen.dart';
import '../screens/reports_screen.dart';
import '../services/role_service.dart';
import '../services/session_service.dart';

class AppRoutes {
  static const String splash = '/';
  static const String auth = '/auth';
  static const String condoSetup = '/condo-setup';
  static const String home = '/home';
  static const String protocol = '/protocol';
  static const String tracking = '/tracking';
  static const String residents = '/residents';
  static const String settings = '/settings';
  static const String profile = '/profile';
  static const String editProfile = '/edit-profile';
  static const String privacyPolicy = '/privacy-policy';
  static const String termsOfUse = '/terms-of-use';
  static const String condoSettings = '/condo-settings';
  static const String whatsappSettings = '/whatsapp-settings';
  static const String admin = '/admin';
  static const String reports = '/reports';
}

Route<dynamic> generateRoute(RouteSettings settings) {
  // Rotas protegidas: sem usuário logado, volta para o login. Sem
  // isso, qualquer navegação direta para /home (por exemplo, um
  // login cancelado que empurrava para /home) entrava no app.
  const protected = {
    AppRoutes.condoSetup,
    AppRoutes.home,
    AppRoutes.protocol,
    AppRoutes.tracking,
    AppRoutes.residents,
    AppRoutes.settings,
    AppRoutes.profile,
    AppRoutes.editProfile,
    AppRoutes.condoSettings,
    AppRoutes.whatsappSettings,
    AppRoutes.admin,
    AppRoutes.reports,
  };
  if (protected.contains(settings.name) &&
      Supabase.instance.client.auth.currentUser == null) {
    return MaterialPageRoute(builder: (_) => const AuthScreen());
  }
  switch (settings.name) {
    case AppRoutes.splash:
      return MaterialPageRoute(builder: (_) => const SplashScreen());
    case AppRoutes.auth:
      // Mensagem opcional (ex.: turno encerrado) vinda da splash ou
      // do observer de resume — vai para o banner da tela de login.
      final message = settings.arguments as String?;
      return MaterialPageRoute(
        builder: (_) => AuthScreen(initialMessage: message),
      );
    case AppRoutes.condoSetup:
      return MaterialPageRoute(builder: (_) => const CondoSetupScreen());
    case AppRoutes.home:
      return MaterialPageRoute(
        builder: (_) => const MainScreen(initialIndex: 0),
      );
    case AppRoutes.protocol:
      return MaterialPageRoute(
        builder: (_) => const MainScreen(initialIndex: 1),
      );
    case AppRoutes.tracking:
      return MaterialPageRoute(
        builder: (_) => const MainScreen(initialIndex: 2),
      );
    case AppRoutes.residents:
      return MaterialPageRoute(
        builder: (_) => const MainScreen(initialIndex: 3),
      );
    case AppRoutes.settings:
      return MaterialPageRoute(builder: (_) => const SettingsScreen());
    case AppRoutes.profile:
      return MaterialPageRoute(builder: (_) => const ProfileScreen());
    case AppRoutes.editProfile:
      return MaterialPageRoute(builder: (_) => const EditProfileScreen());
    case AppRoutes.privacyPolicy:
      return MaterialPageRoute(builder: (_) => const PrivacyPolicyScreen());
    // Item 18: Termos de Uso — público, como a Política de
    // Privacidade (acessível também na tela de login).
    case AppRoutes.termsOfUse:
      return MaterialPageRoute(builder: (_) => const TermsScreen());
    case AppRoutes.condoSettings:
      return MaterialPageRoute(builder: (_) => const CondoSettingsScreen());
    case AppRoutes.whatsappSettings:
      return MaterialPageRoute(builder: (_) => WhatsAppSettingsScreen());
    case AppRoutes.admin:
      final section = settings.arguments as AdminSection?;
      return MaterialPageRoute(
        builder: (_) =>
            AdminScreen(initialSection: section ?? AdminSection.condominios),
      );
    case AppRoutes.reports:
      return MaterialPageRoute(builder: (_) => const ReportsScreen());
    default:
      return MaterialPageRoute(builder: (_) => const SplashScreen());
  }
}

class MainScreen extends StatefulWidget {
  final int initialIndex;

  const MainScreen({super.key, this.initialIndex = 0});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen>
    with WidgetsBindingObserver {
  late int _currentIndex;
  final ValueNotifier<int> _tabRefreshNotifier = ValueNotifier<int>(0);
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  /// Item 4 (1.0.30+31): pedido de filtro de status para o Rastreio,
  /// vindo da Home. A TrackingScreen escuta e aplica.
  final ValueNotifier<String?> _trackingStatusRequest =
      ValueNotifier<String?>(null);

  /// Trava contra verificações de turno concorrentes (resumes
  /// seguidos não podem empilhar signOut + navegação).
  bool _checkingShift = false;

  /// Nome do condomínio logado (exibido no drawer). Null enquanto
  /// carrega ou sem condomínio.
  String? _condoName;

  /// Papel do usuário logado (carregado no _checkCondominium): o
  /// drawer mostra "Área do master" só para o admin_master e
  /// "Meu condomínio" só para o admin do condomínio.
  bool _isMaster = false;
  bool _isCondoAdmin = false;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    WidgetsBinding.instance.addObserver(this);
    // Porta de entrada do multi-condomínio: após o login, se o perfil
    // ainda não tem condomínio, vai para o setup antes de mostrar
    // qualquer dado (moradores, encomendas).
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkCondominium());
  }

  /// Sessão por turno: ao voltar do fundo, porteiro com mais de 12h
  /// desde o login é deslogado e cai no login com o motivo. Só aqui
  /// e na splash — nunca no meio de uma tarefa.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkShiftExpiry();
    }
  }

  Future<void> _checkShiftExpiry() async {
    if (_checkingShift || !mounted) return;
    _checkingShift = true;
    try {
      if (await SessionService().isShiftExpired()) {
        await AuthService().signOut();
        if (!mounted) return;
        Navigator.of(context).pushNamedAndRemoveUntil(
          AppRoutes.auth,
          (route) => false,
          arguments: await SessionService().shiftEndedMessageText(),
        );
      }
    } finally {
      _checkingShift = false;
    }
  }

  Future<void> _checkCondominium() async {
    try {
      // Papel do usuário: o master não tem condomínio e não passa
      // pelo setup — entra direto. Os demais seguem o fluxo normal.
      await RoleService().load();
      // Sessão por turno: grava o papel da sessão — a expiração de
      // 12h só vale para porteiro, e na volta do fundo não se pode
      // depender de rede para descobrir o papel.
      await SessionService().recordRole(RoleService().role.value);
      if (!mounted) return;
      if (RoleService().isMaster) {
        setState(() => _isMaster = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Bem-vindo(a) ao Pacoti!'),
            duration: Duration(seconds: 3),
          ),
        );
        return;
      }
      setState(() => _isCondoAdmin = RoleService().isCondoAdmin);
      final condoId = await SupabaseService().ensureCurrentCondominiumId();
      if (!mounted) return;
      if (condoId == null) {
        Navigator.of(context).pushReplacementNamed(AppRoutes.condoSetup);
        return;
      }
      // Item 6: carrega as configurações do condomínio (PIN e
      // duração do turno) e grava a duração no aparelho — sem o
      // SQL 012, valem os defaults (PIN ligado, 12h).
      try {
        final settings = await SupabaseService().getCondoSettings();
        await SessionService().cacheShiftHours(settings.logoutHours);
        // Item 9 (1.0.31+32): grava também a âncora do turno no
        // aparelho — sem ela, o porteiro continuaria no
        // comportamento legado (intervalo desde o login) mesmo com
        // a 016 rodada.
        await SessionService().cacheShiftAnchor(
          settings.shiftStartMinutes,
          hasAnchor: settings.hasShiftAnchor,
        );
      } catch (_) {}
      // Boas-vindas (uma vez por entrada na tela inicial: o
      // MainScreen só é criado ao logar ou ao trocar de condomínio;
      // trocar de aba não recria a tela, então não repete).
      final condo = await SupabaseService().getCurrentCondominium();
      if (!mounted) return;
      final name = (condo?['nome'] as String?)?.trim();
      if (name != null && name.isNotEmpty) {
        setState(() => _condoName = name);
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            name != null && name.isNotEmpty
                ? 'Bem-vindo(a) ao $name!'
                : 'Bem-vindo(a) ao Pacoti!',
          ),
          duration: const Duration(seconds: 3),
        ),
      );
    } on BlockedAccountException catch (e) {
      // S1: conta desativada (excluída) — desloga e avisa, sem
      // entrar com telas vazias nem recriar o perfil.
      await AuthService().signOut();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => AlertDialog(
          title: const Text('Conta desativada'),
          content: Text(e.toString()),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Entendi'),
            ),
          ],
        ),
      );
      if (mounted) {
        Navigator.of(context).pushReplacementNamed(AppRoutes.auth);
      }
    } catch (_) {
      // R5: o perfil não carregou (sem rede, por ex.) — mostra o
      // erro com retry em vez de entrar em silêncio com telas
      // vazias. "Continuar" mantém o comportamento legado.
      if (!mounted) return;
      final retry = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => AlertDialog(
          title: const Text('Sem conexão'),
          content: const Text(
            'Não foi possível carregar seus dados. Verifique a '
            'conexão e tente novamente.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              // Alvo de toque 48dp (item 1).
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
              ),
              child: const Text('Continuar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Tentar novamente'),
            ),
          ],
        ),
      );
      if (retry == true && mounted) {
        _checkCondominium();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tabRefreshNotifier.dispose();
    _trackingStatusRequest.dispose();
    super.dispose();
  }

  void _navigateToTab(int index) {
    setState(() {
      _currentIndex = index;
    });
    _tabRefreshNotifier.value++;
  }

  /// Item 4 (1.0.30+31): abre o Rastreio com o filtro de status
  /// pedido ('recebido' / 'entregue' / 'todos'). Se o mesmo filtro
  /// já estava pedido, limpa antes para o pedido valer de novo (o
  /// listener só dispara na mudança de valor).
  void _navigateToTrackingWithFilter(String status) {
    if (_trackingStatusRequest.value == status) {
      _trackingStatusRequest.value = null;
    }
    _trackingStatusRequest.value = status;
    _navigateToTab(2);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      key: _scaffoldKey,
      body: IndexedStack(
        index: _currentIndex,
        children: [
          HomeScreen(
            onNavigateToTab: _navigateToTab,
            refreshNotifier: _tabRefreshNotifier,
            onOpenDrawer: () => _scaffoldKey.currentState?.openDrawer(),
            onNavigateToTrackingWithFilter: _navigateToTrackingWithFilter,
          ),
          ProtocolScreen(
            onPackageCreated: () => _navigateToTab(2),
            onOpenDrawer: () => _scaffoldKey.currentState?.openDrawer(),
          ),
          TrackingScreen(
            refreshNotifier: _tabRefreshNotifier,
            onOpenDrawer: () => _scaffoldKey.currentState?.openDrawer(),
            statusFilterRequest: _trackingStatusRequest,
          ),
          ResidentsScreen(
            refreshNotifier: _tabRefreshNotifier,
            onOpenDrawer: () => _scaffoldKey.currentState?.openDrawer(),
          ),
          const SettingsScreen(),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          boxShadow: [
            BoxShadow(
              // Sombra escura nos dois temas: marrom suave no claro,
              // preto no escuro (sombra marrom sobre fundo escuro
              // some e a barra perde a separação do conteúdo).
              color: (isDark ? Colors.black : AppColors.marrom)
                  .withValues(alpha: isDark ? 0.35 : 0.06),
              blurRadius: 16,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: NavigationBar(
          selectedIndex: _currentIndex,
          onDestinationSelected: _navigateToTab,
          height: 68,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Início',
            ),
            NavigationDestination(
              icon: Icon(Icons.inventory_2_outlined),
              selectedIcon: Icon(Icons.inventory_2_rounded),
              label: 'Protocolo',
            ),
            NavigationDestination(
              icon: Icon(Icons.local_shipping_outlined),
              selectedIcon: Icon(Icons.local_shipping_rounded),
              label: 'Encomendas',
            ),
            NavigationDestination(
              icon: Icon(Icons.people_outline_rounded),
              selectedIcon: Icon(Icons.people_rounded),
              label: 'Moradores',
            ),
          ],
        ),
      ),
      // A barra lateral é uma Column: a lista rola no meio e a versão
      // fica fixa no rodapé. Antes era um ListView com um Spacer no
      // meio, que não funciona dentro de lista rolável e empurrava a
      // versão para fora da área visível.
      drawer: Drawer(
        // Fundo vem do tema (cardTheme.color): branco no claro, #2C2015
        // no escuro. NUNCA branco fixo — era o bug do tema escuro.
        backgroundColor: Theme.of(context).cardTheme.color ?? Theme.of(context).colorScheme.surface,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  DrawerHeader(
                    decoration: BoxDecoration(
                      color: Theme.of(context).cardTheme.color ?? Theme.of(context).colorScheme.surface,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // Logo colorida sobre fundo claro (manual, p. 3).
                        // No escuro só o símbolo azul: o P é azul em
                        // todo lugar e o wordmark azul-marinho da logo
                        // colorida sumiria sobre o fundo escuro.
                        SvgPicture.asset(
                          isDark
                              ? 'assets/images/simbolo.svg'
                              : 'assets/images/logo.svg',
                          height: 44,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Gerenciamento de Encomendas',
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
                  // Condomínio logado (persistente, visível sempre
                  // que o drawer abre).
                  if (_condoName != null && _condoName!.isNotEmpty)
                    ListTile(
                      leading: Icon(
                        Icons.apartment_rounded,
                        color:
                            Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      title: Text(
                        _condoName!,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: const Text('Condomínio logado'),
                      dense: true,
                    ),
                  // Área do master: só o admin_master vê.
                  if (_isMaster)
                    ListTile(
                      leading: Icon(
                        Icons.admin_panel_settings_rounded,
                        color:
                            Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      title: const Text('Área do master'),
                      onTap: () {
                        Navigator.of(context).pop();
                        Navigator.of(context).pushNamed(AppRoutes.admin);
                      },
                    ),
                  // Meu condomínio: só o admin do condomínio vê.
                  if (_isCondoAdmin)
                    ListTile(
                      leading: Icon(
                        Icons.apartment_rounded,
                        color:
                            Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      title: const Text('Meu condomínio'),
                      onTap: () {
                        Navigator.of(context).pop();
                        Navigator.of(context).pushNamed(AppRoutes.admin);
                      },
                    ),
                  // Relatórios: só o master e o admin do condomínio
                  // veem (mesmo padrão de resolução de papel acima).
                  if (_isMaster || _isCondoAdmin)
                    ListTile(
                      leading: Icon(
                        Icons.bar_chart_rounded,
                        color:
                            Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      title: const Text('Relatórios'),
                      onTap: () {
                        Navigator.of(context).pop();
                        Navigator.of(context).pushNamed(AppRoutes.reports);
                      },
                    ),
                  ListTile(
                    selected: _currentIndex == 4,
                    // Azul claro no escuro (#6FA8F0): o azul #2879E4
                    // sobre #2C2015/#1E3A5C fica apagado.
                    selectedColor:
                        isDark ? AppColors.azulOnDark : AppColors.azul,
                    // primaryContainer do tema: #DFEBFB no claro
                    // (igual ao anterior), #1E3A5C no escuro.
                    selectedTileColor:
                        Theme.of(context).colorScheme.primaryContainer,
                    leading: Icon(
                      Icons.tune_rounded,
                      color: _currentIndex == 4
                          ? (isDark ? AppColors.azulOnDark : AppColors.azul)
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    title: const Text('Ajustes'),
                    onTap: () {
                      Navigator.of(context).pop();
                      Navigator.of(context).pushNamed(AppRoutes.settings);
                    },
                  ),
                  ListTile(
                    leading: Icon(
                      Icons.person_rounded,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    title: const Text('Perfil'),
                    onTap: () {
                      Navigator.of(context).pop();
                      Navigator.of(context).pushNamed(AppRoutes.profile);
                    },
                  ),
                ],
              ),
            ),
            // Safe area inferior (item 7): sem ela, "Sair da conta" e a
            // versão ficam sob a barra de gestos em telas edge-to-edge.
            // O topo já é tratado pelo DrawerHeader — por isso
            // top: false. Não envolve a lista rolável (Expanded) acima.
            SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Divider(height: 1),
                  ListTile(
                    leading: Icon(
                      Icons.logout_rounded,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    title: Text(
                      'Sair da conta',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.error,
                          ),
                    ),
                    onTap: () {
                      Navigator.of(context).pop();
                      _logout(context);
                    },
                  ),
                  FutureBuilder<String>(
                    future: getAppVersion(),
                    builder: (context, snapshot) => ListTile(
                      enabled: false,
                      title: Text(
                        'Versão ${snapshot.data ?? '...'}',
                        style:
                            Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _logout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sair da conta'),
        content: const Text('Deseja realmente sair?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            // Alvo de toque 48dp (item 1).
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
            ),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            // error/onError do tema: #A32829/branco no claro (igual
            // ao anterior), #F28B82/#211710 no escuro — branco sobre
            // #F28B82 não teria contraste.
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            child: const Text('Sair'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    SupabaseService().clearCondominiumCache();
    RoleService().clear();
    final authService = AuthService();
    await authService.signOut();

    if (context.mounted) {
      Navigator.of(context)
          .pushNamedAndRemoveUntil(AppRoutes.auth, (route) => false);
    }
  }
}
