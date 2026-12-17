import 'dart:typed_data';

class DeliveryConfirmation {
  final String id;
  final String packageId;
  final String residentId;
  final String method; // 'pin' | 'face'
  final bool confirmed;
  final DateTime confirmedAt;
  final String? ipAddress;

  DeliveryConfirmation({
    required this.id,
    required this.packageId,
    required this.residentId,
    required this.method,
    required this.confirmed,
    required this.confirmedAt,
    this.ipAddress,
  });

  factory DeliveryConfirmation.fromJson(Map<String, dynamic> json) {
    return DeliveryConfirmation(
      id: json['id'] as String,
      packageId: json['protocolo_id'] as String,
      residentId: json['morador_id'] as String,
      method: json['metodo'] as String,
      confirmed: json['confirmado'] as bool,
      confirmedAt: DateTime.parse(json['confirmado_em'] as String),
      ipAddress: json['ip_address'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'protocolo_id': packageId,
      'morador_id': residentId,
      'metodo': method,
      'confirmado': confirmed,
      'confirmado_em': confirmedAt.toIso8601String(),
      'ip_address': ipAddress,
    };
  }
}

class FaceValidationResult {
  final bool isValid;
  final double confidence;
  final String? error;
  final Uint8List? capturedImage;

  FaceValidationResult({
    required this.isValid,
    this.confidence = 0.0,
    this.error,
    this.capturedImage,
  });

  factory FaceValidationResult.error(String message) {
    return FaceValidationResult(isValid: false, error: message);
  }
}
