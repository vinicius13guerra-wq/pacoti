import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:icons_d2/vadivam.dart';
import '../config/app_theme.dart';
import '../services/barcode_service.dart';
import 'live_barcode_scanner.dart';

class BarcodeScannerWidget extends StatelessWidget {
  final Function(String) onCodeScanned;
  final VoidCallback? onPhotoTaken;

  const BarcodeScannerWidget({
    super.key,
    required this.onCodeScanned,
    this.onPhotoTaken,
  });

  static Future<String?> showPicker(BuildContext context) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const _BarcodePickerSheet(),
    );
    if (choice == '__live__') {
      if (!context.mounted) return null;
      return LiveBarcodeScannerScreen.show(context);
    }
    return choice;
  }

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: () async {
        final result = await showPicker(context);
        if (result != null) {
          onCodeScanned(result);
        }
      },
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.azul,
        foregroundColor: Colors.white,
        minimumSize: const Size(double.infinity, 48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(13),
        ),
      ),
      icon: const VadivamIcon(VadivamIcons.scanQrCode, size: 20),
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
      // Murphy (item 7a): leitura falhou — orientação clara em vez
      // de silêncio (o campo manual continua disponível na tela de
      // protocolo).
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Não consegui ler o código na imagem — tente aproximar/afastar ou digite o código manualmente.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color ?? Theme.of(context).colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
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
                color: Theme.of(context).colorScheme.outline,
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
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: VadivamIcon(VadivamIcons.scanQrCode,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? AppColors.azulOnDark
                          : AppColors.azul, size: 20),
                ),
                title: const Text('Escanear com Câmera'),
                subtitle:
                    const Text('Leitura automática — aponte para o código'),
                onTap: () => Navigator.of(context).pop('__live__'),
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: VadivamIcon(VadivamIcons.images,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? AppColors.azulOnDark
                          : AppColors.azul, size: 20),
                ),
                title: const Text('Escolher da Galeria'),
                subtitle: const Text('Selecionar imagem com código'),
                onTap: () => _runScan(_service.scanFromGallery),
              ),
            ],
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
