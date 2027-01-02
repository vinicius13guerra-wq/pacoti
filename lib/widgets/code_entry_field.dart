import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:icons_d2/vadivam.dart';

import 'shake_field.dart';

/// Item 9 (1.0.30+31): erro de código fica no campo — balança,
/// borda vermelha e mensagem do que fazer. A folha NÃO fecha.
///
/// Estado do erro do campo de código, compartilhado por
/// DeliverySheet e BatchDeliverySheet: `showError` mostra a
/// mensagem e balança o campo; `clearError` limpa o erro (a borda
/// volta ao normal). O widget se inscreve e se redesenha sozinho.
class CodeEntryFieldController extends ChangeNotifier {
  String? _errorText;
  int _shakeCount = 0;

  String? get errorText => _errorText;
  int get shakeCount => _shakeCount;

  void showError(String message) {
    _errorText = message;
    _shakeCount++;
    notifyListeners();
  }

  void clearError() {
    if (_errorText == null) return;
    _errorText = null;
    notifyListeners();
  }
}

/// Campo de código de retirada compartilhado por DeliverySheet e
/// BatchDeliverySheet: mesmo teclado, mesmo estilo, mesmo shake e
/// mesma borda vermelha de erro nas duas folhas. O código errado
/// fica no campo (não limpa o que foi digitado).
class CodeEntryField extends StatefulWidget {
  final TextEditingController controller;
  final CodeEntryFieldController fieldController;
  final String labelText;
  final String? hintText;
  final bool enabled;

  const CodeEntryField({
    super.key,
    required this.controller,
    required this.fieldController,
    required this.labelText,
    this.hintText,
    this.enabled = true,
  });

  @override
  State<CodeEntryField> createState() => _CodeEntryFieldState();
}

class _CodeEntryFieldState extends State<CodeEntryField> {
  @override
  void initState() {
    super.initState();
    widget.fieldController.addListener(_onFieldChanged);
  }

  @override
  void didUpdateWidget(CodeEntryField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fieldController != widget.fieldController) {
      oldWidget.fieldController.removeListener(_onFieldChanged);
      widget.fieldController.addListener(_onFieldChanged);
    }
  }

  @override
  void dispose() {
    widget.fieldController.removeListener(_onFieldChanged);
    super.dispose();
  }

  void _onFieldChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return ShakeField(
      shakeCount: widget.fieldController.shakeCount,
      child: TextFormField(
        controller: widget.controller,
        enabled: widget.enabled,
        // Teclado completo (não só numérico): o
        // código de retirada é gerado só com
        // números, mas encomendas antigas podem ter
        // códigos com letras — e o teclado numérico
        // impedia de digitá-los.
        keyboardType: TextInputType.text,
        textCapitalization: TextCapitalization.characters,
        inputFormatters: [
          // Códigos novos têm 4 dígitos (Task 13, 1.0.36+37),
          // mas encomendas registradas antes disso têm códigos
          // de 6 dígitos que continuam validando (a RPC
          // check_pickup_code compara por igualdade, sem impor
          // tamanho) — o campo precisa aceitar os 6, senão a
          // encomenda antiga não entrega.
          LengthLimitingTextInputFormatter(6),
        ],
        onChanged: (_) {
          // Item 9: digitou de novo — limpa o
          // erro do campo (a borda volta ao normal).
          widget.fieldController.clearError();
        },
        style: const TextStyle(
          // Von Restorff (item 8): o código é o
          // elemento mais saliente da confirmação
          // — dígitos grandes e espaçados.
          fontSize: 20,
          letterSpacing: 4,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
        decoration: InputDecoration(
          labelText: widget.labelText,
          hintText: widget.hintText,
          prefixIcon: const VadivamIcon(VadivamIcons.keyRound, size: 20),
          // Item 9: erro aqui = borda vermelha.
          errorText: widget.fieldController.errorText,
        ),
      ),
    );
  }
}
