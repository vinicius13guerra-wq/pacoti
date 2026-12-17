import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../config/app_theme.dart';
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
      builder: (ctx) => const _BarcodePickerSheet(),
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

class _BarcodePickerSheet extends StatefulWidget {
  const _BarcodePickerSheet();

  @override
  State<_BarcodePickerSheet> createState() => _BarcodePickerSheetState();
}

class _BarcodePickerSheetState extends State<_BarcodePickerSheet> {
  final BarcodeService _service = BarcodeService();
  bool _isScanning = false;

  Future<void> _runScan(Future<String?> Function() scanner) async {
    if (kIsWeb) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'Escaneamento por câmera disponível no app Android/iOS. Digite o código manualmente.'),
          ),
        );
        Navigator.of(context).pop();
      }
      return;
    }

    setState(() => _isScanning = true);
    final result = await scanner();
    if (!mounted) return;
    setState(() => _isScanning = false);

    if (result != null && result.isNotEmpty) {
      Navigator.of(context).pop(result);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nenhum código de barras identificado na imagem.'),
        ),
      );
    }
  }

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
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
            ),
            if (_isScanning)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 12),
                    Text('Processando imagem...'),
                  ],
                ),
              )
            else ...[
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.qr_code_scanner_rounded,
                      color: AppColors.primary),
                ),
                title: const Text('Escanear com Câmera'),
                subtitle: const Text('QR Code ou código de barras'),
                onTap: () => _runScan(_service.scanFromCamera),
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.accentBlue.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.photo_library_rounded,
                      color: AppColors.accentBlue),
                ),
                title: const Text('Escolher da Galeria'),
                subtitle: const Text('Selecionar imagem com código'),
                onTap: () => _runScan(_service.scanFromGallery),
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.accentOrange.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.keyboard_rounded,
                      color: AppColors.accentOrange),
                ),
                title: const Text('Digitar Código'),
                subtitle: const Text('Inserir manualmente'),
                onTap: () => Navigator.of(context).pop(),
              ),
            ],
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
