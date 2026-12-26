import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/resident.dart';
import '../config/app_theme.dart';
import '../utils/text_normalize.dart';

class ResidentRegisterPopup extends StatefulWidget {
  final Function(Resident)? onResidentCreated;

  const ResidentRegisterPopup({
    super.key,
    this.onResidentCreated,
  });

  @override
  State<ResidentRegisterPopup> createState() => _ResidentRegisterPopupState();

  static Future<Map<String, dynamic>?> show(
    BuildContext context, {
    Function(Resident)? onResidentCreated,
  }) {
    return showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (context) => ResidentRegisterPopup(
        onResidentCreated: onResidentCreated,
      ),
    );
  }
}

class _ResidentRegisterPopupState extends State<ResidentRegisterPopup> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _surnameController = TextEditingController();
  final _blockController = TextEditingController();
  final _apartmentController = TextEditingController();
  final _whatsappController = TextEditingController();
  bool _isLoading = false;

  @override
  void dispose() {
    _nameController.dispose();
    _surnameController.dispose();
    _blockController.dispose();
    _apartmentController.dispose();
    _whatsappController.dispose();
    super.dispose();
  }

  String? _validateRequired(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Campo obrigatório';
    }
    return null;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      // Postel (item 10): salva só os dígitos — a máscara
      // "(00) 00000-0000" é só visual, na digitação.
      final whatsapp = TextNormalize.digitsOnly(_whatsappController.text);
      final residentData = {
        'nome': _nameController.text.trim(),
        'sobrenome': _surnameController.text.trim(),
        'bloco': _blockController.text.trim(),
        'apartamento': _apartmentController.text.trim(),
        'whatsapp': whatsapp,
      };

      if (mounted) {
        Navigator.of(context).pop(residentData);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao cadastrar: $e')),
        );
      }
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.person_add_rounded,
                      color: Theme.of(context).colorScheme.onSurface,
                      size: 28,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Cadastrar morador',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(
                        Icons.close,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Preencha os dados para vincular futuras encomendas.',
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(
                          color: Theme.of(context)
                              .colorScheme
                              .onSurfaceVariant),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _nameController,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Nome *',
                          hintText: 'João',
                        ),
                        validator: _validateRequired,
                        textInputAction: TextInputAction.next,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _surnameController,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Sobrenome *',
                          hintText: 'Silva',
                        ),
                        validator: _validateRequired,
                        textInputAction: TextInputAction.next,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _blockController,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          labelText: 'Bloco *',
                          hintText: 'A',
                        ),
                        validator: _validateRequired,
                        textInputAction: TextInputAction.next,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _apartmentController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Apartamento *',
                          hintText: '101',
                        ),
                        validator: _validateRequired,
                        textInputAction: TextInputAction.next,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _whatsappController,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(15),
                  ],
                  decoration: InputDecoration(
                    labelText: 'WhatsApp (opcional)',
                    hintText: '(00) 00000-0000',
                    prefixIcon: Icon(
                      Icons.phone,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  onChanged: (value) {
                    // Corta em 11 dígitos (DDD + 9 dígitos): 11 dígitos
                    // formatados são '(00) 00000-0000', 15 caracteres —
                    // o LengthLimiting(15) acima passa a ser exato.
                    // Postel (item 10): a máscara é aplicada na
                    // digitação; ao salvar vão só os dígitos.
                    var digits = TextNormalize.digitsOnly(value);
                    if (digits.length > 11) {
                      digits = digits.substring(0, 11);
                    }
                    String formatted;
                    if (digits.length <= 2) {
                      formatted = '($digits';
                    } else if (digits.length <= 7) {
                      formatted =
                          '(${digits.substring(0, 2)}) ${digits.substring(2)}';
                    } else {
                      formatted =
                          '(${digits.substring(0, 2)}) ${digits.substring(2, 7)}-${digits.substring(7)}';
                    }
                    _whatsappController.value = TextEditingValue(
                      text: formatted,
                      selection:
                          TextSelection.collapsed(offset: formatted.length),
                    );
                  },
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _isLoading ? null : _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.azul,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13),
                      ),
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Cadastrar'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
