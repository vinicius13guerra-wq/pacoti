import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:icons_d2/vadivam.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_theme.dart';
import '../config/routes.dart';
import '../services/auth_service.dart';
import '../services/supabase_service.dart';
import '../widgets/pacoti_wordmark.dart';

/// Tela de login por códigos (a partir da 1.0.15+16): código do
/// condomínio + código pessoal + senha. Sem e-mail no cadastro: por
/// baixo o Supabase Auth usa um e-mail interno sintetizado (nunca
/// mostrado ao usuário). O cadastro fica num botão separado
/// ("Criar conta") que abre um pop-up com nome, senha +
/// confirmação, papel (porteiro/morador) e código do condomínio — o
/// código sequencial do usuário é gerado automaticamente e mostrado
/// ao final.
class AuthScreen extends StatefulWidget {
  /// Mensagem informativa exibida no topo do formulário (ex.:
  /// turno encerrado, vinda da splash ou do resume). Null = nada.
  final String? initialMessage;

  const AuthScreen({super.key, this.initialMessage});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _isLoading = false;
  bool _passwordVisible = false;
  String? _errorMessage;

  /// Último código de condomínio usado (pré-preenchido no login).
  static const String _lastCondoCodeKey = 'pacoti_last_condo_code';

  final _condoCodeController = TextEditingController();
  final _personalCodeController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadLastCondoCode();
  }

  Future<void> _loadLastCondoCode() async {
    final prefs = await SharedPreferences.getInstance();
    final code = prefs.getString(_lastCondoCodeKey);
    if (code != null && code.isNotEmpty && mounted) {
      setState(() => _condoCodeController.text = code);
    }
  }

  Future<void> _saveLastCondoCode(String code) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastCondoCodeKey, code);
  }

  @override
  void dispose() {
    _condoCodeController.dispose();
    _personalCodeController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signInWithCode() async {
    final condoCode = _condoCodeController.text.trim().toUpperCase();
    final personalCode = _personalCodeController.text.trim();
    final password = _passwordController.text;

    if (condoCode.isEmpty || personalCode.isEmpty || password.isEmpty) {
      _showError('Preencha o código do condomínio, seu código e a senha');
      return;
    }
    final codigo = int.tryParse(personalCode);
    if (codigo == null) {
      _showError('Seu código é só números');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final condo = await SupabaseService().getCondominiumByInviteCode(
        condoCode,
      );
      if (condo == null) {
        throw Exception('Código de condomínio não encontrado');
      }
      final authService = AuthService();
      await authService.signInWithCode(
        condoId: condo['id'] as String,
        codigo: codigo,
        password: password,
      );
      await _saveLastCondoCode(condoCode);

      // Só entra se o login realmente aconteceu.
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

  /// U1: "Esqueci a senha" — o porteiro pede a redefinição e o
  /// síndico aprova na área do admin (sem e-mail/SMS).
  Future<void> _showForgotPasswordDialog() async {
    await showDialog<void>(
      context: context,
      builder: (_) => _ForgotPasswordDialog(
        initialCondoCode: _condoCodeController.text.trim(),
      ),
    );
  }

  Future<void> _showSignUpDialog() async {
    final created = await showDialog<bool>(
      context: context,
      builder: (_) => const _SignUpDialog(),
    );
    // Conta criada no pop-up: entra direto (o gate de condomínio
    // continua valendo depois do login).
    if (created == true && mounted && AuthService().currentUser != null) {
      Navigator.of(context).pushReplacementNamed('/home');
    }
  }

  void _showError(String message) {
    setState(() {
      _errorMessage = message;
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;
    // Azul de texto/link: #2879E4 no claro, #6FA8F0 no escuro.
    final linkColor = isDark ? AppColors.azulOnDark : AppColors.azul;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // A arte do hero é clara nos dois temas: ícones escuros na
      // status bar para continuarem legíveis sobre ela.
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        extendBodyBehindAppBar: true,
        body: SafeArea(
          top: false,
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.zero,
              child: Column(
                key: const Key('login_content'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [

                // Hero full-bleed (1.0.36+37): a mesma cena da splash,
                // estática, até o topo da tela, por trás da status bar.
                // A arte é clara nos dois temas; logo e slogan vão por
                // cima, com um véu em degradê para garantir a leitura
                // sobre o toldo azul da portaria. fitWidth + topCenter
                // (1.0.38+39): mostra o TOPO da cena (toldo + portaria).
                // Antes era BoxFit.cover centralizado, que cortava a
                // imagem numa faixa de 180px e mostrava um pedaço
                // aleatório do meio.
                Stack(
                  children: [
                    Image.asset(
                      'assets/images/splash_fundo_portaria.png',
                      key: const Key('login_hero'),
                      width: double.infinity,
                      height: 180,
                      fit: BoxFit.fitWidth,
                      alignment: Alignment.topCenter,
                    ),
                    Container(
                      width: double.infinity,
                      height: 180,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            AppColors.papelao.withValues(alpha: 0.0),
                            AppColors.papelao.withValues(alpha: 0.55),
                            AppColors.papelao.withValues(alpha: 0.9),
                          ],
                          stops: const [0.0, 0.55, 1.0],
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          // Wordmark como texto (1.0.38+39, Task 5):
                          // símbolo + "pacoti" em Roboto, não o logo.svg
                          // com wordmark desenhado. Marrom nos dois
                          // temas: a arte do hero é clara nos dois.
                          const PacotiWordmark(
                            height: 46,
                            color: AppColors.marrom,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Gerenciamento de encomendas',
                            textAlign: TextAlign.center,
                            style: textTheme.titleMedium?.copyWith(
                              color: AppColors.marrom,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Para condomínios',
                            textAlign: TextAlign.center,
                            style: textTheme.bodyMedium?.copyWith(
                              color: AppColors.marrom70,
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [

                // Card branco "Acesse sua conta"
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Acesse sua conta',
                          style: textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        // Item 3 (Jakob): o login por códigos não é um
                        // padrão familiar (sem e-mail) — explica antes
                        // dos campos o que é cada código.
                        Text(
                          'Você entra com 3 informações — sem e-mail: '
                          'o código do condomínio, o seu código pessoal '
                          'e a senha que você criou no cadastro.',
                          style: textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Mensagem informativa (ex.: turno encerrado)
                        if (widget.initialMessage != null)
                          Container(
                            padding: const EdgeInsets.all(12),
                            margin: const EdgeInsets.only(bottom: 16),
                            decoration: BoxDecoration(
                              color: colorScheme.primaryContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                VadivamIcon(
                                  VadivamIcons.clock,
                                  color: colorScheme.onPrimaryContainer,
                                  size: 17,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    widget.initialMessage!,
                                    style: textTheme.bodyMedium?.copyWith(
                                      color: colorScheme
                                          .onPrimaryContainer,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                        // Mensagem de erro
                        if (_errorMessage != null)
                          Container(
                            padding: const EdgeInsets.all(12),
                            margin: const EdgeInsets.only(bottom: 16),
                            decoration: BoxDecoration(
                              color: colorScheme.errorContainer,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color:
                                    colorScheme.error.withValues(alpha: 0.3),
                              ),
                            ),
                            child: Row(
                              children: [
                                VadivamIcon(
                                  VadivamIcons.circleExclamationPoint,
                                  color: colorScheme.error,
                                  size: 17,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _errorMessage!,
                                    style: textTheme.bodyMedium?.copyWith(
                                      color: colorScheme.error,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                        ..._codeLoginFields(),

                        const SizedBox(height: 16),

                        // Entrar (ação primária da tela)
                        FilledButton(
                          onPressed: _isLoading ? null : _signInWithCode,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.azul,
                            foregroundColor: AppColors.cardLight,
                            minimumSize: const Size(double.infinity, 48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(13),
                            ),
                          ),
                          child: _isLoading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.cardLight,
                                  ),
                                )
                              : Text(
                                  'Entrar',
                                  style: textTheme.labelLarge?.copyWith(
                                    color: AppColors.cardLight,
                                  ),
                                ),
                        ),
                        const SizedBox(height: 8),

                        // U1: esqueceu a senha — pede ao síndico, que aprova
                        // na área do admin e define uma senha temporária.
                        Center(
                          child: TextButton(
                            onPressed:
                                _isLoading ? null : _showForgotPasswordDialog,
                            style: TextButton.styleFrom(
                              foregroundColor: linkColor,
                              // Alvo de toque 48dp (item 1): o padrão do
                              // TextButton é 40dp de altura.
                              minimumSize: const Size(48, 48),
                            ),
                            child: const Text('Esqueci a senha'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),

                // Criar conta (botão de texto azul)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Ainda não tem conta?',
                      style: textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    TextButton(
                      onPressed: _isLoading ? null : _showSignUpDialog,
                      style: TextButton.styleFrom(
                        foregroundColor: linkColor,
                        // Alvo de toque 48dp (item 1).
                        minimumSize: const Size(48, 48),
                      ),
                      child: const Text('Criar conta'),
                    ),
                  ],
                ),
                const SizedBox(height: 4),

                // Política de privacidade
                Center(
                  child: TextButton.icon(
                    onPressed: () {
                      Navigator.of(context)
                          .pushNamed(AppRoutes.privacyPolicy);
                    },
                    style: TextButton.styleFrom(
                      foregroundColor: linkColor,
                      // Alvo de toque 48dp (item 1).
                      minimumSize: const Size(48, 48),
                    ),
                    icon: const VadivamIcon(VadivamIcons.shieldQuestionMark, size: 15),
                    label: const Text('Política de Privacidade'),
                  ),
                ),

                // Termos de Uso (item 18, 1.0.30+31)
                Center(
                  child: TextButton.icon(
                    onPressed: () {
                      Navigator.of(context)
                          .pushNamed(AppRoutes.termsOfUse);
                    },
                    style: TextButton.styleFrom(
                      foregroundColor: linkColor,
                      // Alvo de toque 48dp (item 1).
                      minimumSize: const Size(48, 48),
                    ),
                    icon: const VadivamIcon(VadivamIcons.fileText, size: 15),
                    label: const Text('Termos de Uso'),
                  ),
                ),
                const SizedBox(height: 8),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  ),
);
  }

  /// Campos do login por códigos: código do condomínio (pré-preenchido
  /// com o último usado), código pessoal e senha.
  List<Widget> _codeLoginFields() {
    return [
      TextField(
        controller: _condoCodeController,
        textCapitalization: TextCapitalization.characters,
        textInputAction: TextInputAction.next,
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
          LengthLimitingTextInputFormatter(6),
        ],
        decoration: const InputDecoration(
          labelText: 'Código do condomínio',
          hintText: 'Ex: K7M2PQ',
          // Item 3 (Jakob): o que é o código e onde conseguir.
          helperText: 'Código de 6 letras do condomínio. Peça ao síndico.',
          prefixIcon: const VadivamIcon(VadivamIcons.keyRound, size: 20),
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _personalCodeController,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.next,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: const InputDecoration(
          labelText: 'Seu código',
          hintText: 'Ex: 12',
          // Item 3 (Jakob): o que é o código pessoal.
          helperText: 'Número que você recebeu ao criar a conta.',
          prefixIcon: const VadivamIcon(VadivamIcons.badge, size: 20),
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _passwordController,
        obscureText: !_passwordVisible,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _signInWithCode(),
        decoration: InputDecoration(
          labelText: 'Senha',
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
      ),
    ];
  }
}

/// Pop-up de cadastro: nome completo, senha + confirmação, papel
/// (porteiro/morador) e código do condomínio (obrigatório, validado
/// contra condominios.codigo_convite ANTES de criar a conta). Sem
/// e-mail e sem CPF: o código sequencial do usuário é gerado
/// automaticamente no cadastro e mostrado na tela ao final
/// ("Seu código é 12 — guarde para entrar"). Papéis de admin nunca
/// são oferecidos aqui: só o master promove alguém depois. Devolve
/// true quando a conta foi criada.
class _SignUpDialog extends StatefulWidget {
  const _SignUpDialog();

  @override
  State<_SignUpDialog> createState() => _SignUpDialogState();
}

class _SignUpDialogState extends State<_SignUpDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _codeController = TextEditingController();

  // 'porteiro' ou 'morador'. Papéis de admin nunca são oferecidos no
  // cadastro: só o master promove alguém depois (AdminScreen).
  String? _papel;
  String? _papelError;

  bool _isLoading = false;
  bool _passwordVisible = false;
  bool _confirmPasswordVisible = false;
  String? _errorMessage;

  /// Código gerado no cadastro: quando não é null, o diálogo mostra
  /// a tela de sucesso em vez do formulário.
  int? _createdCode;

  @override
  void dispose() {
    _nameController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_papel == null) {
      setState(() => _papelError = 'Escolha se você é porteiro ou morador');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    // Código do condomínio: validado ANTES de criar a conta, para
    // não criar conta sem condomínio vinculado.
    Map<String, dynamic>? condo;
    try {
      condo = await SupabaseService().getCondominiumByInviteCode(
        _codeController.text.trim(),
      );
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceAll('Exception: ', '');
        _isLoading = false;
      });
      return;
    }
    if (condo == null) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Código de condomínio inválido. Peça o código ao síndico ou ao administrador do condomínio.';
        _isLoading = false;
      });
      return;
    }

    try {
      final codigo = await AuthService().signUpWithCode(
        condoId: condo['id'] as String,
        nome: _nameController.text.trim(),
        senha: _passwordController.text,
        papel: _papel!,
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
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;
    final linkColor = isDark ? AppColors.azulOnDark : AppColors.azul;
    return AlertDialog(
      title: Text(created ? 'Conta criada!' : 'Criar conta'),
      scrollable: true,
      content: created ? _successView() : _formView(),
      actions: created
          ? [
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.azul,
                  foregroundColor: AppColors.cardLight,
                ),
                child: const Text('Entrar no app'),
              ),
            ]
          : [
              TextButton(
                onPressed: _isLoading
                    ? null
                    : () => Navigator.of(context).pop(),
                style: TextButton.styleFrom(
                  foregroundColor: linkColor,
                  // Alvo de toque 48dp (item 1).
                  minimumSize: const Size(48, 48),
                ),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: _isLoading ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.azul,
                  foregroundColor: AppColors.cardLight,
                ),
                child: _isLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.cardLight,
                        ),
                      )
                    : const Text('Criar conta'),
              ),
            ],
    );
  }

  /// Tela de sucesso do cadastro: mostra o código gerado, grande,
  /// com botão de copiar. Sem ele o usuário não consegue entrar.
  Widget _successView() {
    final code = _createdCode!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Anote o seu código — você vai entrar com ele, junto com a senha:',
        ),
        const SizedBox(height: 16),
        Center(
          child: Text(
            '$code',
            style: Theme.of(context).textTheme.displayLarge,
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
    final colorScheme = Theme.of(context).colorScheme;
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
                color: colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: colorScheme.error.withValues(alpha: 0.3),
                ),
              ),
              child: Text(
                _errorMessage!,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colorScheme.error,
                    ),
              ),
            ),

          // Nome completo
          TextFormField(
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Nome completo *',
              hintText: 'Ex: João Silva Santos',
              prefixIcon: const VadivamIcon(VadivamIcons.user, size: 20),
            ),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Informe seu nome completo';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),

          // Senha
          TextFormField(
            controller: _passwordController,
            obscureText: !_passwordVisible,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: 'Senha *',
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
                return 'Informe uma senha';
              }
              if (value.length < 6) {
                return 'A senha deve ter no mínimo 6 caracteres';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),

          // Confirmar senha
          TextFormField(
            controller: _confirmPasswordController,
            obscureText: !_confirmPasswordVisible,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'Confirmar senha *',
              prefixIcon: const VadivamIcon(VadivamIcons.keyRound, size: 20),
              suffixIcon: IconButton(
                icon: VadivamIcon(
                  _confirmPasswordVisible
                      ? VadivamIcons.eyeOff
                      : VadivamIcons.eye,
                  size: 20
                ),
                onPressed: () => setState(
                  () => _confirmPasswordVisible = !_confirmPasswordVisible,
                ),
              ),
            ),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Confirme sua senha';
              }
              if (value != _passwordController.text) {
                return 'As senhas não coincidem';
              }
              return null;
            },
          ),
          const SizedBox(height: 20),

          // Papel: porteiro ou morador
          Text(
            'Você é *',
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
                  selectedColor: colorScheme.primaryContainer,
                  // Alvo de toque 48dp (item 1): o chip visual continua
                  // com ~32dp, só a área de toque cresce.
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  onSelected: (_) => setState(() {
                    _papel = 'porteiro';
                    _papelError = null;
                  }),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ChoiceChip(
                  label: const Text('Morador'),
                  avatar: const VadivamIcon(VadivamIcons.house, size: 15),
                  selected: _papel == 'morador',
                  selectedColor: colorScheme.primaryContainer,
                  // Alvo de toque 48dp (item 1): o chip visual continua
                  // com ~32dp, só a área de toque cresce.
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  onSelected: (_) => setState(() {
                    _papel = 'morador';
                    _papelError = null;
                  }),
                ),
              ),
            ],
          ),
          if (_papelError != null) ...[
            const SizedBox(height: 6),
            Text(
              _papelError!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12,
              ),
            ),
          ],
          const SizedBox(height: 16),

          // Código do condomínio (obrigatório): validado contra o
          // código de convite antes de criar a conta.
          TextFormField(
            controller: _codeController,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.done,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
              LengthLimitingTextInputFormatter(6),
            ],
            decoration: const InputDecoration(
              labelText: 'Código do condomínio *',
              hintText: 'Ex: K7M2PQ',
              prefixIcon: const VadivamIcon(VadivamIcons.keyRound, size: 20),
            ),
            validator: (value) {
              final code = value?.trim() ?? '';
              if (code.isEmpty) {
                return 'Informe o código do condomínio';
              }
              if (code.length != 6) {
                return 'O código tem 6 caracteres';
              }
              return null;
            },
          ),
          const SizedBox(height: 8),
          Text(
            'Peça o código ao síndico ou ao administrador do condomínio.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

/// Pop-up "Esqueci a senha" (U1, migration 011): o porteiro informa
/// o código do condomínio e o seu código pessoal; o pedido vai para
/// o síndico/master, que aprova na área do admin e define uma senha
/// temporária. Sem e-mail/SMS (os e-mails são sintéticos).
class _ForgotPasswordDialog extends StatefulWidget {
  final String initialCondoCode;

  const _ForgotPasswordDialog({required this.initialCondoCode});

  @override
  State<_ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<_ForgotPasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _condoCodeController;
  final _personalCodeController = TextEditingController();

  bool _isLoading = false;
  bool _sent = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _condoCodeController =
        TextEditingController(text: widget.initialCondoCode);
  }

  @override
  void dispose() {
    _condoCodeController.dispose();
    _personalCodeController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final codigo = int.tryParse(_personalCodeController.text.trim());
    if (codigo == null) {
      setState(() => _errorMessage = 'Seu código é só números');
      return;
    }
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      await SupabaseService().solicitarRedefinicaoSenha(
        condoCode: _condoCodeController.text.trim(),
        codigo: codigo,
      );
      if (!mounted) return;
      setState(() {
        _sent = true;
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
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;
    final linkColor = isDark ? AppColors.azulOnDark : AppColors.azul;
    return AlertDialog(
      title: const Text('Esqueci a senha'),
      scrollable: true,
      content: _sent ? _successView() : _formView(),
      actions: _sent
          ? [
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.azul,
                  foregroundColor: AppColors.cardLight,
                ),
                child: const Text('Entendi'),
              ),
            ]
          : [
              TextButton(
                onPressed:
                    _isLoading ? null : () => Navigator.of(context).pop(),
                style: TextButton.styleFrom(
                  foregroundColor: linkColor,
                  // Alvo de toque 48dp (item 1).
                  minimumSize: const Size(48, 48),
                ),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: _isLoading ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.azul,
                  foregroundColor: AppColors.cardLight,
                ),
                child: _isLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.cardLight,
                        ),
                      )
                    : const Text('Enviar pedido'),
              ),
            ],
    );
  }

  Widget _successView() {
    return const Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Pedido enviado ao síndico!',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        SizedBox(height: 8),
        Text(
          'Quando ele aprovar, você recebe uma senha temporária. '
          'Depois de entrar, troque a senha no Perfil.',
        ),
      ],
    );
  }

  Widget _formView() {
    final colorScheme = Theme.of(context).colorScheme;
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
                color: colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: colorScheme.error.withValues(alpha: 0.3),
                ),
              ),
              child: Text(
                _errorMessage!,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colorScheme.error,
                    ),
              ),
            ),
          const Text(
            'Informe os seus códigos. O síndico do condomínio vai '
            'receber o pedido e definir uma senha temporária para você.',
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _condoCodeController,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.next,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
              LengthLimitingTextInputFormatter(6),
            ],
            decoration: const InputDecoration(
              labelText: 'Código do condomínio *',
              prefixIcon: const VadivamIcon(VadivamIcons.keyRound, size: 20),
            ),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Informe o código do condomínio';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _personalCodeController,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _submit(),
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: 'Seu código *',
              hintText: 'Ex: 12',
              prefixIcon: const VadivamIcon(VadivamIcons.badge, size: 20),
            ),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Informe o seu código';
              }
              return null;
            },
          ),
        ],
      ),
    );
  }
}
