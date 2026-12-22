import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    hide User, OAuthProvider;

import 'role_service.dart';
import 'supabase_service.dart';

class AuthService {
  static final AuthService _instance = AuthService._internal();
  factory AuthService() => _instance;
  AuthService._internal();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: ['email', 'profile'],
    serverClientId: '745199516582-h40bpr3e381f65bmgscp53ue2klfds8k.apps.googleusercontent.com',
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
          'Sign in with Apple nao esta disponivel neste dispositivo',
        );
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

  // --- Login/cadastro por códigos (a partir da 1.0.15+16) ---
  //
  // O usuário entra com: código do condomínio (convite) + seu código
  // sequencial + senha. Por baixo o Firebase Auth continua exigindo
  // e-mail, então o app sintetiza um e-mail interno que NUNCA é
  // mostrado ao usuário:
  //   u{codigo}@c{condominioId sem hífens}.pacoti.app
  //
  // E a senha do Firebase NÃO é a senha do usuário: é um valor
  // derivado do e-mail interno (só o app conhece a derivação). A
  // senha que o usuário escolheu é verificada pelo hash
  // profiles.senha_hash (SHA-256 da senha + condomínio + código),
  // conferido DENTRO do banco pela função verificar_senha — o hash
  // nunca volta para o app. Isso permite que o síndico/master
  // redefina a senha de um usuário (basta trocar o hash), coisa que
  // o Firebase não permite fazer pelo app sem Admin SDK. A sessão do
  // Firebase continua sendo só a identidade (uid); o acesso aos dados
  // já era pela anon key do Supabase, então a postura de segurança
  // não muda (o RLS de leitura continua aberto, como antes).

  /// E-mail interno (sintético) de um usuário por código. Nunca é
  /// exibido ao usuário.
  static String syntheticEmail(String condoId, int codigo) {
    final clean = condoId.replaceAll('-', '');
    return 'u$codigo@c$clean.pacoti.app';
  }

  /// Senha do Firebase para contas por código: derivada do e-mail
  /// interno. NÃO é a senha do usuário e nunca é mostrada.
  static String _derivedFirebasePassword(String email) {
    return sha256.convert(utf8.encode('pacoti-firebase:$email')).toString();
  }

  /// Hash da senha escolhida pelo usuário (o que fica em
  /// profiles.senha_hash). O sal é o par (condomínio, código), que o
  /// app conhece no login — por isso a conferência pode ser feita
  /// dentro do banco sem o hash sair de lá.
  static String passwordHash(String password, String condoId, int codigo) {
    return sha256.convert(utf8.encode('$password|$condoId:$codigo')).toString();
  }

  /// Instância secundária do Firebase Auth, usada quando o
  /// síndico/master cadastra outro usuário: criar a conta na
  /// instância principal trocaria a sessão de quem está logado.
  static Future<FirebaseAuth>? _secondaryAuthFuture;

  Future<FirebaseAuth> _secondaryAuth() {
    _secondaryAuthFuture ??= Firebase.initializeApp(
      name: 'pacoti-admin',
      options: Firebase.app().options,
    ).then((app) => FirebaseAuth.instanceFor(app: app));
    return _secondaryAuthFuture!;
  }

  /// Login por códigos: código do condomínio + código pessoal + senha.
  /// Verifica a senha dentro do banco (função verificar_senha) e só
  /// então entra no Firebase com o e-mail interno.
  Future<void> signInWithCode({
    required String condoId,
    required int codigo,
    required String password,
  }) async {
    _setLoading(true);
    try {
      final hash = passwordHash(password, condoId, codigo);
      bool ok = false;
      try {
        final result = await Supabase.instance.client.rpc(
          'verificar_senha',
          params: {'p_condo': condoId, 'p_codigo': codigo, 'p_hash': hash},
        );
        ok = result == true;
      } catch (e) {
        if (e.toString().contains('verificar_senha')) {
          throw Exception(
            'Falta rodar o SQL novo no Supabase (função verificar_senha).',
          );
        }
        rethrow;
      }
      if (!ok) throw Exception('Código ou senha incorretos');
      final email = syntheticEmail(condoId, codigo);
      await _auth.signInWithEmailAndPassword(
        email: email,
        password: _derivedFirebasePassword(email),
      );
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found') {
        throw Exception('Código ou senha incorretos');
      }
      throw Exception('Erro ao entrar: ${e.message}');
    } finally {
      _setLoading(false);
    }
  }

  /// Cadastro por códigos: nome + senha + papel + condomínio. O
  /// código sequencial é alocado no banco (atômico) e o e-mail do
  /// Firebase é sintetizado. Devolve o código gerado — a tela mostra
  /// para o usuário guardar. [useSecondaryInstance] é true quando
  /// quem cadastra é o síndico/master (a sessão dele não pode mudar).
  Future<int> signUpWithCode({
    required String condoId,
    required String nome,
    required String senha,
    required String papel,
    bool useSecondaryInstance = false,
  }) async {
    _setLoading(true);
    try {
      final auth = useSecondaryInstance ? await _secondaryAuth() : _auth;
      Exception? lastError;
      for (var attempt = 0; attempt < 2; attempt++) {
        final codigo = await SupabaseService().allocateCodigo(condoId);
        final email = syntheticEmail(condoId, codigo);
        UserCredential cred;
        try {
          cred = await auth.createUserWithEmailAndPassword(
            email: email,
            password: _derivedFirebasePassword(email),
          );
        } on FirebaseAuthException catch (e) {
          lastError = _friendlySignUpError(e);
          // E-mail já existe (o contador foi reiniciado, por ex.):
          // tenta com outro código.
          if (e.code == 'email-already-in-use') continue;
          throw lastError;
        }
        final uid = cred.user!.uid;
        try {
          final parts = nome.trim().split(RegExp(r'\s+'));
          await SupabaseService().createUserProfile(
            uid,
            nome: parts.first,
            sobrenome: parts.length > 1 ? parts.sublist(1).join(' ') : '',
          );
          await SupabaseService().updateUserProfile(uid, {
            'papel': papel,
            'condominio_id': condoId,
            'codigo': codigo,
            'senha_hash': passwordHash(senha, condoId, codigo),
          });
        } catch (_) {
          // Perfil não foi criado: apaga a conta Firebase recém-criada
          // para não deixar órfã e tenta de novo (o código alocado
          // fica como lacuna na sequência — aceitável).
          try {
            await cred.user?.delete();
          } catch (_) {}
          lastError = Exception(
            'Não foi possível criar o perfil. Tente novamente.',
          );
          continue;
        }
        if (useSecondaryInstance) {
          try {
            await auth.signOut();
          } catch (_) {}
        }
        return codigo;
      }
      throw lastError ??
          Exception('Não foi possível criar a conta. Tente novamente.');
    } finally {
      _setLoading(false);
    }
  }

  Exception _friendlySignUpError(FirebaseAuthException e) {
    switch (e.code) {
      case 'email-already-in-use':
        return Exception('Este usuário já existe');
      case 'invalid-email':
        return Exception('Código inválido');
      case 'weak-password':
        return Exception('Senha muito fraca (mínimo 6 caracteres)');
      default:
        return Exception('Erro ao criar conta: ${e.message}');
    }
  }

  /// Troca a própria senha (tela Perfil).
  /// - Usuário por código: verifica a senha atual dentro do banco e
  ///   grava o hash da nova (a senha do Firebase é derivada e não
  ///   muda).
  /// - Conta antiga por e-mail: troca via Firebase (reautentica).
  Future<void> changeOwnPassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('Usuário não autenticado');
    final profile = await SupabaseService().getCurrentUserProfile();
    final codigo = profile?.codigo;
    final condoId = profile?.condominioId;
    if (codigo != null && condoId != null) {
      bool ok = false;
      try {
        final result = await Supabase.instance.client.rpc(
          'verificar_senha',
          params: {
            'p_condo': condoId,
            'p_codigo': codigo,
            'p_hash': passwordHash(currentPassword, condoId, codigo),
          },
        );
        ok = result == true;
      } catch (e) {
        if (e.toString().contains('verificar_senha')) {
          throw Exception(
            'Falta rodar o SQL novo no Supabase (função verificar_senha).',
          );
        }
        rethrow;
      }
      if (!ok) throw Exception('Senha atual incorreta');
      await SupabaseService().updateUserProfile(user.uid, {
        'senha_hash': passwordHash(newPassword, condoId, codigo),
      });
      return;
    }
    final email = user.email;
    if (email == null) throw Exception('Conta sem e-mail');
    final credential = EmailAuthProvider.credential(
      email: email,
      password: currentPassword,
    );
    await user.reauthenticateWithCredential(credential);
    await user.updatePassword(newPassword);
  }

  /// Redefine a senha de um usuário (síndico/master, pelas telas de
  /// gestão). Só funciona para contas por código: grava o hash da
  /// senha temporária — o usuário entra com ela e troca depois no
  /// Perfil. Contas antigas por e-mail não têm código: o reset delas
  /// é feito pelo próprio usuário (logado, no Perfil).
  Future<void> resetUserPassword({
    required String userId,
    required String condoId,
    required int codigo,
    required String newPassword,
  }) async {
    await SupabaseService().updateUserProfile(userId, {
      'senha_hash': passwordHash(newPassword, condoId, codigo),
    });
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
