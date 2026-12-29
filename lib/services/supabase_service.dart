import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/package.dart';
import '../models/package_filters.dart';
import '../models/package_status.dart';
import '../models/resident.dart';
import '../models/user_profile.dart';
import 'condo_context.dart';
import 'condo_settings_repository.dart';
import 'condominium_repository.dart';
import 'delivery_type_repository.dart';
import 'notification_repository.dart';
import 'package_repository.dart';
import 'password_request_repository.dart';
import 'profile_repository.dart';
import 'resident_repository.dart';
import 'supabase_common.dart';
import 'whatsapp_config_repository.dart';

export 'supabase_common.dart' show BlockedAccountException;

/// Fachada fina (F1): o `SupabaseService` continua existindo com o
/// mesmo nome e os mesmos métodos públicos, mas não tem mais lógica
/// nenhuma — cada método só delega ao repositório do seu domínio.
/// Nenhum call site precisou mudar. Quem precisar de um domínio
/// direto pode usar o repositório (`ProfileRepository()` etc.).
///
/// Removidos nesta divisão (sem nenhum caller — verificado por grep
/// em `lib/` e `test/`): `initialize()` (no-op; o Supabase é
/// inicializado em main.dart), `_isReady` (sempre true) e
/// `authStateChanges` (nenhuma tela o usava; as exposições do
/// stream vivem em `AuthService`).
class SupabaseService {
  static final SupabaseService _instance = SupabaseService._internal();
  factory SupabaseService() => _instance;
  SupabaseService._internal();

  SupabaseClient get client => Supabase.instance.client;

  static const residentColumns = SupabaseColumns.residentColumns;
  static const packageColumns = SupabaseColumns.packageColumns;
  static const packageSelect = SupabaseColumns.packageSelect;

  ProfileRepository get _profiles => ProfileRepository();
  CondominiumRepository get _condominiums => CondominiumRepository();
  CondoSettingsRepository get _settings => CondoSettingsRepository();
  ResidentRepository get _residents => ResidentRepository();
  PackageRepository get _packages => PackageRepository();
  DeliveryTypeRepository get _deliveryTypes => DeliveryTypeRepository();
  NotificationRepository get _notifications => NotificationRepository();
  PasswordRequestRepository get _passwordRequests =>
      PasswordRequestRepository();
  WhatsAppConfigRepository get _whatsApp => WhatsAppConfigRepository();

  // --- Auth / Profile ---
  User? get currentUser => _profiles.currentUser;

  Future<UserProfile?> getCurrentUserProfile() =>
      _profiles.getCurrentUserProfile();

  Future<bool> isUserBlocked(String userId) =>
      _profiles.isUserBlocked(userId);

  Future<UserProfile> createUserProfile(
    String userId, {
    String? nome,
    String? sobrenome,
    SupabaseClient? client,
  }) =>
      _profiles.createUserProfile(
        userId,
        nome: nome,
        sobrenome: sobrenome,
        client: client,
      );

  Future<UserProfile> updateUserProfile(
    String userId,
    Map<String, dynamic> data, {
    SupabaseClient? client,
  }) =>
      _profiles.updateUserProfile(userId, data, client: client);

  // --- Condomínios ---
  Future<String?> ensureCurrentCondominiumId() =>
      _condominiums.ensureCurrentCondominiumId();

  void clearCondominiumCache() => _condominiums.clearCondominiumCache();

  Future<void> setCurrentUserCondominium(String condoId) =>
      _condominiums.setCurrentUserCondominium(condoId);

  Future<Map<String, dynamic>?> getCurrentCondominium() =>
      _condominiums.getCurrentCondominium();

  Future<Map<String, dynamic>?> getCondominiumByInviteCode(String code) =>
      _condominiums.getCondominiumByInviteCode(code);

  Future<int> allocateCodigo(String condoId) =>
      _condominiums.allocateCodigo(condoId);

  Future<Map<String, dynamic>> createCondominium(String name) =>
      _condominiums.createCondominium(name);

  // --- Configurações por condomínio ---
  Future<CondoSettings> getCondoSettings({bool forceRefresh = false}) =>
      _settings.getCondoSettings(forceRefresh: forceRefresh);

  Future<bool> isPinEnabled() => _settings.isPinEnabled();

  Future<void> saveCondoSettings({
    required bool pinEnabled,
    required int logoutHours,
    required int shiftStartMinutes,
  }) =>
      _settings.saveCondoSettings(
        pinEnabled: pinEnabled,
        logoutHours: logoutHours,
        shiftStartMinutes: shiftStartMinutes,
      );

  void clearCondoSettingsCache() => _settings.clearCondoSettingsCache();

  // --- Notificações ---
  Future<Set<String>> getNotifiedPackageIds(List<String> packageIds) =>
      _notifications.getNotifiedPackageIds(packageIds);

  Future<void> recordNotification({
    required String packageId,
    required String residentId,
    String tipo = 'whatsapp',
    bool sucesso = true,
    String? mensagem,
  }) =>
      _notifications.recordNotification(
        packageId: packageId,
        residentId: residentId,
        tipo: tipo,
        sucesso: sucesso,
        mensagem: mensagem,
      );

  Future<void> markNotifyStatus({
    required String packageId,
    required String status,
    String? error,
  }) =>
      _notifications.markNotifyStatus(
        packageId: packageId,
        status: status,
        error: error,
      );

  // --- Residents ---
  Future<List<Resident>> getResidents({
    String? searchQuery,
    int limit = 500,
  }) =>
      _residents.getResidents(searchQuery: searchQuery, limit: limit);

  Future<List<Resident>> searchResidents(String query) =>
      _residents.searchResidents(query);

  Future<Resident> createResident(Map<String, dynamic> data) =>
      _residents.createResident(data);

  Future<Resident> updateResident(String id, Map<String, dynamic> data) =>
      _residents.updateResident(id, data);

  Future<void> deleteResident(String id) => _residents.deleteResident(id);

  // --- Packages ---
  Future<List<Package>> getPackages(
    PackageFilters filters, {
    String? residentId,
    PackageStatus? status,
    String? notifyFilter,
    int limit = 500,
  }) =>
      _packages.getPackages(
        filters,
        residentId: residentId,
        status: status,
        notifyFilter: notifyFilter,
        limit: limit,
      );

  Future<List<Package>> getPackagesByResident(String residentId) =>
      _packages.getPackagesByResident(residentId);

  Future<List<Package>> getPendingPackages() =>
      _packages.getPendingPackages();

  Future<Map<String, int>> getPackageSummary() =>
      _packages.getPackageSummary();

  Future<Map<String, ({int total, int pendentes})>>
  getPackageCountsByResident() => _packages.getPackageCountsByResident();

  Future<int> countPackagesByResident(String residentId) =>
      _packages.countPackagesByResident(residentId);

  Future<int> countPendingByResident(String residentId) =>
      _packages.countPendingByResident(residentId);

  Future<Package> createPackage(Map<String, dynamic> data) =>
      _packages.createPackage(data);

  Future<List<Package>> createPackages(List<Map<String, dynamic>> items) =>
      _packages.createPackages(items);

  Future<Package> updatePackage(String id, Map<String, dynamic> data) =>
      _packages.updatePackage(id, data);

  Future<void> deletePackage(String id) => _packages.deletePackage(id);

  Future<Package> markAsDelivered(String id) =>
      _packages.markAsDelivered(id);

  Future<Package> markAsReceived(String id) => _packages.markAsReceived(id);

  // --- Delivery Types ---
  Future<void> loadDeliveryTypes({bool forceRefresh = false}) =>
      _deliveryTypes.loadDeliveryTypes(forceRefresh: forceRefresh);

  String? getDeliveryTypeId(String name) =>
      _deliveryTypes.getDeliveryTypeId(name);

  String? getDeliveryTypeName(String id) =>
      _deliveryTypes.getDeliveryTypeName(id);

  Future<List<Map<String, dynamic>>> getDeliveryTypes() =>
      _deliveryTypes.getDeliveryTypes();

  Future<String> ensureDeliveryType(String name) =>
      _deliveryTypes.ensureDeliveryType(name);

  // --- Solicitações de redefinição de senha ---
  Future<bool> solicitarRedefinicaoSenha({
    required String condoCode,
    required int codigo,
  }) =>
      _passwordRequests.solicitarRedefinicaoSenha(
        condoCode: condoCode,
        codigo: codigo,
      );

  Future<List<Map<String, dynamic>>> listPasswordRequests() =>
      _passwordRequests.listPasswordRequests();

  Future<void> resolvePasswordRequest({
    required String requestId,
    required bool approved,
  }) =>
      _passwordRequests.resolvePasswordRequest(
        requestId: requestId,
        approved: approved,
      );

  // --- WhatsApp Config ---
  Future<Map<String, String?>> getWhatsAppSettings() =>
      _whatsApp.getWhatsAppSettings();

  Future<void> saveWhatsAppSettings({
    required String phone,
    required String message,
  }) =>
      _whatsApp.saveWhatsAppSettings(phone: phone, message: message);

  Future<Map<String, String?>> getEvolutionSettings() =>
      _whatsApp.getEvolutionSettings();
}
