import 'package:shared_preferences/shared_preferences.dart';

/// Sessão por turno (a partir da 1.0.26+27): vários porteiros dividem
/// o MESMO celular, revezando a portaria em turnos. A sessão
/// do Supabase persiste (e instalar uma versão nova por cima mantém
/// o último login), então sem uma regra do app as encomendas poderiam
/// ser registradas no nome do porteiro errado.
///
/// A regra é do app, por cima do Supabase Auth — NÃO confundir com o
/// JWT do Supabase (expira em 1h e auto-renova). Ao login, grava-se
/// o instante (`login_at`) e o papel; a sessão do porteiro expira
/// quando passa a duração do turno desde o login (item 6, 1.0.30+31:
/// duração configurável por condomínio, default 12h). Master e
/// síndico não expiram.
///
/// Tudo client-side (SharedPreferences), sem mudança de banco. A
/// verificação acontece só em dois pontos — na splash e ao voltar do
/// fundo — nunca no meio de uma tarefa: quem já está com um
/// formulário aberto não é chutado no meio dele.
///
/// Sessão legada (sem `login_at` gravado, de antes desta versão)
/// NÃO expira: a regra passa a valer a partir do próximo login.
class SessionService {
  static final SessionService _instance = SessionService._internal();
  factory SessionService() => _instance;
  SessionService._internal();

  static const String _loginAtKey = 'pacoti_login_at_ms';
  static const String _loginRoleKey = 'pacoti_login_role';

  /// Item 6 (1.0.30+31): duração do turno por condomínio, em horas.
  /// Gravada no aparelho quando o app carrega as configurações do
  /// condomínio (MainScreen); default 12h = comportamento atual.
  static const String _shiftHoursKey = 'pacoti_logout_horas';
  static const int defaultShiftHours = 12;

  /// Papel ao qual a expiração se aplica (valor de profiles.papel).
  static const String shiftRole = 'porteiro';

  /// Horas configuradas do turno (default 12h).
  Future<int> getShiftHours() async {
    final prefs = await SharedPreferences.getInstance();
    final hours = prefs.getInt(_shiftHoursKey);
    if (hours == null || hours < 1 || hours > 24) return defaultShiftHours;
    return hours;
  }

  /// Grava a duração do turno configurada pelo síndico/master.
  Future<void> cacheShiftHours(int hours) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_shiftHoursKey, hours.clamp(1, 24));
  }

  /// Duração efetiva do turno (horas configuradas, ou 12h).
  Future<Duration> get effectiveShiftDuration async =>
      Duration(hours: await getShiftHours());

  /// Mensagem mostrada no login quando o turno termina.
  Future<String> shiftEndedMessageText() async {
    final hours = await getShiftHours();
    return 'Seu turno de ${hours}h terminou. Faça login novamente.';
  }

  /// Marca o início da sessão (chamar no login bem-sucedido).
  Future<void> markLogin() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
      _loginAtKey,
      DateTime.now().millisecondsSinceEpoch,
    );
  }

  /// Grava o papel da sessão (chamar após carregar o perfil no
  /// login — a regra de expiração depende dele, e na volta do fundo
  /// não se pode depender de rede para descobri-lo).
  Future<void> recordRole(String role) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_loginRoleKey, role);
  }

  /// Limpa os dados da sessão por turno (chamar no logout).
  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_loginAtKey);
    await prefs.remove(_loginRoleKey);
    await prefs.remove(_shiftHoursKey);
  }

  /// True se a sessão atual é de porteiro e já passou da duração
  /// do turno desde o login. Fail-open: sem `login_at`, sem papel
  /// gravado ou com qualquer outro papel, nunca expira.
  Future<bool> isShiftExpired() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_loginRoleKey) != shiftRole) return false;
    final loginAt = prefs.getInt(_loginAtKey);
    if (loginAt == null) return false;
    final elapsed =
        DateTime.now().millisecondsSinceEpoch - loginAt;
    return elapsed > (await effectiveShiftDuration).inMilliseconds;
  }
}
