import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../config/app_theme.dart';
import '../constants/app_version.dart';
import '../services/auth_service.dart';
import '../services/supabase_service.dart';
import '../config/routes.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final Future<String> _versionFuture;
  late final Future<Map<String, dynamic>?> _condoFuture;

  @override
  void initState() {
    super.initState();
    _versionFuture = getAppVersion();
    _condoFuture = SupabaseService().getCurrentCondominium();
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
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.accentRed,
            ),
            child: const Text('Sair'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    SupabaseService().clearCondominiumCache();
    final authService = AuthService();
    await authService.signOut();

    if (context.mounted) {
      Navigator.of(context).pushNamedAndRemoveUntil('/auth', (route) => false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final appTheme = context.watch<AppTheme>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ajustes'),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          // Appearance section
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Text(
              'Aparência',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                  ),
            ),
          ),
          SwitchListTile(
            title: const Text('Tema Escuro'),
            subtitle: Text(
              appTheme.isDark ? 'Ativado' : 'Desativado',
            ),
            secondary: Icon(
              appTheme.isDark ? Icons.dark_mode : Icons.light_mode,
            ),
            value: appTheme.isDark,
            onChanged: (value) {
              appTheme.toggleTheme();
            },
          ),
          const Divider(),

          // Account section
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'Conta',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                  ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.person_outline),
            title: const Text('Meu Perfil'),
            subtitle: const Text('Visualizar e editar perfil'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).pushNamed(AppRoutes.profile);
            },
          ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('Editar Perfil'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).pushNamed(AppRoutes.editProfile);
            },
          ),
          // Condomínio atual: nome e código de convite, para o porteiro
          // passar a outros porteiros do mesmo condomínio. Tocar copia
          // o código.
          FutureBuilder<Map<String, dynamic>?>(
            future: _condoFuture,
            builder: (context, snapshot) {
              final condo = snapshot.data;
              final code = condo?['codigo_convite']?.toString() ?? '';
              return ListTile(
                leading: const Icon(Icons.apartment_outlined),
                title: const Text('Condomínio'),
                subtitle: Text(condo == null
                    ? 'Nenhum condomínio vinculado'
                    : '${condo['nome']} • Código: $code'),
                trailing: condo == null
                    ? null
                    : const Icon(Icons.copy_rounded, size: 20),
                onTap: condo == null || code.isEmpty
                    ? null
                    : () async {
                        await Clipboard.setData(ClipboardData(text: code));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                  'Código de convite copiado! Passe aos outros porteiros do condomínio.'),
                            ),
                          );
                        }
                      },
              );
            },
          ),
          const Divider(),

          // App section
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'Aplicativo',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                  ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.support_agent),
            title: const Text('WhatsApp da Portaria'),
            subtitle: const Text('Configurar número e mensagem'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).pushNamed(AppRoutes.whatsappSettings);
            },
          ),
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: const Text('Política de Privacidade'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).pushNamed(AppRoutes.privacyPolicy);
            },
          ),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('Sobre'),
            subtitle: FutureBuilder<String>(
              future: _versionFuture,
              builder: (context, snapshot) =>
                  Text('Pacoti ${snapshot.data ?? '...'}'),
            ),
          ),
          const Divider(),

          // Logout
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton.icon(
              onPressed: () => _logout(context),
              icon: const Icon(Icons.logout),
              label: const Text('Sair da Conta'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accentRed,
                minimumSize: const Size(double.infinity, 48),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
