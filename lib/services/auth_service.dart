import 'package:flutter_appauth/flutter_appauth.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';

class AuthService {
  static final AuthService _instance = AuthService._internal();
  factory AuthService() => _instance;
  AuthService._internal();

  final FlutterAppAuth _appAuth = const FlutterAppAuth();
  final SupabaseClient _supabase = Supabase.instance.client;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  Future<bool> isAuthenticated() async {
    try {
      final session = _supabase.auth.currentSession;
      return session != null;
    } catch (e) {
      return false;
    }
  }

  Future<void> signInWithOAuth() async {
    _setLoading(true);

    try {
      final result = await _appAuth.authorizeAndExchangeCode(
        AuthorizationTokenRequest(
          SupabaseConfig.oauthClientId,
          SupabaseConfig.oauthRedirectUrl,
          issuer: '${SupabaseConfig.supabaseUrl}/auth/v1',
          scopes: SupabaseConfig.oauthScopes,
        ),
      );

      final token = result?.accessToken;
      if (token != null && token.isNotEmpty) {
        await _supabase.auth.setSession(token);
      }

      _setLoading(false);
    } on Exception catch (e) {
      _setLoading(false);
      final message = e.toString();
      if (message.contains('user_cancelled') || message.contains('cancel')) {
        return;
      }
      throw Exception('Erro na autenticação');
    } catch (e) {
      _setLoading(false);
      throw Exception('Erro inesperado na autenticação');
    }
  }

  Future<void> signOut() async {
    try {
      await _supabase.auth.signOut();
    } catch (e) {
      // ignore
    }
  }

  Future<User?> getCurrentUser() async {
    return _supabase.auth.currentUser;
  }

  Stream<AuthState> get onAuthStateChange => _supabase.auth.onAuthStateChange;

  void _setLoading(bool value) {
    _isLoading = value;
  }
}
