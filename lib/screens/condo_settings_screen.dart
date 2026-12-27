import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../services/role_service.dart';
import '../services/session_service.dart';
import '../services/supabase_service.dart';

/// Item 6 (1.0.30+31): configurações por condomínio — só síndico
/// (admin_condominio) e master. O porteiro não vê a entrada em
/// Ajustes e, se chegar aqui por rota direta, vê só a mensagem de
/// acesso restrito. Sem o SQL 012, a tela mostra os defaults atuais
/// (PIN ligado, turno 12h) e o salvar não persiste nada — o app
/// continua funcionando como hoje.
class CondoSettingsScreen extends StatefulWidget {
  const CondoSettingsScreen({super.key});

  @override
  State<CondoSettingsScreen> createState() => _CondoSettingsScreenState();
}

class _CondoSettingsScreenState extends State<CondoSettingsScreen> {
  static const _logoutOptions = [4, 6, 8, 12, 24];

  bool _loading = true;
  bool _saving = false;
  bool _pinEnabled = true;
  int _logoutHours = SessionService.defaultShiftHours;
  // Item 9 (1.0.31+32): início do turno, em minutos desde
  // meia-noite (07:00 = 420).
  int _shiftStartMinutes = SessionService.defaultShiftStartMinutes;
  String? _error;

  String _formatMinutes(int minutes) {
    final h = (minutes ~/ 60).toString().padLeft(2, '0');
    final m = (minutes % 60).toString().padLeft(2, '0');
    return '$h:$m';
  }

  Future<void> _pickShiftStart() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: _shiftStartMinutes ~/ 60,
        minute: _shiftStartMinutes % 60,
      ),
    );
    if (picked != null) {
      setState(
        () => _shiftStartMinutes = picked.hour * 60 + picked.minute,
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (!RoleService().isLoaded) await RoleService().load();
      final settings = await SupabaseService().getCondoSettings();
      if (!mounted) return;
      setState(() {
        _pinEnabled = settings.pinEnabled;
        _logoutHours = settings.logoutHours;
        _shiftStartMinutes = settings.shiftStartMinutes;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await SupabaseService().saveCondoSettings(
        pinEnabled: _pinEnabled,
        logoutHours: _logoutHours,
        shiftStartMinutes: _shiftStartMinutes,
      );
      // A duração e o início do turno valem no aparelho a partir
      // da próxima checagem de sessão (splash / volta do fundo).
      await SessionService().cacheShiftHours(_logoutHours);
      await SessionService().cacheShiftAnchor(
        _shiftStartMinutes,
        hasAnchor: true,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Configurações salvas')),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Não foi possível salvar: $e'),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Configurações do condomínio'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Não foi possível carregar as configurações.\n$_error',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: _load,
                          child: const Text('Tentar de novo'),
                        ),
                      ],
                    ),
                  ),
                )
              : !RoleService().isAdmin
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Acesso restrito — só o síndico ou o master do '
                          'condomínio podem alterar estas configurações.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        SwitchListTile(
                          title: const Text('PIN fixo do morador'),
                          subtitle: const Text(
                            'Quando ligado, o morador pode retirar com o '
                            'PIN fixo de 4 dígitos. Desligado, a retirada '
                            'é só com o código da encomenda.',
                          ),
                          value: _pinEnabled,
                          onChanged: (v) =>
                              setState(() => _pinEnabled = v),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Duração do turno do porteiro',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 8),
                        DropdownButtonFormField<int>(
                          value: _logoutOptions.contains(_logoutHours)
                              ? _logoutHours
                              : SessionService.defaultShiftHours,
                          decoration: const InputDecoration(
                            labelText: 'Logout automático após',
                          ),
                          items: _logoutOptions
                              .map((h) => DropdownMenuItem(
                                    value: h,
                                    child: Text('$h horas'),
                                  ))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setState(() => _logoutHours = v);
                            }
                          },
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Depois desse tempo, o porteiro precisa entrar '
                          'de novo. Vale a partir do próximo login.',
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Início do turno do porteiro',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 8),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Turno começa às'),
                          trailing: TextButton(
                            onPressed: _pickShiftStart,
                            child: Text(
                              _formatMinutes(_shiftStartMinutes),
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium,
                            ),
                          ),
                        ),
                        Text(
                          'O turno encerra no próximo limite da grade a '
                          'partir desse horário: com turnos de '
                          '${_logoutHours}h a partir das '
                          '${_formatMinutes(_shiftStartMinutes)}, um '
                          'porteiro que entra às '
                          '${_formatMinutes(_shiftStartMinutes)} sai '
                          '${_logoutHours}h depois. Sem o SQL 016, vale '
                          'o intervalo em horas a partir do login.',
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
                        const SizedBox(height: 24),
                        FilledButton(
                          onPressed: _saving ? null : _save,
                          child: Text(
                            _saving ? 'Salvando...' : 'Salvar',
                          ),
                        ),
                      ],
                    ),
    );
  }
}
