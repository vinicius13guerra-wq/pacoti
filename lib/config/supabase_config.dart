class SupabaseConfig {
  // Replace with your actual Supabase project credentials
  // These should be set via environment variables or a secure config
  static const String supabaseUrl = 'YOUR_SUPABASE_URL';
  static const String supabaseAnonKey = 'YOUR_SUPABASE_ANON_KEY';

  // OAuth 2.0 / PKCE configuration
  static const String oauthIssuer = 'YOUR_SUPABASE_URL';
  static const String oauthClientId = 'YOUR_OAUTH_CLIENT_ID';
  static const String oauthRedirectUrl = 'YOUR_REDIRECT_URL';
  static const List<String> oauthScopes = ['openid', 'profile', 'email'];

  // Storage buckets
  static const String avatarBucket = 'avatars';

  // Tables
  static const String profilesTable = 'profiles';
  static const String residentsTable = 'residents';
  static const String packagesTable = 'packages';
  static const String deliveryTypesTable = 'delivery_types';
}
