import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/app_theme.dart';
import '../config/routes.dart';
import '../services/auth_service.dart';
import '../services/role_service.dart';
import '../services/supabase_service.dart';

/// Tela de setup do condomínio: exibida após o login quando o perfil
/// ainda não tem condominio_id (conta antiga, ou cadastro em que a
/// gravação do condomínio falhou).
/// - "Entrar com código" (todo mundo): informa o código de convite de
///   um condomínio existente e vincula o perfil a ele.
/// - "Criar condomínio" (só admin_master): informa o nome, o app cria
///   o condomínio com um código de convite de 6 caracteres e vincula o
///   perfil. Porteiro/morador nunca vê essa opção.
/// Sem condomínio vinculado, não entra no app (o master é a exceção:
/// ele nem chega nesta tela — ver MainScreen._checkCondominium).
class CondoSetupScreen extends StatefulWidget {
  const CondoSetupScreen({super.key});

  @override
  State<CondoSetupScreen> createState() => _CondoSetupScreenState();
}

class _CondoSetupScreenState extends State<CondoSetupScreen> {
  bool _isCreateMode = false;
  bool _isLoading = false;
  String? _errorMessage;

  final _nameController = TextEditingController();
  final _codeController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final supabase = SupabaseService();
      if (_isCreateMode) {
        // Trava no código: só o master cria condomínio (a opção nem
        // aparece para os outros papéis).
        if (!RoleService().canCreateCondominium) {
          throw Exception(
            'Somente o administrador master pode criar condomínios.',
          );
        }
        final name = _nameController.text.trim();
        if (name.isEmpty) {
          throw ArgumentError('Informe o nome do condomínio');
        }
        final condo = await supabase.createCondominium(name);
        await supabase.setCurrentUserCondominium(condo['id'] as String);
      } else {
        final code = _codeController.text.trim();
        if (code.isEmpty) {
          throw ArgumentError('Informe o código de convite');
        }
        final condo = await supabase.getCondominiumByInviteCode(code);
        if (condo == null) {
          throw ArgumentError(
              'Código não encontrado. Confira com o síndico ou com outro porteiro do condomínio.');
        }
        await supabase.setCurrentUserCondominium(condo['id'] as String);
      }
      if (!mounted) return;
      Navigator.of(context).pushReplacementNamed(AppRoutes.home);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e
            .toString()
            .replaceFirst('Invalid argument(s): ', '')
            .replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _logout() async {
    SupabaseService().clearCondominiumCache();
    await AuthService().signOut();
    if (!mounted) return;
    Navigator.of(context)
        .pushNamedAndRemoveUntil(AppRoutes.auth, (route) => false);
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
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 32),
                const Icon(
                  Icons.apartment_rounded,
                  size: 64,
                  color: AppColors.primary,
                ),
                const SizedBox(height: 16),
                Text(
                  'Seu condomínio',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  RoleService().canCreateCondominium
                      ? 'Cada condomínio só enxerga os seus moradores e encomendas. '
                          'Crie o condomínio ou entre com o código de convite.'
                      : 'Cada condomínio só enxerga os seus moradores e encomendas. '
                          'Entre com o código de convite do seu condomínio.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Colors.grey.shade600,
                      ),
                ),
                const SizedBox(height: 32),

                // Alternador Criar / Entrar com código (criar só
                // aparece para o admin_master).
                if (RoleService().canCreateCondominium)
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment<bool>(
                        value: true,
                        icon: Icon(Icons.add_business_rounded, size: 18),
                        label: Text('Criar condomínio'),
                      ),
                      ButtonSegment<bool>(
                        value: false,
                        icon: Icon(Icons.key_rounded, size: 18),
                        label: Text('Entrar com código'),
                      ),
                    ],
                    selected: {_isCreateMode},
                    onSelectionChanged: (selection) {
                      setState(() {
                        _isCreateMode = selection.first;
                        _errorMessage = null;
                      });
                    },
                  ),
                if (RoleService().canCreateCondominium)
                  const SizedBox(height: 24),

                if (_isCreateMode) ...[
                  TextField(
                    controller: _nameController,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                      labelText: 'Nome do condomínio',
                      hintText: 'Ex: Residencial das Flores',
                      prefixIcon: Icon(Icons.apartment_outlined),
                    ),
                    onSubmitted: (_) => _submit(),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Você receberá um código de convite de 6 letras e números '
                    'para passar aos outros porteiros do condomínio.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.grey.shade600,
                        ),
                  ),
                ] else ...[
                  TextField(
                    controller: _codeController,
                    textCapitalization: TextCapitalization.characters,
                    textInputAction: TextInputAction.done,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                          RegExp(r'[A-Za-z0-9]')),
                      LengthLimitingTextInputFormatter(6),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Código de convite',
                      hintText: 'Ex: K7M2PQ',
                      prefixIcon: Icon(Icons.key_outlined),
                    ),
                    onSubmitted: (_) => _submit(),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Peça o código ao síndico ou a outro porteiro do condomínio.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.grey.shade600,
                        ),
                  ),
                ],

                if (_errorMessage != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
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
                ],
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _isLoading ? null : _submit,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(double.infinity, 52),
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
                      : Text(_isCreateMode
                          ? 'Criar condomínio e entrar'
                          : 'Entrar no condomínio'),
                ),
                const SizedBox(height: 16),
                TextButton.icon(
                  onPressed: _isLoading ? null : _logout,
                  icon: const Icon(Icons.logout_rounded, size: 18),
                  label: const Text('Sair da conta'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
