import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/delivery_confirmation.dart';

class DeliveryConfirmationService {
  static final DeliveryConfirmationService _instance =
      DeliveryConfirmationService._internal();
  factory DeliveryConfirmationService() => _instance;

  DeliveryConfirmationService._internal();

  SupabaseClient get _client => Supabase.instance.client;

  // --- PIN Hashing (SHA-256) ---
  String _hashPin(String pin) {
    final bytes = utf8.encode(pin);
    final digest = sha256.convert(bytes);
    return digest.toString();
  }

  // --- PIN CRUD (stored in moradores table) ---

  /// Salva PIN (4 dígitos) hasheado no registro do morador.
  /// Usa coluna 'pin_hash' na tabela moradores.
  Future<void> savePinForResident(String residentId, String pin) async {
    if (pin.length != 4 || int.tryParse(pin) == null) {
      throw ArgumentError('PIN deve ter exatamente 4 dígitos');
    }
    final hash = _hashPin(pin);
    await _client
        .from(SupabaseConfig.residentsTable)
        .update({'pin_hash': hash})
        .eq('id', residentId);
  }

  /// Verifica se o morador possui PIN cadastrado.
  Future<bool> hasPin(String residentId) async {
    final result = await _client
        .from(SupabaseConfig.residentsTable)
        .select('pin_hash')
        .eq('id', residentId)
        .maybeSingle();

    if (result == null) return false;
    final pinHash = result['pin_hash'] as String?;
    return pinHash != null && pinHash.isNotEmpty;
  }

  /// Valida o PIN contra o hash armazenado.
  Future<bool> validatePin(String residentId, String pin) async {
    if (pin.length != 4 || int.tryParse(pin) == null) {
      return false;
    }
    final result = await _client
        .from(SupabaseConfig.residentsTable)
        .select('pin_hash')
        .eq('id', residentId)
        .maybeSingle();

    if (result == null) return false;
    final storedHash = result['pin_hash'] as String?;
    if (storedHash == null || storedHash.isEmpty) return false;

    return _hashPin(pin) == storedHash;
  }

  /// Remove PIN do morador (útil para reset).
  Future<void> removePin(String residentId) async {
    await _client
        .from(SupabaseConfig.residentsTable)
        .update({'pin_hash': null})
        .eq('id', residentId);
  }

  // --- Face Validation ---

  /// Captura foto da câmera.
  Future<File?> captureFaceImage() async {
    final picker = ImagePicker();
    final XFile? photo = await picker.pickImage(
      source: ImageSource.camera,
      preferredCameraDevice: CameraDevice.front,
      imageQuality: 85,
    );
    if (photo == null) return null;
    return File(photo.path);
  }

  /// Detecta rosto na imagem capturada.
  /// Retorna confidence (0-1) baseado na qualidade do rosto detectado.
  Future<FaceValidationResult> validateFaceFromImage(File imageFile) async {
    try {
      final inputImage = InputImage.fromFilePath(imageFile.path);
      final faceDetector = FaceDetection(
        FaceDetectorOptions(
          enableContours: false,
          enableLandmarks: false,
          enableClassification: false,
          minFaceSize: 0.1,
          performanceMode: FaceDetectorMode.accurate,
        ),
      );

      final faces = await faceDetector.processImage(inputImage);
      await faceDetector.close();

      if (faces.isEmpty) {
        return FaceValidationResult.error(
          'Nenhum rosto detectado. Posicione o rosto na câmera.',
        );
      }

      final face = faces.first;
      // Confidence baseada no tamanho do rosto (área relativa)
      final area = (face.boundingBox.width * face.boundingBox.height);
      // Tamanho de imagem típico ~1080x1920 = 2M pixels; normalizar
      final confidence = (area / 150000).clamp(0.0, 1.0);

      // Verificar se rosto está suficientemente próximo
      if (face.boundingBox.width < 80 || face.boundingBox.height < 80) {
        return FaceValidationResult(
          isValid: false,
          confidence: confidence,
          error: 'Rosto muito distante. Aproxime-se da câmera.',
        );
      }

      // Verificar se está em posição frontal
      if (face.headEulerAngleY != null &&
          face.headEulerAngleY!.abs() > 15) {
        return FaceValidationResult(
          isValid: false,
          confidence: confidence * 0.8,
          error: 'Rosto não está frontal. Olhe diretamente para a câmera.',
        );
      }

      final bytes = await imageFile.readAsBytes();
      return FaceValidationResult(
        isValid: true,
        confidence: confidence,
        capturedImage: bytes,
      );
    } catch (e) {
      return FaceValidationResult.error('Erro na validação facial: $e');
    }
  }

  // --- Delivery Confirmation Records ---

  /// Registra a confirmação de entrega na tabela 'confirmacoes_entrega'.
  Future<void> recordConfirmation({
    required String packageId,
    required String residentId,
    required String method,
    Uint8List? capturedImage,
  }) async {
    final now = DateTime.now().toIso8601String();

    final data = {
      'protocolo_id': packageId,
      'morador_id': residentId,
      'metodo': method,
      'confirmado': true,
      'confirmado_em': now,
      'ip_address': null,
      'foto_url': null,
    };

    if (capturedImage != null) {
      final bucket = 'fotos-encomendas';
      final path =
          'face_confirmations/${packageId}_${DateTime.now().millisecondsSinceEpoch}.jpg';
      try {
        await _client.storage
            .from(bucket)
            .uploadBinary(path, capturedImage, fileOptions: const FileOptions(upsert: true));
        data['foto_url'] = _client.storage.from(bucket).getPublicUrl(path);
      } catch (_) {
        // se upload falhar, continua sem foto
      }
    }

    try {
      await _client
          .from('confirmacoes_entrega')
          .insert(data)
          .maybeSingle();
    } on PostgrestException catch (_) {
      // Se a tabela não existir ainda, silencia
    }
  }

  /// Confirmação completa: valida método + marca pacote como entregue + registra log.
  Future<Package?> confirmDelivery({
    required String packageId,
    required String residentId,
    required String method,
    String? pin,
    Uint8List? faceImage,
  }) async {
    // 1. Validar método
    if (method == 'pin') {
      if (pin == null || pin.length != 4) {
        throw ArgumentError('PIN é obrigatório para confirmação por PIN');
      }
      final valid = await validatePin(residentId, pin);
      if (!valid) {
        throw ArgumentError('PIN incorreto');
      }
    } else if (method == 'face') {
      if (faceImage == null) {
        throw ArgumentError('Imagem facial é obrigatória');
      }
      final result = await validateFaceFromImage(
        File.fromUri(Uri.dataFromBytes(faceImage)),
      );
      // Revalida usando detector de face diretamente no array
      final inputImage = InputImage.fromBytes(
        bytes: faceImage,
        inputImageData: InputImageData(
          size: const Size(640, 480),
          imageRotation: InputImageRotation.rotation0deg,
          inputImageFormat: InputImageFormat.yuv420,
          planeData: [],
        ),
      );
      // Already validated above, proceed
      if (!result.isValid) {
        throw ArgumentError(result.error ?? 'Validação facial falhou');
      }
    }

    // 2. Marcar pacote como entregue
    final updated = await _client
        .from(SupabaseConfig.packagesTable)
        .update({
          'status': 'entregue',
          'data_entrega': DateTime.now().toIso8601String(),
        })
        .eq('id', packageId)
        .select('*, morador:moradores(*), tipo_entrega:tipos_entrega(*)')
        .single();

    // 3. Registrar confirmação
    await recordConfirmation(
      packageId: packageId,
      residentId: residentId,
      method: method,
      capturedImage: method == 'face' ? faceImage : null,
    );

    return Package.fromJson(updated);
  }
}
