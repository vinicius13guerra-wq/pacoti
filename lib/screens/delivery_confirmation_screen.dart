import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../config/app_theme.dart';
import '../models/resident.dart';
import '../services/delivery_confirmation_service.dart';

class DeliveryConfirmationScreen extends StatefulWidget {
  final String packageId;
  final Resident resident;

  const DeliveryConfirmationScreen({
    super.key,
    required this.packageId,
    required this.resident,
  });

  @override
  State<DeliveryConfirmationScreen> createState() =>
      _DeliveryConfirmationScreenState();
}

class _DeliveryConfirmationScreenState
    extends State<DeliveryConfirmationScreen> {
  final _pinController = TextEditingController();
  final _service = DeliveryConfirmationService();

  String _method = 'pin'; // 'pin' | 'face'
  bool _isLoading = false;
  String? _errorMessage;

  // Face state
  Uint8List? _faceImageBytes;
  bool _faceValidated = false;
  bool _isCapturingFace = false;

  // PIN state
  bool _pinSetUp = false;
  bool _isCheckingPin = true;

  @override
  void initState() {
    super.initState();
    _checkPinExists();
  }

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _checkPinExists() async {
    final hasPin = await _service.hasPin(widget.resident.id);
    if (mounted) {
      setState(() {
        _pinSetUp = hasPin;
        _isCheckingPin = false;
      });
    }
  }

  Future<void> _captureFace() async {
    setState(() {
      _isCapturingFace = true;
      _errorMessage = null;
    });

    try {
      final file = await _service.captureFaceImage();
      if (file == null) {
        setState(() => _isCapturingFace = false);
        return;
      }

      final result = await _service.validateFaceImage(file);
      if (!mounted) return;

      if (result.isValid) {
        setState(() {
          _faceImageBytes = result.capturedImage;
          _faceValidated = true;
          _errorMessage = null;
          _isCapturingFace = false;
        });
      } else {
        setState(() {
          _errorMessage = result.error ?? 'Falha na validação facial';
          _faceValidated = false;
          _isCapturingFace = false;
        });
        _showErrorSnack(result.error ?? 'Falha na validação facial');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Erro: $e';
          _isCapturingFace = false;
        });
      }
    }
  }

  Future<void> _setupPin() async {
    final pin = _pinController.text.trim();
    if (pin.length != 4 || int.tryParse(pin) == null) {
      _showErrorSnack('Digite um PIN de 4 dígitos');
      return;
    }

    setState(() => _isLoading = true);
    try {
      await _service.savePin(widget.resident.id, pin);
      setState(() {
        _pinSetUp = true;
        _isLoading = false;
        _pinController.clear();
      });
      _showSuccessSnack('PIN cadastrado com sucesso!');
    } catch (e) {
      setState(() {
        _errorMessage = 'Erro: $e';
        _isLoading = false;
      });
    }
  }

  Future<void> _confirmDelivery() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      if (_method == 'pin') {
        final pin = _pinController.text.trim();
        if (pin.length != 4) {
          throw ArgumentError('Digite o PIN de 4 dígitos');
        }
        await _service.confirmDelivery(
          packageId: widget.packageId,
          residentId: widget.resident.id,
          method: 'pin',
          pin: pin,
        );
      } else {
        if (_faceImageBytes == null) {
          throw ArgumentError('Capture a foto facial primeiro');
        }
        await _service.confirmDelivery(
          packageId: widget.packageId,
          residentId: widget.resident.id,
          method: 'face',
          faceImageBytes: _faceImageBytes,
        );
      }

      if (!mounted) return;
      setState(() => _isLoading = false);
      _showSuccessSnack('Entrega confirmada com sucesso!');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Erro: $e';
        _isLoading = false;
      });
    }
  }

  void _showErrorSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: AppColors.error,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showSuccessSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: AppColors.success,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Confirmar Entrega'),
        actions: [
          IconButton(
            onPressed: _isLoading ? null : _confirmDelivery,
            icon: const Icon(Icons.check_rounded),
            tooltip: 'Confirmar',
          ),
        ],
      ),
      body: _isCheckingPin
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Resident info
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.primaryContainer.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 24,
                          backgroundColor: AppColors.primary,
                          child: Text(
                            widget.resident.name.isNotEmpty
                                ? widget.resident.name[0].toUpperCase()
                                : '?',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.resident.fullName,
                                style:
                                    const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Bloco ${widget.resident.block}, Apto ${widget.resident.apartment}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Method selector
                  Text(
                    'Método de Confirmação',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment<String>(
                        value: 'pin',
                        icon: Icon(Icons.pin_rounded),
                        label: Text('PIN'),
                      ),
                      ButtonSegment<String>(
                        value: 'face',
                        icon: Icon(Icons.face_rounded),
                        label: Text('Face'),
                      ),
                    ],
                    selected: {_method},
                    onSelectionChanged: (Set<String> sel) {
                      setState(() {
                        _method = sel.first;
                        _errorMessage = null;
                      });
                    },
                  ),
                  const SizedBox(height: 24),

                  // PIN section
                  if (_method == 'pin') _buildPinSection(isDark, context),
                  if (_method == 'face') _buildFaceSection(isDark, context),

                  if (_errorMessage != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.errorContainer.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.error_outline,
                              color: AppColors.error, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: TextStyle(color: AppColors.error),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),

                  // Confirm button
                  FilledButton.icon(
                    onPressed: _isLoading ? null : _confirmDelivery,
                    icon: _isLoading
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check_rounded),
                    label: Text(_isLoading ? 'Confirmando...' : 'Confirmar Entrega'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(double.infinity, 52),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildPinSection(bool isDark, BuildContext context) {
    if (!_pinSetUp) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.infoContainer.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline, color: AppColors.info, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Este morador ainda não possui PIN cadastrado. '
                    'Cadastre um PIN de 4 dígitos para confirmar a entrega.',
                    style: TextStyle(color: AppColors.info, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _pinController,
            keyboardType: TextInputType.number,
            maxLength: 4,
            obscureText: true,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 28,
              letterSpacing: 16,
              fontWeight: FontWeight.w700,
            ),
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: 'Novo PIN',
              hintText: '****',
              prefixIcon: Icon(Icons.pin_rounded),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _isLoading ? null : _setupPin,
              icon: _isLoading
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.add_rounded, size: 18),
              label: Text(_isLoading ? 'Salvando...' : 'Cadastrar PIN'),
            ),
          ),
        ],
      );
    }

    // Morador já tem PIN → pedir para digitar
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.successContainer.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Icon(Icons.check_circle_outline,
                  color: AppColors.success, size: 18),
              const SizedBox(width: 8),
              Text(
                'PIN cadastrado. Digite para confirmar a entrega.',
                style:
                    TextStyle(color: AppColors.success, fontSize: 13),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _pinController,
          keyboardType: TextInputType.number,
          maxLength: 4,
          obscureText: true,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 28,
            letterSpacing: 16,
            fontWeight: FontWeight.w700,
          ),
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(
            labelText: 'PIN do morador',
            hintText: '****',
            prefixIcon: Icon(Icons.pin_rounded),
          ),
          onSubmitted: (_) => _confirmDelivery(),
        ),
      ],
    );
  }

  Widget _buildFaceSection(bool isDark, BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.infoContainer.withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(Icons.info_outline, color: AppColors.info, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Solicite que o morador olhe para a câmera e '
                  'confirme o rosto.',
                  style: TextStyle(color: AppColors.info, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        if (_faceImageBytes != null && _faceValidated)
          Column(
            children: [
              Container(
                width: double.infinity,
                height: 200,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.success, width: 3),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(13),
                  child: Image.memory(
                    _faceImageBytes!,
                    fit: BoxFit.cover,
                    width: double.infinity,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.check_circle,
                      color: AppColors.success, size: 18),
                  const SizedBox(width: 6),
                  Text(
                    'Rosto validado com sucesso',
                    style: TextStyle(
                      color: AppColors.success,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () {
                      setState(() {
                        _faceImageBytes = null;
                        _faceValidated = false;
                      });
                    },
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Recapturar'),
                  ),
                ],
              ),
            ],
          )
        else
          Container(
            width: double.infinity,
            height: 200,
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.cardDark
                  : AppColors.cardLight,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.grey.shade300,
              ),
            ),
            child: _isCapturingFace
                ? const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 12),
                        Text('Capturando rosto...'),
                      ],
                    ),
                  )
                : IconButton(
                    onPressed: _captureFace,
                    icon: const Icon(
                      Icons.camera_alt_rounded,
                      size: 48,
                    ),
                    tooltip: 'Capturar rosto',
                  ),
          ),
      ],
    );
  }
}
