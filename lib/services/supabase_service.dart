import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import '../config/supabase_config.dart';
import '../models/resident.dart';
import '../models/package.dart';
import '../models/user_profile.dart';

class SupabaseService {
  static final SupabaseService _instance = SupabaseService._internal();
  factory SupabaseService() => _instance;
  SupabaseService._internal();

  late final SupabaseClient _client;

  SupabaseClient get client => _client;

  Future<void> initialize() async {
    _client = Supabase.instance.client;
  }

  // --- Auth (via Firebase) ---
  firebase_auth.User? get currentUser => firebase_auth.FirebaseAuth.instance.currentUser;

  Stream<firebase_auth.User?> get authStateChanges =>
      firebase_auth.FirebaseAuth.instance.authStateChanges();

  // --- User Profile ---
  Future<UserProfile?> getCurrentUserProfile() async {
    try {
      final user = currentUser;
      if (user == null) return null;

      final response = await _client
          .from(SupabaseConfig.profilesTable)
          .select()
          .eq('id', user.uid)
          .maybeSingle();

      if (response == null) {
        // Auto-create profile for Firebase user
        return await _createProfileForUser(user.uid, user.email ?? '');
      }
      return UserProfile.fromJson(response);
    } catch (e) {
      return null;
    }
  }

  Future<UserProfile> _createProfileForUser(String userId, String email) async {
    final now = DateTime.now().toIso8601String();
    final data = {
      'id': userId,
      'email': email,
      'created_at': now,
      'updated_at': now,
    };

    final response = await _client
        .from(SupabaseConfig.profilesTable)
        .upsert(data)
        .select()
        .single();

    return UserProfile.fromJson(response);
  }

  Future<UserProfile> createUserProfile(String userId, {String? email}) async {
    final now = DateTime.now().toIso8601String();
    final data = {
      'id': userId,
      'email': email,
      'created_at': now,
      'updated_at': now,
    };

    final response = await _client
        .from(SupabaseConfig.profilesTable)
        .upsert(data)
        .select()
        .single();

    return UserProfile.fromJson(response);
  }

  Future<UserProfile> updateUserProfile(String userId, Map<String, dynamic> data) async {
    data['updated_at'] = DateTime.now().toIso8601String();

    final response = await _client
        .from(SupabaseConfig.profilesTable)
        .update(data)
        .eq('id', userId)
        .select()
        .single();

    return UserProfile.fromJson(response);
  }

  // --- Residents ---
  Future<List<Resident>> getResidents({String? searchQuery}) async {
    final response = await _client
        .from(SupabaseConfig.residentsTable)
        .select()
        .order('name');

    List<dynamic> results = response;
    if (searchQuery != null && searchQuery.isNotEmpty) {
      final lower = searchQuery.toLowerCase();
      results = results.where((json) {
        final name = (json['name'] ?? '').toString().toLowerCase();
        final surname = (json['surname'] ?? '').toString().toLowerCase();
        final phone = (json['phone'] ?? '').toString().toLowerCase();
        final block = (json['block'] ?? '').toString().toLowerCase();
        final apartment = (json['apartment'] ?? '').toString().toLowerCase();
        return name.contains(lower) ||
            surname.contains(lower) ||
            phone.contains(lower) ||
            block.contains(lower) ||
            apartment.contains(lower);
      }).toList();
    }

    return results.map((json) => Resident.fromJson(json)).toList();
  }

  Future<List<Resident>> searchResidents(String query) async {
    return getResidents(searchQuery: query);
  }

  Future<Resident> createResident(Map<String, dynamic> data) async {
    data['created_at'] = DateTime.now().toIso8601String();
    data['updated_at'] = DateTime.now().toIso8601String();

    final response = await _client
        .from(SupabaseConfig.residentsTable)
        .insert(data)
        .select()
        .single();

    return Resident.fromJson(response);
  }

  Future<Resident> updateResident(String id, Map<String, dynamic> data) async {
    data['updated_at'] = DateTime.now().toIso8601String();

    final response = await _client
        .from(SupabaseConfig.residentsTable)
        .update(data)
        .eq('id', id)
        .select()
        .single();

    return Resident.fromJson(response);
  }

  Future<void> deleteResident(String id) async {
    await _client
        .from(SupabaseConfig.residentsTable)
        .delete()
        .eq('id', id);
  }

  // --- Packages ---
  Future<List<Package>> getPackages({
    String? residentId,
    String? deliveryType,
    String? searchQuery,
    DateTime? dateFrom,
    DateTime? dateTo,
  }) async {
    var response = await _client
        .from(SupabaseConfig.packagesTable)
        .select('*, resident:residents(*)')
        .order('received_at', ascending: false);

    List<dynamic> packages = response;

    if (residentId != null) {
      packages = packages.where((p) => p['resident_id'] == residentId).toList();
    }

    if (deliveryType != null) {
      packages = packages.where((p) => p['delivery_type'] == deliveryType).toList();
    }

    if (dateFrom != null) {
      packages = packages.where((p) {
        final receivedAt = DateTime.tryParse(p['received_at']?.toString() ?? '') ?? DateTime.now();
        return receivedAt.isAfter(dateFrom.subtract(const Duration(days: 1)));
      }).toList();
    }

    if (dateTo != null) {
      final endOfDay = DateTime(dateTo.year, dateTo.month, dateTo.day, 23, 59, 59);
      packages = packages.where((p) {
        final receivedAt = DateTime.tryParse(p['received_at']?.toString() ?? '') ?? DateTime.now();
        return receivedAt.isBefore(endOfDay.add(const Duration(days: 1)));
      }).toList();
    }

    List<Package> result = packages.map((json) => Package.fromJson(json)).toList();

    if (searchQuery != null && searchQuery.isNotEmpty) {
      final lowerQuery = searchQuery.toLowerCase();
      result = result.where((pkg) {
        final residentName = pkg.resident?.fullName.toLowerCase() ?? '';
        final block = pkg.resident?.block.toLowerCase() ?? '';
        final apto = pkg.resident?.apartment.toLowerCase() ?? '';
        final code = pkg.packageCode?.toLowerCase() ?? '';
        return residentName.contains(lowerQuery) ||
            block.contains(lowerQuery) ||
            apto.contains(lowerQuery) ||
            code.contains(lowerQuery);
      }).toList();
    }

    return result;
  }

  Future<List<Package>> getPackagesByResident(String residentId) async {
    return getPackages(residentId: residentId);
  }

  Future<List<Package>> getPendingPackages() async {
    final response = await _client
        .from(SupabaseConfig.packagesTable)
        .select('*, resident:residents(*)')
        .order('received_at', ascending: false);

    List<dynamic> packages = response;
    packages = packages.where((p) => p['status'] == 'pending').toList();

    return packages.map((json) => Package.fromJson(json)).toList();
  }

  Future<Package> createPackage(Map<String, dynamic> data) async {
    data['created_at'] = DateTime.now().toIso8601String();
    data['updated_at'] = DateTime.now().toIso8601String();
    data['status'] = 'pending';

    final response = await _client
        .from(SupabaseConfig.packagesTable)
        .insert(data)
        .select('*, resident:residents(*)')
        .single();

    return Package.fromJson(response);
  }

  Future<Package> updatePackage(String id, Map<String, dynamic> data) async {
    data['updated_at'] = DateTime.now().toIso8601String();

    final response = await _client
        .from(SupabaseConfig.packagesTable)
        .update(data)
        .eq('id', id)
        .select('*, resident:residents(*)')
        .single();

    return Package.fromJson(response);
  }

  Future<void> deletePackage(String id) async {
    await _client
        .from(SupabaseConfig.packagesTable)
        .delete()
        .eq('id', id);
  }

  Future<Package> markAsDelivered(String id) async {
    return updatePackage(id, {
      'status': 'delivered',
      'delivered_at': DateTime.now().toIso8601String(),
    });
  }

  Future<Package> markAsNotified(String id, String via) async {
    return updatePackage(id, {
      'notified_via': via,
      'notified_at': DateTime.now().toIso8601String(),
    });
  }

  // --- Delivery Types ---
  Future<List<Map<String, dynamic>>> getDeliveryTypes() async {
    final response = await _client
        .from(SupabaseConfig.deliveryTypesTable)
        .select()
        .order('name');

    return (response as List).cast<Map<String, dynamic>>();
  }

  // --- Storage ---
  Future<String?> uploadAvatar(String filePath, String fileName) async {
    try {
      final bytes = await _getFileBytes(filePath);
      final path = '${SupabaseConfig.avatarBucket}/$fileName';

      await _client.storage
          .from(SupabaseConfig.avatarBucket)
          .uploadBinary(path, Uint8List.fromList(bytes), fileOptions: const FileOptions(upsert: true));

      final publicUrl = _client.storage
          .from(SupabaseConfig.avatarBucket)
          .getPublicUrl(path);

      return publicUrl;
    } catch (e) {
      return null;
    }
  }

  Future<void> deleteAvatar(String url) async {
    try {
      final path = _extractPathFromUrl(url, SupabaseConfig.avatarBucket);
      if (path != null) {
        await _client.storage
            .from(SupabaseConfig.avatarBucket)
            .remove([path]);
      }
    } catch (e) {
      // ignore
    }
  }

  Future<String?> uploadPackagePhoto(String filePath, String packageId) async {
    try {
      final bytes = await _getFileBytes(filePath);
      final path = 'packages/$packageId/${DateTime.now().millisecondsSinceEpoch}.jpg';

      await _client.storage
          .from('package-photos')
          .uploadBinary(path, Uint8List.fromList(bytes), fileOptions: const FileOptions(upsert: true));

      final publicUrl = _client.storage
          .from('package-photos')
          .getPublicUrl(path);

      return publicUrl;
    } catch (e) {
      return null;
    }
  }

  Future<List<int>> _getFileBytes(String filePath) async {
    throw UnimplementedError('File reading must be implemented using dart:io');
  }

  String? _extractPathFromUrl(String url, String bucket) {
    final prefix = _client.storage.from(bucket).getPublicUrl('');
    if (url.startsWith(prefix)) {
      return url.substring(prefix.length);
    }
    return null;
  }
}
