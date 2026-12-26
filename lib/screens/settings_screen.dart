import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../constants/app_version.dart';
import '../services/auth_service.dart';
import '../services/role_service.dart';
import '../services/supabase_service.dart';
import '../config/routes.dart';
import 'admin_screen.dart';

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
    // Papel do usuário (para mostrar a seção Gestão): o MainScreen já
    // carrega, mas o Ajustes pode abrir por rota direta.
    if (!RoleService().isLoaded) {
      RoleService().load().then((_) {
        if (mounted) setState(() {});
      });
    }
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
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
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
    final colorScheme = Theme.of(context).colorScheme;
    // Cor de card do tema (cardTheme.color: branco no claro,
    // #2C2015 no escuro). NÃO usar Theme.of(context).cardColor aqui:
    // ele cai para colorScheme.surface (papelão / #211710).
    final cardColor =
        Theme.of(context).cardTheme.color ?? colorScheme.surface;

    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          // Appearance section
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Text(
              'APARÊNCIA',
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(color: colorScheme.onSurfaceVariant),
            ),
          ),
          // Seletor de tema: Sistema (segue o aparelho), Claro ou
          // Escuro. O valor reflete o modo salvo — inclusive system.
          ListTile(
            leading: Icon(
              switch (appTheme.themeMode) {
                ThemeMode.dark => Icons.dark_mode,
                ThemeMode.light => Icons.light_mode,
                ThemeMode.system => Icons.brightness_auto,
              },
            ),
            title: const Text('Tema'),
            subtitle: const Text('Aparência do aplicativo'),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.system,
                  icon: Icon(Icons.brightness_auto, size: 18),
                  label: Text('Sistema'),
                ),
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.light,
                  icon: Icon(Icons.light_mode, size: 18),
                  label: Text('Claro'),
                ),
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.dark,
                  icon: Icon(Icons.dark_mode, size: 18),
                  label: Text('Escuro'),
                ),
              ],
              style: SegmentedButton.styleFrom(
                backgroundColor: cardColor,
                foregroundColor: colorScheme.onSurface,
                selectedBackgroundColor: AppColors.azul,
                selectedForegroundColor: Colors.white,
                side: BorderSide(color: colorScheme.outline),
              ),
              selected: {appTheme.themeMode},
              onSelectionChanged: (selection) {
                appTheme.setThemeMode(selection.first);
              },
            ),
          ),
          const Divider(),

          // Account section
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'CONTA',
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(color: colorScheme.onSurfaceVariant),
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
                subtitle: Text(
                  condo == null
                      ? 'Nenhum condomínio vinculado'
                      : '${condo['nome']} • Código: $code',
                ),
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
                                'Código de convite copiado! Passe aos outros porteiros do condomínio.',
                              ),
                            ),
                          );
                        }
                      },
              );
            },
          ),
          const Divider(),

          // Gestão (só administradores):
          // - master: Condomínios, Porteiros e Síndicos (todos).
          // - admin do condomínio: Porteiros e Moradores do seu
          //   condomínio. Moradores continua na barra embaixo; aqui
          //   fica só o atalho para a mesma tela.
          if (RoleService().isAdmin) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                'GESTÃO',
                // Item 5 (Miller): o cabeçalho desta seção usava
                // labelLarge + azul, divergindo de APARÊNCIA/CONTA/
                // APLICATIVO (titleSmall + onSurfaceVariant) — agora
                // todas as seções usam o mesmo estilo.
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(color: colorScheme.onSurfaceVariant),
              ),
            ),
            if (RoleService().isMaster) ...[
              ListTile(
                leading: const Icon(Icons.apartment_outlined),
                title: const Text('Condomínios'),
                subtitle: const Text('Criar e ver todos os condomínios'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.of(context).pushNamed(
                    AppRoutes.admin,
                    arguments: AdminSection.condominios,
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.security_outlined),
                title: const Text('Porteiros'),
                subtitle: const Text('Ver e cadastrar porteiros'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.of(context).pushNamed(
                    AppRoutes.admin,
                    arguments: AdminSection.porteiros,
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.admin_panel_settings_outlined),
                title: const Text('Síndicos'),
                subtitle: const Text('Ver administradores de condomínio'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.of(context).pushNamed(
                    AppRoutes.admin,
                    arguments: AdminSection.sindicos,
                  );
                },
              ),
            ],
            if (RoleService().isCondoAdmin) ...[
              ListTile(
                leading: const Icon(Icons.security_outlined),
                title: const Text('Porteiros'),
                subtitle: const Text('Ver e cadastrar porteiros'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.of(context).pushNamed(
                    AppRoutes.admin,
                    arguments: AdminSection.porteiros,
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.people_outline_rounded),
                title: const Text('Moradores'),
                subtitle: const Text('Ver moradores do condomínio'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.of(context).pushNamed(AppRoutes.residents);
                },
              ),
            ],
            // Item 6 (1.0.30+31): PIN fixo e duração do turno, por
            // condomínio — só síndico e master.
            ListTile(
              leading: const Icon(Icons.settings_applications_outlined),
              title: const Text('Configurações do condomínio'),
              subtitle: const Text('PIN de retirada e duração do turno'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(context).pushNamed(AppRoutes.condoSettings);
              },
            ),
            // Item 16 (1.0.30+31): a mensagem do WhatsApp agora fica
            // em GESTÃO — a tela era aberta por qualquer papel, mas
            // o salvar falhava por RLS sem explicar. Só admin/síndico
            // veem esta seção.
            ListTile(
              leading: const Icon(Icons.support_agent),
              title: const Text('WhatsApp da Portaria'),
              subtitle: const Text('Configurar número e mensagem'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(context).pushNamed(AppRoutes.whatsappSettings);
              },
            ),
            const Divider(),
          ],

          // App section
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'APLICATIVO',
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(color: colorScheme.onSurfaceVariant),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: const Text('Política de Privacidade'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).pushNamed(AppRoutes.privacyPolicy);
            },
          ),
          // Item 18 (1.0.30+31): Termos de Uso — sem trava de aceite.
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: const Text('Termos de Uso'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).pushNamed(AppRoutes.termsOfUse);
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
                backgroundColor: AppColors.error,
                minimumSize: const Size(double.infinity, 48),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
