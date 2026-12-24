import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import 'role_service.dart';
import 'session_service.dart';
import 'supabase_service.dart';

// --- Autenticação por Supabase Auth (a partir da 1.0.16+17) ---
//
// O backend antigo de autenticação foi removido completamente do
// app. O login continua sendo por códigos (código do condomínio +
// código pessoal + senha): por baixo, o Supabase Auth usa um e-mail
// interno sintetizado que NUNCA é mostrado ao usuário:
//   u{codigo}@c{condominioId sem hífens}.pacoti.app
//
// A senha agora é a senha REAL do Supabase Auth — a que o usuário
// escolheu no cadastro. Não existe mais senha derivada nem hash em
// profiles.senha_hash (a coluna e a função verificar_senha foram
// removidas na migration 003).
//
// IMPORTANTE: a confirmação de e-mail do Supabase Auth precisa estar
// DESLIGADA (Dashboard > Authentication > Providers > Email >
// "Confirm email" off). O e-mail sintetizado é de um domínio falso
// (.pacoti.app) que não recebe e-mail: com a confirmação ligada, o
// signUp cria o usuário mas não devolve sessão e o login falha.

class AuthService {
  static final AuthService _instance = AuthService._internal();
  factory AuthService() => _instance;
  AuthService._internal();

  GoTrueClient get _auth => Supabase.instance.client.auth;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  /// E-mail interno (sintético) de um usuário por código. Nunca é
  /// exibido ao usuário.
  static String syntheticEmail(String condoId, int codigo) {
    final clean = condoId.replaceAll('-', '');
    return 'u$codigo@c$clean.pacoti.app';
  }

  User? get currentUser => _auth.currentUser;

  Stream<AuthState> get authStateChanges => _auth.onAuthStateChange;

  bool get isAuthenticated => _auth.currentUser != null;

  /// Cliente Supabase separado, só para cadastrar outro usuário
  /// (síndico/master): criar a conta no cliente principal trocaria
  /// a sessão de quem está logado. Este cliente usa fluxo implícito
  /// e guarda a sessão só em memória — nunca toca na sessão do
  /// cliente principal. Deslogado logo após cada cadastro.
  SupabaseClient? _secondaryClient;

  SupabaseClient _secondaryAuth() {
    _secondaryClient ??= SupabaseClient(
      SupabaseConfig.supabaseUrl,
      SupabaseConfig.supabaseAnonKey,
      authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit),
    );
    return _secondaryClient!;
  }

  /// Login por códigos: código do condomínio + código pessoal + senha.
  Future<void> signInWithCode({
    required String condoId,
    required int codigo,
    required String password,
  }) async {
    _setLoading(true);
    try {
      final email = syntheticEmail(condoId, codigo);
      await _auth.signInWithPassword(email: email, password: password);
      // S1: conta desativada (excluída) não entra — desloga e avisa,
      // sem recriar o perfil.
      final uid = _auth.currentUser?.id;
      if (uid != null && await SupabaseService().isUserBlocked(uid)) {
        await _auth.signOut();
        throw const BlockedAccountException();
      }
      // Sessão por turno: marca o início do turno do porteiro.
      await SessionService().markLogin();
    } on AuthException catch (e) {
      if (e.message.contains('Invalid login credentials')) {
        throw Exception('Código ou senha incorretos');
      }
      throw Exception('Erro ao entrar: ${e.message}');
    } finally {
      _setLoading(false);
    }
  }

  /// Cadastro por códigos: nome + senha + papel + condomínio. O
  /// código sequencial é alocado no banco (atômico) e o e-mail do
  /// Supabase Auth é sintetizado. Devolve o código gerado — a tela
  /// mostra para o usuário guardar. [useSecondaryInstance] é true
  /// quando quem cadastra é o síndico/master (a sessão dele não
  /// pode mudar).
  Future<int> signUpWithCode({
    required String condoId,
    required String nome,
    required String senha,
    required String papel,
    bool useSecondaryInstance = false,
  }) async {
    _setLoading(true);
    try {
      final auth = useSecondaryInstance ? _secondaryAuth().auth : _auth;
      Exception? lastError;
      for (var attempt = 0; attempt < 2; attempt++) {
        final codigo = await SupabaseService().allocateCodigo(condoId);
        final email = syntheticEmail(condoId, codigo);
        AuthResponse resp;
        try {
          resp = await auth.signUp(email: email, password: senha);
        } on AuthException catch (e) {
          // E-mail já existe (o contador foi reiniciado, por ex.):
          // tenta com outro código.
          if (e.message.contains('already registered')) {
            lastError = Exception('Este usuário já existe');
            continue;
          }
          throw Exception(_friendlySignUpError(e));
        }
        final uid = resp.user?.id;
        if (uid == null || resp.session == null) {
          // signUp sem sessão = confirmação de e-mail ligada no
          // Supabase (o e-mail sintetizado não recebe e-mail).
          throw Exception(
            'Não foi possível criar a sessão. Desative a confirmação de e-mail no Supabase (Authentication > Providers > Email > Confirm email).',
          );
        }
        try {
          final parts = nome.trim().split(RegExp(r'\s+'));
          // O perfil é criado com o MESMO cliente da conta: no
          // cadastro feito pelo síndico/master (cliente secundário),
          // é a sessão do novo usuário que cria o próprio perfil —
          // o RLS só permite inserir a própria linha (C1/C2).
          final profileClient = useSecondaryInstance
              ? _secondaryAuth()
              : Supabase.instance.client;
          await SupabaseService().createUserProfile(
            uid,
            nome: parts.first,
            sobrenome: parts.length > 1 ? parts.sublist(1).join(' ') : '',
            client: profileClient,
          );
          await SupabaseService().updateUserProfile(uid, {
            'papel': papel,
            'condominio_id': condoId,
            'codigo': codigo,
          }, client: profileClient);
        } catch (_) {
          // Perfil não foi criado: a conta do Supabase Auth fica
          // órfã (sem perfil, não entra no app) — sem service key
          // não dá para apagar pelo app. Tenta de novo com outro
          // código (o código alocado fica como lacuna na sequência
          // — aceitável).
          lastError = Exception(
            'Não foi possível criar o perfil. Tente novamente.',
          );
          continue;
        }
        if (useSecondaryInstance) {
          try {
            await _secondaryAuth().auth.signOut();
          } catch (_) {}
        }
        // Sessão por turno: o cadastro feito pelo próprio usuário
        // deixa ele logado no cliente principal — marca o turno.
        // (Cadastro pelo síndico/master usa o cliente secundário e
        // não muda a sessão de quem cadastrou.)
        if (!useSecondaryInstance) {
          await SessionService().markLogin();
        }
        return codigo;
      }
      throw lastError ??
          Exception('Não foi possível criar a conta. Tente novamente.');
    } finally {
      _setLoading(false);
    }
  }

  String _friendlySignUpError(AuthException e) {
    final msg = e.message;
    if (msg.contains('Password should be at least 6 characters')) {
      return 'Senha muito fraca (mínimo 6 caracteres)';
    }
    if (msg.contains('Invalid email') || msg.contains('invalid')) {
      return 'Código inválido';
    }
    return 'Erro ao criar conta: $msg';
  }

  /// Troca a própria senha (tela Perfil): reautentica com a senha
  /// atual e grava a nova no Supabase Auth.
  Future<void> changeOwnPassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('Usuário não autenticado');
    final email = user.email;
    if (email == null) throw Exception('Conta sem e-mail');
    try {
      await _auth.signInWithPassword(email: email, password: currentPassword);
    } on AuthException catch (e) {
      if (e.message.contains('Invalid login credentials')) {
        throw Exception('Senha atual incorreta');
      }
      throw Exception('Erro ao trocar a senha: ${e.message}');
    }
    try {
      await _auth.updateUser(UserAttributes(password: newPassword));
    } on AuthException catch (e) {
      throw Exception('Erro ao trocar a senha: ${e.message}');
    }
  }

  /// Redefine a senha de um usuário (síndico/master, pelas telas de
  /// gestão). Roda no banco (função reset_user_password): a função
  /// confere que quem chama é admin do condomínio (ou master) e
  /// grava a senha temporária direto em auth.users — o usuário entra
  /// com ela e troca depois no Perfil.
  Future<void> resetUserPassword({
    required String userId,
    required String newPassword,
  }) async {
    try {
      await Supabase.instance.client.rpc(
        'reset_user_password',
        params: {'p_user_id': userId, 'p_new_password': newPassword},
      );
    } on PostgrestException catch (e) {
      throw Exception(e.message);
    } catch (e) {
      if (e.toString().contains('reset_user_password')) {
        throw Exception(
          'Falta rodar o SQL novo no Supabase (função reset_user_password).',
        );
      }
      rethrow;
    }
  }

  // Sign Out
  Future<void> signOut() async {
    RoleService().clear();
    await SessionService().clear();
    try {
      await _auth.signOut();
    } catch (_) {
      // ignore
    }
    try {
      await _secondaryClient?.auth.signOut();
    } catch (_) {
      // ignore
    }
  }

  Future<User?> getCurrentUser() async {
    return _auth.currentUser;
  }

  Stream<AuthState> get onAuthStateChange => _auth.onAuthStateChange;

  void _setLoading(bool value) {
    _isLoading = value;
  }
}
