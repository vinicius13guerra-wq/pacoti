import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import 'role_service.dart';

class AuthService {
  static final AuthService _instance = AuthService._internal();
  factory AuthService() => _instance;
  AuthService._internal();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: ['email', 'profile'],
    serverClientId:
        '745199516582-h40bpr3e381f65bmgscp53ue2klfds8k.apps.googleusercontent.com',
  );

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  /// Credencial Google guardada quando o login falha porque o e-mail
  /// já foi cadastrado com e-mail/senha: depois que o usuário entra
  /// com e-mail e senha, ela é vinculada à conta (ver
  /// linkPendingGoogleCredential). Assim o próximo login com Google
  /// funciona sem erro.
  AuthCredential? _pendingGoogleCredential;

  /// Vincula a credencial Google pendente (ver _pendingGoogleCredential)
  /// à conta atualmente logada. Devolve true se vinculou; false
  /// silencioso quando não há pendente, não há usuário logado, ou a
  /// vinculação falhou.
  Future<bool> linkPendingGoogleCredential() async {
    final credential = _pendingGoogleCredential;
    final user = _auth.currentUser;
    if (credential == null || user == null) return false;
    try {
      await user.linkWithCredential(credential);
      _pendingGoogleCredential = null;
      return true;
    } catch (_) {
      _pendingGoogleCredential = null;
      return false;
    }
  }

  User? get currentUser => _auth.currentUser;

  Stream<User?> get authStateChanges => _auth.authStateChanges();

  bool get isAuthenticated => _auth.currentUser != null;

  // Google Sign-In. Devolve true só quando o login realmente
  // aconteceu; false quando o usuário cancela (volta na escolha da
  // conta). Antes devolvia void e o cancelamento era silencioso, então
  // a tela de login navegava para /home mesmo sem ninguém logado.
  Future<bool> signInWithGoogle() async {
    _setLoading(true);
    try {
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
      if (googleUser == null) {
        _setLoading(false);
        return false;
      }

      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;

      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      await _auth.signInWithCredential(credential);
      return _auth.currentUser != null;
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'account-exists-with-different-credential':
          // O e-mail já existe com e-mail/senha: guarda a credencial
          // Google para vincular depois do login com e-mail/senha e
          // avisa a tela com LINK_NEEDED (ela troca para a aba Entrar).
          _pendingGoogleCredential = e.credential;
          throw Exception('LINK_NEEDED');
        case 'invalid-credential':
          throw Exception('Credencial invalida. Tente novamente');
        case 'web-context-canceled':
          throw Exception('Login cancelado');
        default:
          throw Exception('Erro no login Google: ${e.code} - ${e.message}');
      }
    } catch (e) {
      throw Exception('Erro na autenticacao com Google: ${e.toString()}');
    } finally {
      _setLoading(false);
    }
  }

  // Apple Sign-In. Mesmo contrato do Google: true só com login real.
  // Mantido mesmo com o botão escondido na tela de login, para
  // habilitar futuramente.
  Future<bool> signInWithApple() async {
    _setLoading(true);
    try {
      // Check if Apple Sign-In is available on this platform
      final isAvailable = await SignInWithApple.isAvailable();
      if (!isAvailable) {
        _setLoading(false);
        throw Exception(
            'Sign in with Apple nao esta disponivel neste dispositivo');
      }

      final credential = await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
      );

      final oauthCredential = OAuthProvider('apple.com').credential(
        idToken: credential.identityToken,
        accessToken: credential.authorizationCode,
      );

      await _auth.signInWithCredential(oauthCredential);
      return _auth.currentUser != null;
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'account-exists-with-different-credential':
          throw Exception('Este email ja esta cadastrado com outro metodo');
        case 'invalid-credential':
          throw Exception('Credencial invalida. Tente novamente');
        case 'web-context-canceled':
          throw Exception('Login cancelado');
        default:
          throw Exception('Erro no login Apple: ${e.message}');
      }
    } catch (e) {
      if (e is Exception) {
        rethrow;
      }
      throw Exception('Erro na autenticacao com Apple');
    } finally {
      _setLoading(false);
    }
  }

  // Email Sign-In
  Future<void> signInWithEmail(String email, String password) async {
    _setLoading(true);
    try {
      await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'user-not-found':
          throw Exception('Usuario nao encontrado');
        case 'wrong-password':
          throw Exception('Senha incorreta');
        case 'invalid-email':
          throw Exception('Email invalido');
        case 'user-disabled':
          throw Exception('Conta desativada');
        default:
          throw Exception('Erro ao entrar: ${e.message}');
      }
    } catch (e) {
      throw Exception('Erro inesperado ao entrar');
    } finally {
      _setLoading(false);
    }
  }

  // Email Sign-Up
  Future<void> signUpWithEmail(String email, String password) async {
    _setLoading(true);
    try {
      await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'email-already-in-use':
          throw Exception('Este email ja esta cadastrado');
        case 'invalid-email':
          throw Exception('Email invalido');
        case 'weak-password':
          throw Exception('Senha muito fraca (minimo 6 caracteres)');
        default:
          throw Exception('Erro ao criar conta: ${e.message}');
      }
    } catch (e) {
      throw Exception('Erro inesperado ao criar conta');
    } finally {
      _setLoading(false);
    }
  }

  // Sign Out
  Future<void> signOut() async {
    RoleService().clear();
    try {
      await _googleSignIn.signOut();
      await _auth.signOut();
    } catch (e) {
      // ignore
    }
  }

  Future<User?> getCurrentUser() async {
    return _auth.currentUser;
  }

  Stream<User?> get onAuthStateChange => _auth.authStateChanges();

  void _setLoading(bool value) {
    _isLoading = value;
  }
}
