import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:icons_d2/vadivam.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../config/app_theme.dart';
import '../services/barcode_service.dart';

/// Scanner de câmera AO VIVO: assim que a câmera abre, cada código
/// detectado é devolvido via `Navigator.pop(code)` e o campo de código
/// da encomenda é preenchido na tela de protocolo.
///
/// Implementação com `mobile_scanner` (CameraX + ML Kit no Android):
/// ele cuida da conversão YUV/NV21, da rotação do sensor, do autofoco
/// contínuo e do zoom automático — que era onde a implementação manual
/// anterior (camera + google_mlkit direto) falhava silenciosamente e
/// nunca detectava nada.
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
  late final MobileScannerController _controller;
  late final AnimationController _scanLineController =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1600),
      )..repeat(reverse: true);

  bool _done = false;
  bool _torchOn = false;

  /// Murphy (item 7a): se nada for lido em 8s, mostra orientação na
  /// tela em vez de deixar o porteiro olhando para a câmera em
  /// silêncio. O botão "Digitar o código manualmente" já existe
  /// abaixo; a dica só explica o que tentar antes dele.
  Timer? _hintTimer;
  bool _showScanHint = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Trava em retrato para o preview não girar/estirar.
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
    ]);
    _hintTimer = Timer(const Duration(seconds: 8), () {
      if (mounted && !_done) setState(() => _showScanHint = true);
    });
    _controller = MobileScannerController(
      formats: const [
        BarcodeFormat.qrCode,
        BarcodeFormat.ean8,
        BarcodeFormat.ean13,
        BarcodeFormat.upcA,
        BarcodeFormat.upcE,
        BarcodeFormat.code128,
        BarcodeFormat.code39,
        BarcodeFormat.code93,
        BarcodeFormat.codabar,
        BarcodeFormat.itf,
        BarcodeFormat.pdf417,
        BarcodeFormat.aztec,
        BarcodeFormat.dataMatrix,
      ],
      detectionSpeed: DetectionSpeed.normal,
      detectionTimeoutMs: 250,
      facing: CameraFacing.back,
      torchEnabled: false,
      // Aproxima sozinho quando o código está perto/longe demais.
      autoZoom: true,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _hintTimer?.cancel();
    _scanLineController.dispose();
    _controller.dispose();
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_done) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _controller.stop();
    } else if (state == AppLifecycleState.resumed) {
      _controller.start();
    }
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final barcode in capture.barcodes) {
      final raw = (barcode.rawValue ?? barcode.displayValue)?.trim();
      if (raw != null && raw.isNotEmpty) {
        _done = true;
        try {
          HapticFeedback.mediumImpact();
        } catch (_) {}
        _controller.stop();
        if (mounted) {
          // Etiquetas com QR de logística devolvem JSON: salva só o id.
          Navigator.of(context).pop(BarcodeService.extractTrackingCode(raw));
        }
        return;
      }
    }
  }

  Future<void> _toggleTorch() async {
    try {
      await _controller.toggleTorch();
      if (mounted) {
        setState(() => _torchOn = !_torchOn);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final side = size.width * 0.72;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            MobileScanner(
              controller: _controller,
              onDetect: _onDetect,
              errorBuilder: (context, error) {
                final isPermission =
                    error.errorCode == MobileScannerErrorCode
                        .permissionDenied;
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const VadivamIcon(
                          VadivamIcons.cameraOff,
                          size: 64,
                          color: AppColors.errorContainer,
                        ),
                        const SizedBox(height: 24),
                        Text(
                          isPermission
                              ? 'Permissão de câmera negada. Habilite nas configurações do app.'
                              : 'Não foi possível abrir a câmera (${error.errorCode}).',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 24),
                        FilledButton.icon(
                          onPressed: () =>
                              Navigator.of(context).pop(),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.azul,
                            foregroundColor: Colors.white,
                          ),
                          icon: const VadivamIcon(VadivamIcons.arrowLeft, size: 20),
                          label: const Text('Voltar'),
                        ),
                      ],
                    ),
                  ),
                );
              },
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
                            top: 8 +
                                _scanLineController.value * (side - 18),
                            left: 8,
                            right: 8,
                            child: Container(
                              height: 2,
                              decoration: BoxDecoration(
                                color: AppColors.azul,
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.azul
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
                      Colors.transparent,
                    ],
                  ),
                ),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const VadivamIcon(
                          VadivamIcons.x,
                          color: Colors.white,
                          size: 20
                        ),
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
                      IconButton(
                        onPressed: _toggleTorch,
                        icon: _torchOn
                              ? const VadivamIcon(
                                  VadivamIcons.flashlight,
                                  color: Colors.white,
                                  size: 20
                                )
                              : const VadivamIcon(
                                  VadivamIcons.flashlightOff,
                                  color: Colors.white,
                                  size: 20
                                ),
                        tooltip: 'Lanterna',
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
                      Colors.transparent,
                    ],
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
                  child: Column(
                    children: [
                      const Text(
                        'Aponte a câmera para o código',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'A leitura é automática — não precisa tirar foto',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.6),
                          fontSize: 13,
                        ),
                      ),
                      // Murphy (item 7a): orientação quando a leitura
                      // não acontece — aproximar/afastar ou digitar.
                      if (_showScanHint) ...[
                        const SizedBox(height: 12),
                        const Text(
                          'Não consegui ler o código — tente aproximar '
                          'ou afastar a câmera, ou digite o código '
                          'manualmente abaixo.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text(
                          'Digitar o código manualmente',
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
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
