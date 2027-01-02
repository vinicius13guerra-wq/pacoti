import 'package:flutter/material.dart';
import 'package:icons_d2/vadivam.dart';
import 'package:cached_network_image/cached_network_image.dart';

import '../services/auth_service.dart';
import '../services/supabase_service.dart';
import '../models/user_profile.dart';
import '../models/user_role.dart';
import '../config/app_theme.dart';
import '../config/routes.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;
    // Azul de texto/ícone: #2879E4 no claro, #6FA8F0 no escuro.
    final linkColor = isDark ? AppColors.azulOnDark : AppColors.azul;
    return Scaffold(
      appBar: AppBar(title: const Text('Meu Perfil')),
      body: FutureBuilder<UserProfile?>(
        future: SupabaseService().getCurrentUserProfile(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final profile = snapshot.data;

          if (profile == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  children: [
                    VadivamIcon(VadivamIcons.userX,
                      size: 64,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Perfil não encontrado',
                      style: Theme.of(context)
                          .textTheme
                          .bodyLarge
                          ?.copyWith(color: colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            );
          }

          // Código sequencial: é com ele que o usuário entra, junto
          // com a senha.
          final isCodeUser = profile.codigo != null;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                // Avatar
                Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colorScheme.primaryContainer,
                    border: Border.all(
                      color: linkColor.withValues(alpha: 0.3),
                      width: 4,
                    ),
                  ),
                  child: ClipOval(
                    child: profile.avatarUrl != null
                        ? CachedNetworkImage(
                            imageUrl: profile.avatarUrl!,
                            fit: BoxFit.cover,
                            placeholder: (context, url) => VadivamIcon(VadivamIcons.user,
                              size: 60,
                              color: linkColor,
                            ),
                            errorWidget: (context, url, error) => VadivamIcon(VadivamIcons.user,
                              size: 60,
                              color: linkColor,
                            ),
                          )
                        : VadivamIcon(VadivamIcons.user,
                            size: 60,
                            color: linkColor,
                          ),
                  ),
                ),
                const SizedBox(height: 24),

                // Info
                Text(
                  profile.displayName,
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                const SizedBox(height: 24),

                // Código sequencial (só contas por código): é com ele
                // que o usuário entra, junto com a senha.
                if (isCodeUser) ...[
                  _ProfileDetailTile(
                    icon: VadivamIcons.badge,
                    label: 'Seu código',
                    value: '${profile.codigo}',
                  ),
                  const SizedBox(height: 12),
                  _ProfileDetailTile(
                    icon: VadivamIcons.shield,
                    label: 'Papel',
                    value: UserRole.fromString(profile.papel).label,
                  ),
                ],
                const SizedBox(height: 32),

                FilledButton.icon(
                  onPressed: () {
                    Navigator.of(context).pushNamed(AppRoutes.editProfile);
                  },
                  icon: const VadivamIcon(VadivamIcons.pencil, size: 20),
                  label: const Text('Editar Perfil'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(double.infinity, 48),
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (_) => const _ChangePasswordDialog(),
                    );
                  },
                  icon: const VadivamIcon(VadivamIcons.keyRound, size: 20),
                  label: const Text('Alterar senha'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 48),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ProfileDetailTile extends StatelessWidget {
  final VadivamIconData icon;
  final String label;
  final String value;

  const _ProfileDetailTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;
    final linkColor = isDark ? AppColors.azulOnDark : AppColors.azul;
    // Cor de card do tema (cardTheme.color: branco no claro,
    // #2C2015 no escuro). NÃO usar Theme.of(context).cardColor aqui:
    // ele cai para colorScheme.surface (papelão / #211710).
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
          VadivamIcon(icon, size: 17, color: linkColor),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Diálogo para o usuário trocar a própria senha. A troca é feita
/// no Supabase Auth (reautentica com a senha atual).
class _ChangePasswordDialog extends StatefulWidget {
  const _ChangePasswordDialog();

  @override
  State<_ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<_ChangePasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  final _currentController = TextEditingController();
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _isLoading = false;
  bool _currentVisible = false;
  bool _newVisible = false;
  String? _errorMessage;

  @override
  void dispose() {
    _currentController.dispose();
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      await AuthService().changeOwnPassword(
        currentPassword: _currentController.text,
        newPassword: _newController.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Senha alterada!')));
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
    return AlertDialog(
      title: const Text('Alterar senha'),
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
                  color: colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: colorScheme.error.withValues(alpha: 0.3),
                  ),
                ),
                child: Text(
                  _errorMessage!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.error,
                      ),
                ),
              ),
            TextFormField(
              controller: _currentController,
              obscureText: !_currentVisible,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: 'Senha atual *',
                prefixIcon: const VadivamIcon(VadivamIcons.keyRound, size: 20),
                suffixIcon: IconButton(
                  icon: VadivamIcon(
                    _currentVisible
                        ? VadivamIcons.eyeOff
                        : VadivamIcons.eye,
                    size: 20
                  ),
                  onPressed: () =>
                      setState(() => _currentVisible = !_currentVisible),
                ),
              ),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Informe a senha atual';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _newController,
              obscureText: !_newVisible,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: 'Nova senha *',
                hintText: 'Mínimo 6 caracteres',
                prefixIcon: const VadivamIcon(VadivamIcons.keyRound, size: 20),
                suffixIcon: IconButton(
                  icon: VadivamIcon(
                    _newVisible
                        ? VadivamIcons.eyeOff
                        : VadivamIcons.eye,
                    size: 20
                  ),
                  onPressed: () => setState(() => _newVisible = !_newVisible),
                ),
              ),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Informe a nova senha';
                }
                if (value.length < 6) {
                  return 'A senha deve ter no mínimo 6 caracteres';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _confirmController,
              obscureText: true,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              decoration: const InputDecoration(
                labelText: 'Confirmar nova senha *',
                prefixIcon: VadivamIcon(VadivamIcons.keyRound, size: 20),
              ),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Confirme a nova senha';
                }
                if (value != _newController.text) {
                  return 'As senhas não coincidem';
                }
                return null;
              },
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
              : const Text('Alterar'),
        ),
      ],
    );
  }
}
