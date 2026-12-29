class SupabaseConfig {
  // Configure com as credenciais do seu projeto Supabase
  static const String supabaseUrl = 'https://nobrbxoegvvbhxtmwpyj.supabase.co';
  static const String supabaseAnonKey =
      'sb_publishable_a7BCdZQtzqYFe7vrfNM0pA_3frF5Wqh';

  // Tables (nomes em português, conforme o schema SQL)
  static const String profilesTable = 'profiles';
  static const String residentsTable = 'moradores';
  static const String packagesTable = 'protocolos';
  static const String deliveryTypesTable = 'tipos_entrega';
  static const String notificationsTable = 'notificacoes';
  static const String enviosTable = 'envios_whatsapp';

  // Storage buckets
  static const String packagePhotosBucket = 'fotos-encomendas';

  // OAuth redirect
  static const String oauthRedirectUrl = 'com.pacoti.pacoti://login-callback';
}
