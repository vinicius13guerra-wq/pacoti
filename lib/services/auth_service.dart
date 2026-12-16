import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

class AuthService {
  static final AuthService _instance = AuthService._internal();
  factory AuthService() => _instance;
  AuthService._internal();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: ['email', 'profile'],
  );

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  User? get currentUser => _auth.currentUser;

  Stream<User?> get authStateChanges => _auth.authStateChanges();

  bool get isAuthenticated => _auth.currentUser != null;

  Future<void> signInWithOAuth() async {
    _setLoading(true);
    try {
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
      if (googleUser == null) {
        _setLoading(false);
        return;
      }

      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;

      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      await _auth.signInWithCredential(credential);
    } on FirebaseAuthException catch (e) {
      _setLoading(false);
      switch (e.code) {
        case 'account-exists-with-different-credential':
          throw Exception('Este email ja esta cadastrado com outro metodo');
        case 'invalid-credential':
          throw Exception('Credencial invalida. Tente novamente');
        case 'web-context-canceled':
          throw Exception('Login cancelado');
        default:
          throw Exception('Erro no login Google: ${e.message}');
      }
    } catch (e) {
      _setLoading(false);
      throw Exception('Erro na autenticacao com Google');
    }
  }

  Future<void> signInWithEmail(String email, String password) async {
    _setLoading(true);
    try {
      await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      _setLoading(false);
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
      _setLoading(false);
      throw Exception('Erro inesperado ao entrar');
    }
  }

  Future<void> signUpWithEmail(String email, String password) async {
    _setLoading(true);
    try {
      await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      _setLoading(false);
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
      _setLoading(false);
      throw Exception('Erro inesperado ao criar conta');
    }
  }

  Future<void> signOut() async {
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
