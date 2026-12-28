/// Contexto do condomínio atual (F1): o ÚNICO dono do cache de
/// condomínio — o id do condomínio do usuário logado e as
/// configurações desse condomínio. Antes havia dois caches com dois
/// caminhos de invalidação (`clearCondominiumCache` limpava o id E
/// as configurações, mas não os tipos de entrega, e existia ainda o
/// `clearCondoSettingsCache` separado que os callers tinham que
/// lembrar de chamar); agora o logout limpa só isto aqui, e tudo
/// que depende do condomínio atual lê daqui.
///
/// Os tipos de entrega NÃO moram aqui: são dados globais (não por
/// condomínio) com cache próprio em `DeliveryTypeRepository`, que
/// sobrevive ao logout exatamente como antes.
library;

/// Configurações de um condomínio (tabela configuracoes_condominio):
/// PIN fixo habilitado, duração do turno em horas e a âncora do
/// turno em minutos desde meia-noite. `hasShiftAnchor` é false
/// quando a coluna turno_inicio_min não existe (SQL 016 não rodado).
typedef CondoSettings = ({
  bool pinEnabled,
  int logoutHours,
  int shiftStartMinutes,
  bool hasShiftAnchor,
});

class CondoContext {
  static final CondoContext _instance = CondoContext._internal();
  factory CondoContext() => _instance;
  CondoContext._internal();

  String? _cachedCondoId;
  String? _cachedCondoUid;
  bool _condoLoaded = false;

  CondoSettings? _settingsCache;

  String? get cachedCondoId => _cachedCondoId;
  String? get cachedCondoUid => _cachedCondoUid;
  bool get condoLoaded => _condoLoaded;

  void cacheCondoId(String? condoId, String uid) {
    _cachedCondoId = condoId;
    _cachedCondoUid = uid;
    _condoLoaded = true;
  }

  CondoSettings? get cachedSettings => _settingsCache;
  set cachedSettings(CondoSettings? value) => _settingsCache = value;

  /// Limpa o cache das configurações (usar ao sair da conta ou
  /// depois de salvar por fora do app).
  void clearSettings() {
    _settingsCache = null;
  }

  /// Limpa o cache do condomínio (usar ao sair da conta): id e
  /// configurações juntos — um só caminho de invalidação.
  void clear() {
    _cachedCondoId = null;
    _cachedCondoUid = null;
    _condoLoaded = false;
    _settingsCache = null;
  }
}
