import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:icons_d2/vadivam.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../constants/app_version.dart';
import '../services/role_service.dart';
import '../services/session_flow.dart';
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
    await SessionFlow.logout(
      context,
      title: 'Sair da conta',
      content: 'Deseja realmente sair?',
      confirmLabel: 'Sair',
      confirmStyle: FilledButton.styleFrom(backgroundColor: AppColors.error),
    );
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
          // Seletor de tema: Claro, Automático (segue o aparelho) ou
          // Escuro. O valor reflete o modo salvo — inclusive system.
          // O ícone do modo system é `contrast` (Task 4, 1.0.38+39):
          // `sunMoon` lia como um sol; o mesmo vale para o ícone
          // do meio do switch abaixo.
          ListTile(
            leading: VadivamIcon(
              switch (appTheme.themeMode) {
                ThemeMode.dark => VadivamIcons.moon,
                ThemeMode.light => VadivamIcons.sun,
                ThemeMode.system => VadivamIcons.contrast,
              },
              size: 20
            ),
            title: const Text('Tema'),
            subtitle: const Text('Aparência do aplicativo'),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _ThemeSwitch(
              key: const ValueKey('theme_switch'),
              mode: appTheme.themeMode,
              onChanged: appTheme.setThemeMode,
              cardColor: cardColor,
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
            leading: const VadivamIcon(VadivamIcons.user, size: 20),
            title: const Text('Meu Perfil'),
            subtitle: const Text('Visualizar e editar perfil'),
            trailing: const VadivamIcon(VadivamIcons.chevronRight, size: 20),
            onTap: () {
              Navigator.of(context).pushNamed(AppRoutes.profile);
            },
          ),
          ListTile(
            leading: const VadivamIcon(VadivamIcons.pencil, size: 20),
            title: const Text('Editar Perfil'),
            trailing: const VadivamIcon(VadivamIcons.chevronRight, size: 20),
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
                leading: const VadivamIcon(VadivamIcons.building, size: 20),
                title: const Text('Condomínio'),
                subtitle: Text(
                  condo == null
                      ? 'Nenhum condomínio vinculado'
                      : '${condo['nome']} • Código: $code',
                ),
                trailing: condo == null
                    ? null
                    : const VadivamIcon(VadivamIcons.copy, size: 17),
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
                leading: const VadivamIcon(VadivamIcons.building, size: 20),
                title: const Text('Condomínios'),
                subtitle: const Text('Criar e ver todos os condomínios'),
                trailing: const VadivamIcon(VadivamIcons.chevronRight, size: 20),
                onTap: () {
                  Navigator.of(context).pushNamed(
                    AppRoutes.admin,
                    arguments: AdminSection.condominios,
                  );
                },
              ),
              ListTile(
                leading: const VadivamIcon(VadivamIcons.shield, size: 20),
                title: const Text('Porteiros'),
                subtitle: const Text('Ver e cadastrar porteiros'),
                trailing: const VadivamIcon(VadivamIcons.chevronRight, size: 20),
                onTap: () {
                  Navigator.of(context).pushNamed(
                    AppRoutes.admin,
                    arguments: AdminSection.porteiros,
                  );
                },
              ),
              ListTile(
                leading: const VadivamIcon(VadivamIcons.shieldCog, size: 20),
                title: const Text('Síndicos'),
                subtitle: const Text('Ver administradores de condomínio'),
                trailing: const VadivamIcon(VadivamIcons.chevronRight, size: 20),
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
                leading: const VadivamIcon(VadivamIcons.shield, size: 20),
                title: const Text('Porteiros'),
                subtitle: const Text('Ver e cadastrar porteiros'),
                trailing: const VadivamIcon(VadivamIcons.chevronRight, size: 20),
                onTap: () {
                  Navigator.of(context).pushNamed(
                    AppRoutes.admin,
                    arguments: AdminSection.porteiros,
                  );
                },
              ),
              ListTile(
                leading: const VadivamIcon(VadivamIcons.usersRound, size: 20),
                title: const Text('Moradores'),
                subtitle: const Text('Ver moradores do condomínio'),
                trailing: const VadivamIcon(VadivamIcons.chevronRight, size: 20),
                onTap: () {
                  Navigator.of(context).pushNamed(AppRoutes.residents);
                },
              ),
            ],
            // Item 6 (1.0.30+31): PIN fixo e duração do turno, por
            // condomínio — só síndico e master.
            ListTile(
              leading: const VadivamIcon(VadivamIcons.settings, size: 20),
              title: const Text('Configurações do condomínio'),
              subtitle: const Text('PIN de retirada e duração do turno'),
              trailing: const VadivamIcon(VadivamIcons.chevronRight, size: 20),
              onTap: () {
                Navigator.of(context).pushNamed(AppRoutes.condoSettings);
              },
            ),
            // Item 16 (1.0.30+31): a mensagem do WhatsApp agora fica
            // em GESTÃO — a tela era aberta por qualquer papel, mas
            // o salvar falhava por RLS sem explicar. Só admin/síndico
            // veem esta seção.
            ListTile(
              leading: const VadivamIcon(VadivamIcons.headset, size: 20),
              title: const Text('WhatsApp da Portaria'),
              subtitle: const Text('Configurar número e mensagem'),
              trailing: const VadivamIcon(VadivamIcons.chevronRight, size: 20),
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
            leading: const VadivamIcon(VadivamIcons.shieldQuestionMark, size: 20),
            title: const Text('Política de Privacidade'),
            trailing: const VadivamIcon(VadivamIcons.chevronRight, size: 20),
            onTap: () {
              Navigator.of(context).pushNamed(AppRoutes.privacyPolicy);
            },
          ),
          // Item 18 (1.0.30+31): Termos de Uso — sem trava de aceite.
          ListTile(
            leading: const VadivamIcon(VadivamIcons.fileText, size: 20),
            title: const Text('Termos de Uso'),
            trailing: const VadivamIcon(VadivamIcons.chevronRight, size: 20),
            onTap: () {
              Navigator.of(context).pushNamed(AppRoutes.termsOfUse);
            },
          ),
          ListTile(
            leading: const VadivamIcon(VadivamIcons.info, size: 20),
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
              icon: const VadivamIcon(VadivamIcons.logOut, size: 20),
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

/// Chave de tema com 3 posicoes (Claro | Automatico | Escuro).
///
/// Trilho arredondado com um thumb azul animado ([AnimatedAlign]);
/// tocar num lado move o thumb e arrastar o thumb tambem move.
/// So o controle visual muda - o estado e a persistencia continuam
/// em [AppTheme.setThemeMode].
class _ThemeSwitch extends StatefulWidget {
  const _ThemeSwitch({
    super.key,
    required this.mode,
    required this.onChanged,
    required this.cardColor,
  });

  final ThemeMode mode;
  final ValueChanged<ThemeMode> onChanged;
  final Color cardColor;

  @override
  State<_ThemeSwitch> createState() => _ThemeSwitchState();
}

class _ThemeSwitchState extends State<_ThemeSwitch> {
  static const _modes = [ThemeMode.light, ThemeMode.system, ThemeMode.dark];
  static const _labels = ['Claro', 'Automático', 'Escuro'];
  // Task 4 (1.0.38+39): o meio é `contrast`, não `sunMoon` (que
  // lia como sol). Os três ícones têm tamanho 20 — a Task 1 os
  // tinha reduzido para 13 (16 × 0,83), pequeno demais para o
  // `contrast` se ler. "Automático" (10 caracteres) ainda cabe
  // em 1/3 da largura: ícone 20 + gap 4 + texto ~68px ≈ 92px,
  // contra ~109px por terço numa tela de 360px (~96px em 320px).
  static const _icons = [
    VadivamIcons.sun,
    VadivamIcons.contrast,
    VadivamIcons.moon,
  ];

  /// Posicao x do dedo durante o arraste (null quando nao arrastando).
  double? _dragX;

  int get _index => _modes.indexOf(widget.mode);

  void _select(int index) {
    if (index != _index) widget.onChanged(_modes[index]);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final dragging = _dragX != null;
        final alignment = dragging
            ? Alignment(((_dragX! / width) * 2 - 1).clamp(-1.0, 1.0), 0)
            : Alignment(_index == 0 ? -1 : _index == 2 ? 1 : 0, 0);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragUpdate: (details) {
            setState(() {
              _dragX = details.localPosition.dx.clamp(0.0, width);
            });
          },
          onHorizontalDragEnd: (_) {
            final target =
                ((_dragX ?? 0) / width * _modes.length).floor().clamp(0, 2);
            setState(() => _dragX = null);
            _select(target);
          },
          onHorizontalDragCancel: () => setState(() => _dragX = null),
          child: Container(
            height: 48,
            decoration: BoxDecoration(
              color: widget.cardColor,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: colorScheme.outline),
            ),
            child: Stack(
              children: [
                AnimatedAlign(
                  alignment: alignment,
                  duration: dragging
                      ? Duration.zero
                      : const Duration(milliseconds: 200),
                  curve: Curves.easeInOut,
                  child: FractionallySizedBox(
                    widthFactor: 1 / _modes.length,
                    child: Container(
                      height: 40,
                      margin: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: AppColors.azul,
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (int i = 0; i < _modes.length; i++)
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _select(i),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              VadivamIcon(
                                _icons[i],
                                size: 20,
                                color: i == _index
                                    ? Colors.white
                                    : colorScheme.onSurface,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _labels[i],
                                style: TextStyle(
                                  fontSize: 13,
                                  color: i == _index
                                      ? Colors.white
                                      : colorScheme.onSurface,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
