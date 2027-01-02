import 'package:flutter/material.dart';
import 'package:icons_d2/vadivam.dart';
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
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;
    // Azul de texto/ícone: #2879E4 no claro, #6FA8F0 no escuro.
    final linkColor = isDark ? AppColors.azulOnDark : AppColors.azul;
    // Cor de card do tema (cardTheme.color: branco no claro,
    // #2C2015 no escuro). NÃO usar Theme.of(context).cardColor aqui:
    // ele cai para colorScheme.surface (papelão / #211710).
    final cardColor =
        Theme.of(context).cardTheme.color ?? colorScheme.surface;

    // O fundo manual (isDark ? marrom : papelao) foi removido: o tema
    // já define o scaffoldBackgroundColor dos dois modos. O `isDark`
    // anterior só trocava o fundo e deixava texto marrom70 e
    // superfícies cardLight por cima — era isso que apagava o texto
    // no escuro.
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 32),
              VadivamIcon(VadivamIcons.building,
                size: 64,
                color: linkColor,
              ),
                const SizedBox(height: 16),
                Text(
                  'Seu condomínio',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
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
                        color: colorScheme.onSurfaceVariant,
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
                        icon: VadivamIcon(VadivamIcons.buildingComplexPlus, size: 15),
                        label: Text('Criar condomínio'),
                      ),
                      ButtonSegment<bool>(
                        value: false,
                        icon: VadivamIcon(VadivamIcons.keyRound, size: 15),
                        label: Text('Entrar com código'),
                      ),
                    ],
                    style: SegmentedButton.styleFrom(
                      backgroundColor: cardColor,
                      foregroundColor: colorScheme.onSurface,
                      selectedBackgroundColor: AppColors.azul,
                      selectedForegroundColor: Colors.white,
                      side: BorderSide(color: colorScheme.outline),
                    ),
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
                      prefixIcon: VadivamIcon(VadivamIcons.building, size: 20),
                    ),
                    onSubmitted: (_) => _submit(),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Você receberá um código de convite de 6 letras e números '
                    'para passar aos outros porteiros do condomínio.',
                    style: Theme.of(context).textTheme.bodySmall,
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
                      prefixIcon: VadivamIcon(VadivamIcons.keyRound, size: 20),
                    ),
                    onSubmitted: (_) => _submit(),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Peça o código ao síndico ou a outro porteiro do condomínio.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],

                if (_errorMessage != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: colorScheme.error.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        VadivamIcon(VadivamIcons.circleExclamationPoint,
                            color: colorScheme.error, size: 17),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: colorScheme.error,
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
                      : Text(_isCreateMode
                          ? 'Criar condomínio e entrar'
                          : 'Entrar no condomínio'),
                ),
                const SizedBox(height: 16),
                TextButton.icon(
                  onPressed: _isLoading ? null : _logout,
                  icon: const VadivamIcon(VadivamIcons.logOut, size: 15),
                  label: const Text('Sair da conta'),
                ),
              ],
            ),
          ),
        ),
    );
  }
}
