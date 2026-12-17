import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:permission_handler/permission_handler.dart';

class LiveBarcodeScannerScreen extends StatefulWidget {
  const LiveBarcodeScannerScreen({super.key});

  @override
  State<LiveBarcodeScannerScreen> createState() =>
      _LiveBarcodeScannerScreenState();
}

class _LiveBarcodeScannerScreenState extends State<LiveBarcodeScannerScreen>
    with WidgetsBindingObserver {
  CameraController? _controller;
  BarcodeScanner _mlScanner = BarcodeScanner(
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
  bool _isInitialized = false;
  bool _isScanning = false;
  String? _lastScannedCode;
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
    _controller?.dispose();
    _mlScanner.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    if (state == AppLifecycleState.inactive) {
      controller.dispose();
    } else if (state == AppLifecycleState.resumed) {
      _initializeScanner();
    }
  }

  Future<void> _initializeScanner() async {
    if (kIsWeb) {
      setState(() {
        _errorMessage =
            'Escaneamento ao vivo disponível apenas em Android/iOS.';
      });
      return;
    }

    final hasPermission = await Permission.camera.request();
    if (!hasPermission.isGranted) {
      setState(() {
        _errorMessage =
            'Permissão de câmera negada. Habilite nas configurações.';
      });
      return;
    }

    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        setState(() {
          _errorMessage = 'Nenhuma câmera disponível.';
        });
        return;
      }

      final backCamera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      _controller = CameraController(
        backCamera,
        ResolutionPreset.high,
        enableAudio: false,
      );

      await _controller!.initialize();
      await _controller!.startImageStream(_processCameraImage);

      if (mounted) {
        setState(() {
          _isInitialized = true;
          _errorMessage = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Erro ao iniciar câmera: $e';
        });
      }
    }
  }

  Future<void> _processCameraImage(CameraImage image) async {
    if (_isScanning) return;

    final controller = _controller;
    if (controller == null) return;

    try {
      final camera = controller.description;
      final rotation = InputImageRotationValue.fromRawValue(camera.sensorOrientation);
      if (rotation == null) return;

      final format = InputImageFormatValue.fromRawValue(image.format.raw);
      if (format == null ||
          (format != InputImageFormat.nv21 && format != InputImageFormat.yuv_420_888)) {
        return;
      }

      final inputImage = InputImage.fromBytes(
        bytes: _concatenatePlanes(image.planes),
        metadata: InputImageMetadata(
          size: Size(image.width.toDouble(), image.height.toDouble()),
          rotation: rotation,
          format: format,
          bytesPerRow: image.planes[0].bytesPerRow,
        ),
      );

      final barcodes = await _mlScanner.processImage(inputImage);

      if (barcodes.isEmpty) return;

      for (final barcode in barcodes) {
        final rawValue = barcode.rawValue;
        if (rawValue == null || rawValue.isEmpty) continue;

        if (_lastScannedCode == rawValue) continue;

        setState(() {
          _isScanning = true;
          _lastScannedCode = rawValue;
        });

        if (mounted) {
          await _provideHapticFeedback();
          Navigator.of(context).pop(rawValue);
        }
        break;
      }
    } catch (_) {
      // silently ignore processing errors
    }
  }

  Uint8List _concatenatePlanes(List<Plane> planes) {
    final allBytes = WriteBuffer();
    for (final plane in planes) {
      allBytes.putUint8List(plane.bytes);
    }
    return allBytes.done().buffer.asUint8List();
  }

  Future<void> _provideHapticFeedback() async {
    try {
      if (mounted && !kIsWeb && Platform.isAndroid) {
        // haptic on success is optional; keep it simple
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: _buildBody(context),
      ),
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
              const Icon(Icons.error_outline_rounded, size: 64, color: Colors.redAccent),
              const SizedBox(height: 24),
              Text(
                _errorMessage!,
                style: const TextStyle(color: Colors.white, fontSize: 16),
                textAlign: TextAlign.center,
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

    if (!_isInitialized || _controller == null) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: Colors.white),
            SizedBox(height: 24),
            Text(
              'Iniciando câmera...',
              style: TextStyle(color: Colors.white70, fontSize: 16),
            ),
          ],
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        // Camera preview
        Center(
          child: AspectRatio(
            aspectRatio: _controller!.value.aspectRatio,
            child: CameraPreview(_controller!),
          ),
        ),

        // Scanning overlay
        _buildScanOverlay(),

        // Top bar
        _buildTopBar(context),

        // Bottom hints
        _buildBottomHints(context),

        // Scanning indicator
        if (_isScanning)
          Positioned(
            bottom: 120,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
                    SizedBox(width: 8),
                    Text(
                      'Código detectado!',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildScanOverlay() {
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Darkened corners
          CustomPaint(
            painter: _ScanOverlayPainter(),
            size: Size.infinite,
          ),
          // Scanning line animation
          Center(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final scanWidth = constraints.maxWidth * 0.7;
                final scanHeight = constraints.maxWidth * 0.7;
                return Container(
                  width: scanWidth,
                  height: scanHeight,
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.white.withValues(alpha: 0.5), width: 2),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: AnimatedBuilder(
                    animation: _scanLineController,
                    builder: (context, child) {
                      final value = _scanLineController.value;
                      final scanAreaSize = scanHeight - 40;
                      final yOffset = 20 + value * scanAreaSize;
                      return Stack(
                        children: [
                          Positioned(
                            top: yOffset,
                            left: 0,
                            right: 0,
                            child: Container(
                              height: 2,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    Colors.transparent,
                                    Colors.greenAccent,
                                    Colors.transparent,
                                  ],
                                ),
                              ),
                            ),
                          ),
                          // Corner brackets
                          ..._cornerDecorations(),
                        ],
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _cornerDecorations() {
    // This is handled by the painter for cleaner code
    return [];
  }

  Widget _buildTopBar(BuildContext context) {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.black.withValues(alpha: 0.7), Colors.transparent],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                IconButton.filled(
                  onPressed: () => Navigator.of(context).pop(),
                  style: IconButton.filledWith(size: 36).style,
                  icon: const Icon(Icons.close_rounded, size: 22),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    'Escanear Código',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomHints(BuildContext context) {
    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [Colors.black.withValues(alpha: 0.7), Colors.transparent],
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
            child: Column(
              children: [
                Text(
                  'Posicione o código dentro da área',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'QR Code ou código de barras',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.6),
                    fontSize: 13,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Scan line animation controller
  late final _AnimationController _scanLineController = _AnimationController._();

  @override
  void didUpdateWidget(covariant LiveBarcodeScannerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _scanLineController._start();
  }

  @override
  void deactivate() {
    _scanLineController._stop();
    super.deactivate();
  }
}

class _AnimationController {
  double _value = 0;
  double _direction = 1;
  Timer? _timer;

  _AnimationController._() {
    _start();
  }

  void _start() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      _value += 0.02 * _direction;
      if (_value >= 1) {
        _value = 1;
        _direction = -1;
      } else if (_value <= 0) {
        _value = 0;
        _direction = 1;
      }
    });
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  double get value => _value;
}

class _ScanOverlayPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black.withValues(alpha: 0.6)
      ..style = PaintingStyle.fill;

    final scanAreaSize = size.width * 0.7;
    final scanAreaHeight = scanAreaSize;
    final left = (size.width - scanAreaSize) / 2;
    final top = (size.height - scanAreaHeight) / 2;
    const cornerLength = 24.0;
    const cornerWidth = 4.0;

    // Top dark area
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, top),
      paint,
    );

    // Bottom dark area
    canvas.drawRect(
      Rect.fromLTWH(0, top + scanAreaHeight, size.width, size.height - top - scanAreaHeight),
      paint,
    );

    // Left dark area
    canvas.drawRect(
      Rect.fromLTWH(0, top, left, scanAreaHeight),
      paint,
    );

    // Right dark area
    canvas.drawRect(
      Rect.fromLTWH(left + scanAreaSize, top, size.width - left - scanAreaSize, scanAreaHeight),
      paint,
    );

    // Corner brackets (white)
    final cornerPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = cornerWidth
      ..strokeCap = StrokeCap.round;

    // Top-left
    canvas.drawLine(Offset(left, top + cornerLength), Offset(left, top), cornerPaint);
    canvas.drawLine(Offset(left, top), Offset(left + cornerLength, top), cornerPaint);

    // Top-right
    canvas.drawLine(
        Offset(left + scanAreaSize - cornerLength, top),
        Offset(left + scanAreaSize, top),
        cornerPaint);
    canvas.drawLine(
        Offset(left + scanAreaSize, top),
        Offset(left + scanAreaSize, top + cornerLength),
        cornerPaint);

    // Bottom-left
    canvas.drawLine(
        Offset(left, top + scanAreaHeight - cornerLength),
        Offset(left, top + scanAreaHeight),
        cornerPaint);
    canvas.drawLine(
        Offset(left, top + scanAreaHeight),
        Offset(left + cornerLength, top + scanAreaHeight),
        cornerPaint);

    // Bottom-right
    canvas.drawLine(
        Offset(left + scanAreaSize - cornerLength, top + scanAreaHeight),
        Offset(left + scanAreaSize, top + scanAreaHeight),
        cornerPaint);
    canvas.drawLine(
        Offset(left + scanAreaSize, top + scanAreaHeight - cornerLength),
        Offset(left + scanAreaSize, top + scanAreaHeight),
        cornerPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
