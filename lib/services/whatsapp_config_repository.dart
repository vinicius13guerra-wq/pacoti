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

  /// Evolution API (item 5, 1.0.35+36): base URL + instância, chaves
  /// novas na mesma tabela global `configuracoes` — o WhatsApp hoje
  /// é global, não por condomínio. Sem as duas chaves, o app usa o
  /// fluxo manual (wa.me) — ausência de config NÃO é erro. A API key
  /// da Evolution NUNCA vem para o app: é segredo da Edge Function.
  /// Multi-condomínio exigirá migração para `configuracoes_condominio`
  /// (uma instância por condomínio). Leitura liberada para
  /// autenticado (policy configuracoes_select, 005 §8); a escrita é
  /// só admin — as chaves são gravadas pelo SQL Editor (ver o README
  /// da Edge Function), não por tela do app.
  Future<Map<String, String?>> getEvolutionSettings() async {
    try {
      final response = await Supabase.instance.client
          .from('configuracoes')
          .select('chave, valor')
          .inFilter('chave', ['evolution_url', 'evolution_instance']);
      final Map<String, String?> settings = {};
      for (final item in response as List) {
        settings[item['chave'] as String] = item['valor'] as String?;
      }
      return settings;
    } catch (e) {
      return {};
    }
  }
}
