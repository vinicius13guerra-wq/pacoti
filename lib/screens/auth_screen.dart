import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/app_theme.dart';
import '../config/routes.dart';
import '../services/auth_service.dart';
import '../services/supabase_service.dart';

/// Tela de login redesenhada: formulário simples de e-mail + senha,
/// sem abas. O cadastro fica num botão separado ("Criar conta") que
/// abre um pop-up com nome, e-mail, CPF (com validação dos dígitos
/// verificadores), senha + confirmação e papel (porteiro/morador).
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _isLoading = false;
  bool _passwordVisible = false;
  String? _errorMessage;

  /// Login com Apple desligado por enquanto: o botão some da tela, mas
  /// o método `AuthService.signInWithApple` e o `_signInWithApple`
  /// abaixo continuam no código para habilitar futuramente — basta
  /// trocar esta flag para true.
  static const bool _appleSignInEnabled = false;

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signInWithEmail() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      _showError('Preencha e-mail e senha');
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

  Future<void> _showSignUpDialog() async {
    final created = await showDialog<bool>(
      context: context,
      builder: (_) => const _SignUpDialog(),
    );
    // Conta criada no pop-up: entra direto (o gate de condomínio
    // continua valendo depois do login).
    if (created == true &&
        mounted &&
        AuthService().currentUser != null) {
      Navigator.of(context).pushReplacementNamed('/home');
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
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 16),

                  // Logo
                  Center(
                    child: Container(
                      width: 88,
                      height: 88,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(22),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.3),
                            blurRadius: 24,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: Image.asset(
                          'assets/images/logo.png',
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stackTrace) {
                            return Container(
                              width: 88,
                              height: 88,
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    AppColors.primary,
                                    Color(0xFF00BFA5)
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(22),
                              ),
                              child: const Icon(
                                Icons.inventory_2_rounded,
                                size: 44,
                                color: Colors.white,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  Text(
                    'Pacoti',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          color: isDark ? Colors.white : AppColors.onSurface,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.2,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Gerenciamento de Encomendas',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: isDark
                              ? Colors.grey.shade400
                              : Colors.grey.shade600,
                        ),
                  ),
                  Text(
                    'Para condomínios',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.grey.shade500,
                        ),
                  ),
                  const SizedBox(height: 32),

                  // Mensagem de erro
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
                          const Icon(Icons.error_outline,
                              color: AppColors.accentRed, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: const TextStyle(
                                color: AppColors.accentRed,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                  // E-mail
                  TextField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'E-mail',
                      hintText: 'voce@email.com',
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Senha
                  TextField(
                    controller: _passwordController,
                    obscureText: !_passwordVisible,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _signInWithEmail(),
                    decoration: InputDecoration(
                      labelText: 'Senha',
                      prefixIcon: const Icon(Icons.lock_outlined),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _passwordVisible
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                        onPressed: () => setState(
                            () => _passwordVisible = !_passwordVisible),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Entrar
                  FilledButton(
                    onPressed: _isLoading ? null : _signInWithEmail,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(double.infinity, 54),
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
                        : const Text(
                            'Entrar',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w600),
                          ),
                  ),
                  const SizedBox(height: 24),

                  // Criar conta (botão separado)
                  Text(
                    'Ainda não tem conta?',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.grey.shade600,
                        ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _isLoading ? null : _showSignUpDialog,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 54),
                      side: BorderSide(
                          color: AppColors.primary.withValues(alpha: 0.6)),
                    ),
                    child: const Text(
                      'Criar conta',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                  ),

                  // Apple Sign-In (desligado por enquanto — ver
                  // _appleSignInEnabled no topo da classe).
                  if (_appleSignInEnabled) ...[
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: _isLoading ? null : _signInWithApple,
                      icon: const Icon(Icons.apple, size: 28),
                      label: Text(
                        _isLoading ? 'Entrando...' : 'Entrar com Apple',
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 54),
                        side: BorderSide(color: Colors.grey.shade300),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),

                  // Política de privacidade
                  Center(
                    child: TextButton.icon(
                      onPressed: () {
                        Navigator.of(context)
                            .pushNamed(AppRoutes.privacyPolicy);
                      },
                      icon: const Icon(Icons.privacy_tip_outlined, size: 18),
                      label: const Text('Política de Privacidade'),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Máscara de CPF: formata os dígitos como 000.000.000-00 enquanto o
/// usuário digita (usar junto com FilteringTextInputFormatter.digitsOnly).
class _CpfInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    final limited = digits.length > 11 ? digits.substring(0, 11) : digits;
    final buffer = StringBuffer();
    for (var i = 0; i < limited.length; i++) {
      if (i == 3 || i == 6) buffer.write('.');
      if (i == 9) buffer.write('-');
      buffer.write(limited[i]);
    }
    final formatted = buffer.toString();
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

/// Validação de CPF (algoritmo local, sem API): 11 dígitos, rejeita
/// sequências de dígitos repetidos e confere os dois dígitos
/// verificadores.
bool _isValidCpf(String value) {
  final digits = value.replaceAll(RegExp(r'\D'), '');
  if (digits.length != 11) return false;
  // 000.000.000-00, 111.111.111-11 etc. passam na conta dos dígitos,
  // então são rejeitados explicitamente.
  if (RegExp(r'^(\d)\1{10}$').hasMatch(digits)) return false;

  var sum = 0;
  for (var i = 0; i < 9; i++) {
    sum += int.parse(digits[i]) * (10 - i);
  }
  var firstCheck = (sum * 10) % 11;
  if (firstCheck == 10) firstCheck = 0;
  if (firstCheck != int.parse(digits[9])) return false;

  sum = 0;
  for (var i = 0; i < 10; i++) {
    sum += int.parse(digits[i]) * (11 - i);
  }
  var secondCheck = (sum * 10) % 11;
  if (secondCheck == 10) secondCheck = 0;
  return secondCheck == int.parse(digits[10]);
}

/// Pop-up de cadastro: nome completo, e-mail, CPF, senha + confirmação,
/// papel (porteiro/morador) e código do condomínio (obrigatório,
/// validado contra condominios.codigo_convite ANTES de criar a conta).
/// Papéis de admin nunca são oferecidos aqui: só o master promove
/// alguém depois. Devolve true quando a conta foi criada.
class _SignUpDialog extends StatefulWidget {
  const _SignUpDialog();

  @override
  State<_SignUpDialog> createState() => _SignUpDialogState();
}

class _SignUpDialogState extends State<_SignUpDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _cpfController = TextEditingController();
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

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _cpfController.dispose();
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
    final condo = await SupabaseService()
        .getCondominiumByInviteCode(_codeController.text.trim());
    if (condo == null) {
      if (!mounted) return;
      setState(() {
        _errorMessage =
            'Código de condomínio inválido. Peça o código ao síndico ou ao administrador do condomínio.';
        _isLoading = false;
      });
      return;
    }

    try {
      final authService = AuthService();
      await authService.signUpWithEmail(
        _emailController.text.trim(),
        _passwordController.text,
      );

      final user = authService.currentUser;
      if (user != null) {
        // Nome completo -> nome + sobrenome (o perfil hoje só tem
        // esses campos; CPF e papel são gravados logo abaixo).
        final parts =
            _nameController.text.trim().split(RegExp(r'\s+'));
        await SupabaseService().createUserProfile(
          user.uid,
          nome: parts.first,
          sobrenome:
              parts.length > 1 ? parts.sublist(1).join(' ') : '',
        );
        // CPF, papel e condomínio: colunas criadas no Supabase
        // (profiles.cpf/papel em 21/12/2026, condominio_id na
        // migration 001). Se a gravação falhar, não bloqueia o
        // cadastro — a conta já foi criada acima e a tela de setup
        // pede o código depois do login.
        try {
          await SupabaseService().updateUserProfile(user.uid, {
            'cpf': _cpfController.text.replaceAll(RegExp(r'\D'), ''),
            'papel': _papel, // 'porteiro' ou 'morador'
            'condominio_id': condo['id'] as String,
          });
        } catch (_) {
          // Perfil criado sem CPF/papel/condomínio; o cadastro segue
          // para /home.
        }
      }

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
      title: const Text('Criar conta'),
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
                  color: AppColors.accentRed.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.accentRed.withValues(alpha: 0.3),
                  ),
                ),
                child: Text(
                  _errorMessage!,
                  style: const TextStyle(
                    color: AppColors.accentRed,
                    fontSize: 13,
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
                prefixIcon: Icon(Icons.person_outlined),
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Informe seu nome completo';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),

            // E-mail
            TextFormField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'E-mail *',
                hintText: 'voce@email.com',
                prefixIcon: Icon(Icons.email_outlined),
              ),
              validator: (value) {
                final email = value?.trim() ?? '';
                if (email.isEmpty) return 'Informe seu e-mail';
                if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                    .hasMatch(email)) {
                  return 'Informe um e-mail válido';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),

            // CPF
            TextFormField(
              controller: _cpfController,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.next,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                _CpfInputFormatter(),
              ],
              decoration: const InputDecoration(
                labelText: 'CPF *',
                hintText: '000.000.000-00',
                prefixIcon: Icon(Icons.badge_outlined),
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Informe seu CPF';
                }
                if (!_isValidCpf(value)) return 'CPF inválido';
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
                prefixIcon: const Icon(Icons.lock_outlined),
                suffixIcon: IconButton(
                  icon: Icon(
                    _passwordVisible
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                  ),
                  onPressed: () => setState(
                      () => _passwordVisible = !_passwordVisible),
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
                prefixIcon: const Icon(Icons.lock_outlined),
                suffixIcon: IconButton(
                  icon: Icon(
                    _confirmPasswordVisible
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                  ),
                  onPressed: () => setState(() =>
                      _confirmPasswordVisible = !_confirmPasswordVisible),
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
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    label: const Text('Porteiro'),
                    avatar: const Icon(Icons.security_outlined, size: 18),
                    selected: _papel == 'porteiro',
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
                    avatar: const Icon(Icons.home_outlined, size: 18),
                    selected: _papel == 'morador',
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
                prefixIcon: Icon(Icons.key_outlined),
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
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Colors.grey.shade600,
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
              : const Text('Criar conta'),
        ),
      ],
    );
  }
}
