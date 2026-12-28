import 'dart:convert';
import 'dart:io';
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

import '../utils/text_normalize.dart';

class BarcodeService {
  static final BarcodeService _instance = BarcodeService._internal();
  factory BarcodeService() => _instance;
  BarcodeService._internal();

  final ImagePicker _picker = ImagePicker();

  /// Alguns códigos (ex.: etiquetas de logística com QR) devolvem um
  /// JSON em vez do código de rastreio — ex.:
  /// `{"id":"48898933679","t":"lm"}`. Nesse caso salva só o "id".
  /// Também é o caminho do código digitado/escaneado no Protocolo
  /// (ver `ProtocolScreen._scanBarcode`).
  ///
  /// Item 10 (Postel): códigos escaneados/digitados chegam com
  /// espaços e traços (leitura/OCR, digitação) — esses são removidos
  /// antes de devolver. Códigos de rastreio são alfanuméricos, por
  /// isso NÃO se usa `digitsOnly` aqui (ele apagaria as letras);
  /// o caminho JSON não muda: continua devolvendo só o "id".
  static String extractTrackingCode(String raw) {
    final value = raw.trim();
    if (!value.startsWith('{')) {
      return value.replaceAll(RegExp(r'[\s-]'), '');
    }
    try {
      final decoded = jsonDecode(value);
      if (decoded is Map<String, dynamic>) {
        final id = decoded['id'];
        if (id is String && id.trim().isNotEmpty) return id.trim();
      }
    } catch (_) {
      // Não é JSON válido: devolve o valor original.
    }
    return value;
  }

  /// Postel (item 10): aceita espaços e traços no código ("123 456",
  /// "123-456") — normaliza para só dígitos antes de validar.
  /// Códigos antigos com letras passam como estão (o pickupCode só
  /// vale para o caso só-dígitos).
  ///
  /// Não é o `extractTrackingCode`: ele tira espaços/traços de
  /// qualquer código (inclusive com letras) e desembrulha JSON —
  /// para o código de retirada digitado, um código com letras
  /// passa como está, por isso a normalização própria fica aqui,
  /// compartilhada pelas folhas de entrega.
  static String normalizePickupCode(String input) {
    final raw = input.trim();
    if (RegExp(r'^[\d\s-]+$').hasMatch(raw)) {
      return TextNormalize.pickupCode(raw);
    }
    return raw;
  }

  late final BarcodeScanner _barcodeScanner = BarcodeScanner(
    formats: [
      BarcodeFormat.ean8,
      BarcodeFormat.ean13,
      BarcodeFormat.qrCode,
      BarcodeFormat.code128,
      BarcodeFormat.code39,
      BarcodeFormat.code93,
      BarcodeFormat.itf,
      BarcodeFormat.pdf417,
    ],
  );

  Future<bool> requestCameraPermission() async {
    final status = await Permission.camera.request();
    return status.isGranted;
  }

  Future<String?> scanFromCamera() async {
    final hasPermission = await requestCameraPermission();
    if (!hasPermission) {
      return null;
    }

    try {
      final pickedFile = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 80,
        preferredCameraDevice: CameraDevice.rear,
      );

      if (pickedFile == null) return null;

      final inputImage = InputImage.fromFilePath(pickedFile.path);
      final barcodes = await _barcodeScanner.processImage(inputImage);

      for (final barcode in barcodes) {
        final rawValue = barcode.rawValue;
        if (rawValue != null && rawValue.isNotEmpty) {
          return extractTrackingCode(rawValue);
        }
      }

      return null;
    } catch (e) {
      return null;
    }
  }

  Future<String?> scanFromGallery() async {
    try {
      final pickedFile = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
      );

      if (pickedFile == null) return null;

      final inputImage = InputImage.fromFilePath(pickedFile.path);
      final barcodes = await _barcodeScanner.processImage(inputImage);

      for (final barcode in barcodes) {
        final rawValue = barcode.rawValue;
        if (rawValue != null && rawValue.isNotEmpty) {
          return extractTrackingCode(rawValue);
        }
      }

      return null;
    } catch (e) {
      return null;
    }
  }

  Future<File?> takePhoto() async {
    final hasPermission = await requestCameraPermission();
    if (!hasPermission) return null;

    try {
      final pickedFile = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
        preferredCameraDevice: CameraDevice.rear,
      );

      if (pickedFile == null) return null;
      return File(pickedFile.path);
    } catch (e) {
      return null;
    }
  }

  Future<File?> pickImage() async {
    try {
      final pickedFile = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );

      if (pickedFile == null) return null;
      return File(pickedFile.path);
    } catch (e) {
      return null;
    }
  }

  void dispose() {
    _barcodeScanner.close();
  }
}
