import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:permission_handler/permission_handler.dart';

/// Scanner de câmera AO VIVO: assim que a câmera abre, cada frame é analisado
/// pelo ML Kit e o primeiro código detectado é devolvido via
/// `Navigator.pop(code)`. Não é necessário tirar foto.
class LiveBarcodeScannerScreen extends StatefulWidget {
  const LiveBarcodeScannerScreen({super.key});

  static Future<String?> show(BuildContext context) {
    return Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => const LiveBarcodeScannerScreen(),
      ),
    );
  }

  @override
  State<LiveBarcodeScannerScreen> createState() =>
      _LiveBarcodeScannerScreenState();
}

class _LiveBarcodeScannerScreenState extends State<LiveBarcodeScannerScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  CameraController? _controller;
  final BarcodeScanner _mlScanner = BarcodeScanner(
    formats: [
      BarcodeFormat.qrCode,
      BarcodeFormat.ean8,
      BarcodeFormat.ean13,
      BarcodeFormat.code128,
      BarcodeFormat.code39,
      BarcodeFormat.code93,
      BarcodeFormat.itf,
      BarcodeFormat.pdf417,
      BarcodeFormat.aztec,
      BarcodeFormat.dataMatrix,
    ],
  );

  late final AnimationController _scanLineController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat(reverse: true);

  bool _isInitialized = false;
  bool _isProcessing = false;
  bool _done = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeScanner();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scanLineController.dispose();
    _stopScanner();
    _mlScanner.close();
    super.dispose();
  }

  Future<void> _stopScanner() async {
    final c = _controller;
    _controller = null;
    if (c != null) {
      try {
        if (c.value.isStreamingImages) {
          await c.stopImageStream();
        }
      } catch (_) {}
      try {
        await c.dispose();
      } catch (_) {}
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _stopScanner();
    } else if (state == AppLifecycleState.resumed && !_done) {
      _initializeScanner();
    }
  }

  Future<void> _initializeScanner() async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      setState(() => _errorMessage =
          'Leitura automática disponível apenas em Android/iOS.');
      return;
    }

    final hasPermission = await Permission.camera.request();
    if (!hasPermission.isGranted) {
      if (!mounted) return;
      setState(() => _errorMessage =
          'Permissão de câmera negada. Habilite nas configurações do app.');
      return;
    }

    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (!mounted) return;
        setState(() => _errorMessage = 'Nenhuma câmera disponível.');
        return;
      }

      final backCamera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      final controller = CameraController(
        backCamera,
        ResolutionPreset.high,
        enableAudio: false,
      );

      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }

      _controller = controller;
      await controller.startImageStream(_processCameraImage);

      if (!mounted) return;
      setState(() {
        _isInitialized = true;
        _errorMessage = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = 'Erro ao iniciar câmera: $e');
    }
  }

  Future<void> _processCameraImage(CameraImage image) async {
    if (_isProcessing || _done) return;
    final controller = _controller;
    if (controller == null) return;

    _isProcessing = true;
    try {
      final rotation = InputImageRotationValue.fromRawValue(
              controller.description.sensorOrientation) ??
          InputImageRotation.rotation0deg;

      final format = InputImageFormatValue.fromRawValue(image.format.raw);
      if (format == null) return;
      if (format != InputImageFormat.nv21 &&
          format != InputImageFormat.yuv_420_888) {
        return;
      }
      if (image.planes.isEmpty) return;

      final bytesPerRow = image.planes.first.bytesPerRow;
      final allBytes = BytesBuilder(copy: false);
      for (final plane in image.planes) {
        allBytes.add(plane.bytes);
      }
      final inputImage = InputImage.fromBytes(
        bytes: allBytes.takeBytes(),
        metadata: InputImageMetadata(
          size: Size(image.width.toDouble(), image.height.toDouble()),
          rotation: rotation,
          format: format,
          bytesPerRow: bytesPerRow,
        ),
      );

      final barcodes = await _mlScanner.processImage(inputImage);
      for (final barcode in barcodes) {
        final raw = barcode.rawValue?.trim();
        if (raw != null && raw.isNotEmpty) {
          _done = true;
          try {
            await HapticFeedback.mediumImpact();
          } catch (_) {}
          await _stopScanner();
          if (mounted) {
            Navigator.of(context).pop(raw);
          }
          return;
        }
      }
    } catch (_) {
      // frame não reconhecido / erro transitório: ignora e tenta o próximo
    } finally {
      _isProcessing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(child: _buildBody(context)),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.no_photography_outlined,
                  size: 64, color: Colors.redAccent),
              const SizedBox(height: 24),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 16),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.arrow_back_rounded),
                label: const Text('Voltar'),
              ),
            ],
          ),
        ),
      );
    }

    final controller = _controller;
    if (!_isInitialized || controller == null) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: Colors.white),
            SizedBox(height: 24),
            Text('Abrindo câmera...',
                style: TextStyle(color: Colors.white70, fontSize: 16)),
          ],
        ),
      );
    }

    final side = MediaQuery.of(context).size.width * 0.72;

    return Stack(
      fit: StackFit.expand,
      children: [
        Center(
          child: AspectRatio(
            aspectRatio: controller.value.aspectRatio,
            child: CameraPreview(controller),
          ),
        ),
        IgnorePointer(
          child: CustomPaint(painter: _ScanOverlayPainter()),
        ),
        IgnorePointer(
          child: Center(
            child: SizedBox(
              width: side,
              height: side,
              child: AnimatedBuilder(
                animation: _scanLineController,
                builder: (context, child) {
                  return Stack(
                    children: [
                      Positioned(
                        top: 8 + _scanLineController.value * (side - 18),
                        left: 8,
                        right: 8,
                        child: Container(
                          height: 2,
                          decoration: BoxDecoration(
                            color: const Color(0xFF00E676),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF00E676)
                                    .withValues(alpha: 0.6),
                                blurRadius: 8,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.7),
                  Colors.transparent
                ],
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                    tooltip: 'Fechar',
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Escanear Código',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.7),
                  Colors.transparent
                ],
              ),
            ),
            child: const Padding(
              padding: EdgeInsets.fromLTRB(24, 16, 24, 32),
              child: Column(
                children: [
                  Text(
                    'Aponte a câmera para o código',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'A leitura é automática — não precisa tirar foto',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white60, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ScanOverlayPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final side = size.width * 0.72;
    final rect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: side,
      height: side,
    );

    final overlay = Path()
      ..addRect(Offset.zero & size)
      ..addRect(rect)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(
      overlay,
      Paint()..color = Colors.black.withValues(alpha: 0.55),
    );

    final border = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;

    const corner = 28.0;
    final l = rect.left, t = rect.top, r = rect.right, b = rect.bottom;
    canvas.drawLine(Offset(l, t + corner), Offset(l, t), border);
    canvas.drawLine(Offset(l, t), Offset(l + corner, t), border);
    canvas.drawLine(Offset(r - corner, t), Offset(r, t), border);
    canvas.drawLine(Offset(r, t), Offset(r, t + corner), border);
    canvas.drawLine(Offset(l, b - corner), Offset(l, b), border);
    canvas.drawLine(Offset(l, b), Offset(l + corner, b), border);
    canvas.drawLine(Offset(r - corner, b), Offset(r, b), border);
    canvas.drawLine(Offset(r, b), Offset(r, b - corner), border);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
