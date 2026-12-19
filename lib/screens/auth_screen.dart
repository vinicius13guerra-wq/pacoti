import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import '../services/auth_service.dart';
import '../config/routes.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = false;
  String? _errorMessage;

  /// Login com Apple desligado por enquanto: o botão some da tela, mas
  /// o método `AuthService.signInWithApple` e o `_signInWithApple`
  /// abaixo continuam no código para habilitar futuramente — basta
  /// trocar esta flag para true.
  static const bool _appleSignInEnabled = false;

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? [const Color(0xFF0D1B2A), const Color(0xFF1B2838)]
                : [const Color(0xFFE0F2F1), const Color(0xFFB2DFDB)],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const SizedBox(height: 24),

                // Logo
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.3),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Image.asset(
                      'assets/images/logo.png',
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) {
                        return Container(
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [AppColors.primary, Color(0xFF00BFA5)],
                            ),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Icon(
                            Icons.inventory_2_rounded,
                            size: 40,
                            color: Colors.white,
                          ),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                Text(
                  'Pacoti',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        color: isDark ? Colors.white : AppColors.onSurface,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Gerenciamento de Encomendas',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: isDark
                            ? Colors.grey.shade400
                            : Colors.grey.shade600,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Para condominios',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Colors.grey.shade500,
                      ),
                ),
                const SizedBox(height: 32),

                // Error message
                if (_errorMessage != null)
                  Container(
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(bottom: 16),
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
                            style: TextStyle(
                              color: AppColors.accentRed,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                // Login com Google primeiro: é a forma mais fácil e a
                // que a maioria usa — antes o botão ficava lá embaixo,
                // depois do formulário de e-mail.
                OutlinedButton.icon(
                  onPressed: _isLoading ? null : _signInWithGoogle,
                  icon: const Icon(Icons.g_mobiledata,
                      size: 28, color: Color(0xFF4285F4)),
                  label: Text(
                    _isLoading ? 'Entrando...' : 'Entrar com Google',
                  ),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 52),
                    side: BorderSide(color: Colors.grey.shade300),
                  ),
                ),
                const SizedBox(height: 20),

                // Divider
                Row(
                  children: [
                    Expanded(child: Divider(color: Colors.grey.shade400)),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(
                        'ou continue com e-mail',
                        style: TextStyle(color: Colors.grey.shade500),
                      ),
                    ),
                    Expanded(child: Divider(color: Colors.grey.shade400)),
                  ],
                ),
                const SizedBox(height: 20),

                // Tab bar
                Container(
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.1)
                        : Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: TabBar(
                    controller: _tabController,
                    indicator: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    labelColor: Colors.white,
                    unselectedLabelColor:
                        isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                    labelStyle: const TextStyle(fontWeight: FontWeight.w600),
                    tabs: const [
                      Tab(text: 'Entrar'),
                      Tab(text: 'Cadastrar'),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // Tab content
                SizedBox(
                  height: 320,
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildEmailForm(isSignUp: false),
                      _buildEmailForm(isSignUp: true),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                // Apple Sign-In button (desligado por enquanto — ver
                // _appleSignInEnabled no topo da classe).
                if (_appleSignInEnabled) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _isLoading ? null : _signInWithApple,
                    icon: const Icon(
                      Icons.apple,
                      size: 28,
                    ),
                    label: Text(
                      _isLoading ? 'Entrando...' : 'Entrar com Apple',
                    ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 52),
                      side: BorderSide(color: Colors.grey.shade300),
                    ),
                  ),
                ],
                const SizedBox(height: 24),

                // Privacy policy
                TextButton.icon(
                  onPressed: () {
                    Navigator.of(context).pushNamed(AppRoutes.privacyPolicy);
                  },
                  icon: const Icon(Icons.privacy_tip_outlined, size: 18),
                  label: const Text('Politica de Privacidade'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmailForm({required bool isSignUp}) {
    return Column(
      children: [
        TextField(
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            labelText: 'Email',
            prefixIcon: Icon(Icons.email_outlined),
          ),
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _passwordController,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'Senha',
            prefixIcon: Icon(Icons.lock_outlined),
          ),
          textInputAction: TextInputAction.done,
          onSubmitted: (_) =>
              isSignUp ? _signUpWithEmail() : _signInWithEmail(),
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _isLoading
              ? null
              : (isSignUp ? _signUpWithEmail : _signInWithEmail),
          style: FilledButton.styleFrom(
            minimumSize: const Size(double.infinity, 48),
          ),
          child: _isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(isSignUp ? 'Criar Conta' : 'Entrar'),
        ),
      ],
    );
  }

  Future<void> _signInWithEmail() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      _showError('Preencha todos os campos');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final authService = AuthService();
      await authService.signInWithEmail(email, password);

      // Só entra se o login realmente aconteceu.
      if (mounted && authService.currentUser != null) {
        // Se havia um login com Google pendente (e-mail já cadastrado
        // com e-mail/senha), vincula a conta Google agora, para o
        // próximo login com Google funcionar direto.
        await authService.linkPendingGoogleCredential();
        if (mounted) {
          Navigator.of(context).pushReplacementNamed('/home');
        }
      }
    } on Exception catch (e) {
      _showError(e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _signUpWithEmail() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      _showError('Preencha todos os campos');
      return;
    }

    if (password.length < 6) {
      _showError('A senha deve ter no minimo 6 caracteres');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final authService = AuthService();
      await authService.signUpWithEmail(email, password);

      // Só entra se o cadastro/login realmente aconteceu.
      if (mounted && authService.currentUser != null) {
        Navigator.of(context).pushReplacementNamed('/home');
      }
    } on Exception catch (e) {
      _showError(e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _signInWithGoogle() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final authService = AuthService();
      final signedIn = await authService.signInWithGoogle();

      // Cancelou na escolha da conta? Fica na tela de login, sem
      // entrar no app. Antes navegava para /home mesmo sem login.
      if (mounted && signedIn && authService.currentUser != null) {
        Navigator.of(context).pushReplacementNamed('/home');
      }
    } on Exception catch (e) {
      final message = e.toString().replaceAll('Exception: ', '');
      if (message.contains('LINK_NEEDED')) {
        // E-mail já cadastrado com e-mail/senha: pede para entrar com
        // e-mail/senha na aba Entrar, que vincula a conta Google.
        _showError(
            'Este e-mail já foi cadastrado com e-mail e senha. Entre com e-mail e senha na aba Entrar para vincular sua conta Google.');
        _tabController.animateTo(0);
        return;
      }
      if (!message.toLowerCase().contains('cancel') &&
          !message.toLowerCase().contains('cancelado')) {
        _showError(message);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _signInWithApple() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final authService = AuthService();
      final signedIn = await authService.signInWithApple();

      if (mounted && signedIn && authService.currentUser != null) {
        Navigator.of(context).pushReplacementNamed('/home');
      }
    } on Exception catch (e) {
      final message = e.toString().replaceAll('Exception: ', '');
      if (!message.toLowerCase().contains('cancel') &&
          !message.toLowerCase().contains('cancelado')) {
        _showError(message);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _showError(String message) {
    setState(() {
      _errorMessage = message;
      _isLoading = false;
    });
  }
}
