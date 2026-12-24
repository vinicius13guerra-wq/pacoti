import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../config/app_theme.dart';

/// Pad de assinatura: captura o traço com o dedo e devolve PNG (Uint8List).
class SignaturePadController extends ChangeNotifier {
  final List<List<Offset>> _strokes = [];
  Size _size = Size.zero;

  /// Cor do traço: marrom no claro, papelão no escuro (definida pelo
  /// SignaturePad a cada build a partir do brightness do tema).
  Color inkColor = AppColors.marrom;

  bool get isEmpty => _strokes.every((s) => s.length < 2);
  Size get size => _size;

  void setSize(Size s) => _size = s;

  void startStroke(Offset p) {
    _strokes.add([p]);
    notifyListeners();
  }

  void addPoint(Offset p) {
    if (_strokes.isEmpty) return;
    _strokes.last.add(p);
    notifyListeners();
  }

  void clear() {
    _strokes.clear();
    notifyListeners();
  }

  List<List<Offset>> get strokes => _strokes;

  /// Renderiza a assinatura como PNG transparente.
  Future<Uint8List?> toPngBytes({double pixelRatio = 3.0}) async {
    if (_size.width <= 0 || _size.height <= 0 || isEmpty) return null;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.scale(pixelRatio);
    final paint = Paint()
      ..color = inkColor
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final stroke in _strokes) {
      if (stroke.length < 2) continue;
      final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
      for (final p in stroke.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, paint);
    }
    final picture = recorder.endRecording();
    final img = await picture.toImage(
      (_size.width * pixelRatio).round(),
      (_size.height * pixelRatio).round(),
    );
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  }
}

class SignaturePad extends StatelessWidget {
  final SignaturePadController controller;
  final double height;

  const SignaturePad({
    super.key,
    required this.controller,
    this.height = 150,
  });

  @override
  Widget build(BuildContext context) {
    controller.inkColor =
        Theme.of(context).brightness == Brightness.dark
            ? AppColors.darkText
            : AppColors.marrom;
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color ?? Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).colorScheme.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          controller.setSize(constraints.biggest);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (d) => controller.startStroke(d.localPosition),
            onPanUpdate: (d) => controller.addPoint(d.localPosition),
            child: CustomPaint(
              painter: _SignaturePainter(controller),
              size: constraints.biggest,
            ),
          );
        },
      ),
    );
  }
}

class _SignaturePainter extends CustomPainter {
  final SignaturePadController controller;
  _SignaturePainter(this.controller) : super(repaint: controller);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = controller.inkColor
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final stroke in controller.strokes) {
      if (stroke.length < 2) continue;
      final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
      for (final p in stroke.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
