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

  /// Item 7 (1.0.31+32): só admin_master e admin_condominio excluem
  /// encomendas e moradores — o porteiro não vê a ação. É o mesmo
  /// papel que [isAdmin], nomeado para o gate de exclusão, para as
  /// telas não re-derivarem a regra cada uma à sua maneira.
  bool get canDelete => isAdmin;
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
}
