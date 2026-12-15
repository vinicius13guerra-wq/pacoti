import 'package:flutter/material.dart';
import '../../services/barcode_service.dart';

class BarcodeScannerWidget extends StatelessWidget {
  final Function(String) onCodeScanned;
  final VoidCallback? onPhotoTaken;

  const BarcodeScannerWidget({
    super.key,
    required this.onCodeScanned,
    this.onPhotoTaken,
  });

  static Future<String?> showPicker(BuildContext context) async {
    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _BarcodePickerSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ElevatedButton.icon(
      onPressed: () async {
        final result = await showPicker(context);
        if (result != null) {
          onCodeScanned(result);
        }
      },
      icon: const Icon(Icons.qr_code_scanner),
      label: const Text('Escanear Código'),
    );
  }
}

class _BarcodePickerSheet extends StatelessWidget {
  final BarcodeService _service = BarcodeService();

  _BarcodePickerSheet();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                'Escanear Código',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            ListTile(
              leading: const Icon(Icons.qr_code_scanner, size: 28),
              title: const Text('Escanear com Câmera'),
              subtitle: const Text('QR Code ou código de barras'),
              onTap: () async {
                Navigator.of(context).pop();
                final result = await _service.scanFromCamera();
                if (result != null && context.mounted) {
                  // Return the result via a callback mechanism
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined, size: 28),
              title: const Text('Escolher da Galeria'),
              subtitle: const Text('Selecionar imagem com código'),
              onTap: () async {
                Navigator.of(context).pop();
                final result = await _service.scanFromGallery();
                if (result != null && context.mounted) {
                  // Return the result via a callback mechanism
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined, size: 28),
              title: const Text('Tirar Foto'),
              subtitle: const Text('Foto do pacote'),
              onTap: () {
                Navigator.of(context).pop();
              },
            ),
            ListTile(
              leading: const Icon(Icons.keyboard_outlined, size: 28),
              title: const Text('Digitar Código'),
              onTap: () {
                Navigator.of(context).pop();
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
