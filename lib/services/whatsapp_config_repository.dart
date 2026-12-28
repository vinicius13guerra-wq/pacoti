import 'package:supabase_flutter/supabase_flutter.dart';

/// Configuração do WhatsApp da portaria (F1 — extraído de
/// `SupabaseService`). Fica separado do `CondoSettingsRepository`:
/// lê/grava a tabela global `configuracoes` (chaves
/// whatsapp_portaria / whatsapp_mensagem), não a tabela por
/// condomínio `configuracoes_condominio` — outro dono, outro
/// ciclo de vida, sem cache.
class WhatsAppConfigRepository {
  static final WhatsAppConfigRepository _instance =
      WhatsAppConfigRepository._internal();
  factory WhatsAppConfigRepository() => _instance;
  WhatsAppConfigRepository._internal();

  // --- WhatsApp Config ---
  Future<Map<String, String?>> getWhatsAppSettings() async {
    try {
      final response = await Supabase.instance.client
          .from('configuracoes')
          .select('chave, valor')
          .inFilter('chave', ['whatsapp_portaria', 'whatsapp_mensagem']);
      final Map<String, String?> settings = {};
      for (final item in response as List) {
        settings[item['chave'] as String] = item['valor'] as String?;
      }
      return settings;
    } catch (e) {
      return {};
    }
  }

  Future<void> saveWhatsAppSettings({
    required String phone,
    required String message,
  }) async {
    await Supabase.instance.client.from('configuracoes').upsert([
      {'chave': 'whatsapp_portaria', 'valor': phone},
      {'chave': 'whatsapp_mensagem', 'valor': message},
    ], onConflict: 'chave');
  }
}
