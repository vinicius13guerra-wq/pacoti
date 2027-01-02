import '../models/user_role.dart';
import 'supabase_service.dart';

/// Papel + condomínio do usuário logado, carregados no login e
/// guardados em cache. Centraliza as checagens de permissão do app:
/// em vez de cada tela ler profiles.papel, ela pergunta aqui
/// (isMaster, isCondoAdmin, canCreateCondominium).
class RoleService {
  static final RoleService _instance = RoleService._internal();
  factory RoleService() => _instance;
  RoleService._internal();

  UserRole _role = UserRole.porteiro;
  String? _condominioId;

  /// Código sequencial do usuário logado dentro do condomínio
  /// (null para contas antigas por e-mail).
  int? _codigo;
  bool _loaded = false;

  UserRole get role => _role;
  String? get condominioId => _condominioId;
  int? get codigo => _codigo;
  bool get isLoaded => _loaded;

  bool get isMaster => _role == UserRole.adminMaster;
  bool get isCondoAdmin => _role == UserRole.adminCondominio;
  bool get isAdmin => isMaster || isCondoAdmin;

  /// Task 8 (1.0.38+39): o porteiro exclui PACOTES (com confirmação
  /// na tela) — admin_master e admin_condominio também. O canDelete
  /// único da 1.0.31+32 foi dividido: ele significava as duas coisas
  /// e só o Rastreio o usava, para pacotes.
  bool get canDeletePackages => isAdmin || _role == UserRole.porteiro;

  /// Task 8 (1.0.38+39): excluir MORADOR continua só admin_master
  /// e admin_condominio — o porteiro nunca vê a ação.
  bool get canDeleteResidents => isAdmin;
  bool get canCreateCondominium => _role.canCreateCondominium;

  /// Carrega papel + condomínio do perfil (profiles). Perfil sem
  /// papel (conta antiga) vira porteiro — ver UserRole.fromString.
  Future<void> load() async {
    final profile = await SupabaseService().getCurrentUserProfile();
    _role = UserRole.fromString(profile?.papel);
    _condominioId = profile?.condominioId;
    _codigo = profile?.codigo;
    _loaded = true;
  }

  /// Limpa o cache (usar ao sair da conta).
  void clear() {
    _role = UserRole.porteiro;
    _condominioId = null;
    _codigo = null;
    _loaded = false;
  }

  /// Só para testes: fixa o papel sem passar pelo Supabase (load()).
  /// O app real nunca chama — o papel vem de profiles.papel no login.
  void setRoleForTest(UserRole role) {
    _role = role;
    _loaded = true;
  }
}
