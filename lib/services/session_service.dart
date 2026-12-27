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
/// Item 9 (1.0.31+32): com a âncora configurada (SQL 016,
/// turno_inicio_min em configuracoes_condominio), o fim do turno
/// deixa de ser "login + intervalo" e passa a ser o próximo
/// limite da grade âncora + k × intervalo. Ex.: âncora 13:54,
/// intervalo 6h -> limites 13:54/19:54/01:54/07:54; um turno
/// começado às 13:54 encerra às 19:54. Sem âncora configurada
/// (016 não rodado), vale o comportamento atual (intervalo em
/// horas a partir do login). A âncora é hora de parede local —
/// o cálculo usa DateTime local (o Brasil não tem DST desde
/// 2019, então somar Duration não desloca a hora de parede).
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

  /// Item 9 (1.0.31+32): início do turno por condomínio, em
  /// minutos desde meia-noite (07:00 = 420). Gravada no aparelho
  /// junto com a duração (MainScreen / tela de configurações);
  /// default 07:00. A âncora só vale quando [_hasShiftAnchorKey]
  /// é true — sem a 016, o aparelho não tem âncora e a sessão
  /// usa o comportamento atual (intervalo a partir do login).
  static const String _shiftAnchorKey = 'pacoti_turno_inicio_min';
  static const String _hasShiftAnchorKey = 'pacoti_turno_ancora';
  static const int defaultShiftStartMinutes = 420; // 07:00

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

  /// Âncora do turno + se ela existe (SQL 016 rodado e valor
  /// carregado). Minutos fora de 0–1439 voltam para 07:00.
  Future<({int minutes, bool hasAnchor})> getShiftAnchor() async {
    final prefs = await SharedPreferences.getInstance();
    final minutes = prefs.getInt(_shiftAnchorKey);
    return (
      minutes: (minutes == null || minutes < 0 || minutes > 1439)
          ? defaultShiftStartMinutes
          : minutes,
      hasAnchor: prefs.getBool(_hasShiftAnchorKey) ?? false,
    );
  }

  /// Grava a âncora do turno. [hasAnchor] false = SQL 016 não
  /// rodado (ou sem valor): a sessão volta ao comportamento
  /// atual (intervalo a partir do login).
  Future<void> cacheShiftAnchor(
    int minutes, {
    required bool hasAnchor,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_shiftAnchorKey, minutes.clamp(0, 1439));
    await prefs.setBool(_hasShiftAnchorKey, hasAnchor);
  }

  /// Duração efetiva do turno (horas configuradas, ou 12h).
  Future<Duration> get effectiveShiftDuration async =>
      Duration(hours: await getShiftHours());

  /// Mensagem mostrada no login quando o turno termina.
  Future<String> shiftEndedMessageText() async {
    final hours = await getShiftHours();
    return 'Seu turno de ${hours}h terminou. Faça login novamente.';
  }

  /// Próximo limite do turno depois de [loginAt] (hora local).
  /// Limites = âncora + k × intervalo, repetidos todo dia.
  /// Login exatamente na âncora encerra no limite SEGUINTE
  /// (13:54 + 6h -> 19:54, não na hora).
  static DateTime nextShiftBoundary(
    DateTime loginAt,
    int anchorMinutes,
    int intervalHours,
  ) {
    final anchor = DateTime(loginAt.year, loginAt.month, loginAt.day)
        .add(Duration(minutes: anchorMinutes.clamp(0, 1439)));
    final step = Duration(hours: intervalHours.clamp(1, 24));
    var boundary = anchor;
    while (!boundary.isAfter(loginAt)) {
      boundary = boundary.add(step);
    }
    return boundary;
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
    await prefs.remove(_shiftAnchorKey);
    await prefs.remove(_hasShiftAnchorKey);
  }

  /// True se a sessão atual é de porteiro e o turno acabou.
  /// Com âncora (016): acabou no próximo limite da grade depois
  /// do login. Sem âncora: passou da duração do turno desde o
  /// login. Fail-open: sem `login_at`, sem papel gravado ou com
  /// qualquer outro papel, nunca expira.
  Future<bool> isShiftExpired() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_loginRoleKey) != shiftRole) return false;
    final loginAt = prefs.getInt(_loginAtKey);
    if (loginAt == null) return false;
    final login = DateTime.fromMillisecondsSinceEpoch(loginAt);
    final anchor = await getShiftAnchor();
    if (anchor.hasAnchor) {
      final end = nextShiftBoundary(
        login,
        anchor.minutes,
        await getShiftHours(),
      );
      return !DateTime.now().isBefore(end);
    }
    final elapsed =
        DateTime.now().millisecondsSinceEpoch - loginAt;
    return elapsed > (await effectiveShiftDuration).inMilliseconds;
  }
}
