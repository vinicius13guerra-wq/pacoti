import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:icons_d2/vadivam.dart';
import 'package:image_picker/image_picker.dart';

import '../config/app_theme.dart';
import '../models/delivery_method.dart';
import '../models/delivery_proof.dart';
import '../models/package.dart';
import '../services/barcode_service.dart';
import '../services/delivery_service.dart';
import '../services/supabase_service.dart';
import '../widgets/app_grid.dart';
import '../widgets/code_entry_field.dart';
import '../widgets/delivery_proof_capture.dart';
import '../widgets/delivery_retirante_form.dart';
import '../widgets/signature_pad.dart';

/// Folha de registro da entrega: quem retirou, como foi validado e os
/// comprovantes (código/PIN, assinatura e foto).
class DeliverySheet extends StatefulWidget {
  final Package package;

  const DeliverySheet({super.key, required this.package});

  static Future<bool?> show(BuildContext context, Package pkg) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DeliverySheet(package: pkg),
    );
  }

  @override
  State<DeliverySheet> createState() => _DeliverySheetState();
}

class _DeliverySheetState extends State<DeliverySheet> {
  final _formKey = GlobalKey<FormState>();
  final _service = DeliveryService();

  // Quem retirou
  String _retiranteTipo =
      'morador'; // morador | autorizado | outro | funcionario
  final _nomeCtrl = TextEditingController();
  final _docCtrl = TextEditingController();
  final _autorizadoPorCtrl = TextEditingController();
  List<AuthorizedPerson> _autorizados = [];
  AuthorizedPerson? _autorizadoSelecionado;

  // Validação
  final _codigoCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  final _obsCtrl = TextEditingController();
  // Um único método — os toggles editam este enum, por isso nunca
  // contradizem o método que vai para a confirmação.
  DeliveryMethod? _metodo = DeliveryMethod.assinatura;
  // Método que volta quando a retirada excepcional é desmarcada.
  DeliveryMethod? _metodoAntesExcepcional;

  final _signature = SignaturePadController();
  Uint8List? _fotoBytes;
  Uint8List? _assinaturaBytes;
  bool _isLoading = false;
  bool _carregando = true;
  String? _erro;

  final _codeField = CodeEntryFieldController();

  /// Item 6.1 (1.0.30+31): PIN fixo habilitado no condomínio?
  /// Default true (como hoje) até as configurações carregarem.
  bool _pinEnabled = true;

  /// Pico-fim (item 15): entrega confirmada — resumo do sucesso
  /// (morador, código usado, horário) em vez de só fechar a folha.
  ({String nome, String? codigo, DateTime horario})? _success;

  /// Murphy (item 7): a foto/assinatura foi enviada mas o upload
  /// falhou (o serviço engole a falha e devolve a URL nula) — a
  /// entrega está registrada, mas o comprovante não foi salvo.
  bool _fotoFalhou = false;
  bool _assinaturaFalhou = false;

  // Código de retirada deste pacote, lido sob demanda (C4): a
  // listagem não traz o código; a folha lê só o deste pacote.
  String? _codigoPacote;

  @override
  void initState() {
    super.initState();
    _carregarDados();
  }

  @override
  void dispose() {
    _nomeCtrl.dispose();
    _docCtrl.dispose();
    _autorizadoPorCtrl.dispose();
    _codigoCtrl.dispose();
    _codeField.dispose();
    _pinCtrl.dispose();
    _obsCtrl.dispose();
    _signature.dispose();
    super.dispose();
  }

  Future<void> _carregarDados() async {
    final residentId = widget.package.residentId;
    if (residentId != null) {
      _autorizados = await _service.getAuthorizedPeople(residentId);
      // Item 6.1: o PIN só é oferecido quando está habilitado no
      // condomínio (SQL 012; sem ele, ligado como hoje).
      _pinEnabled = await SupabaseService().isPinEnabled();
      final temPin = _pinEnabled && await _service.hasPin(residentId);
      // Sugere o PIN se o morador tem PIN cadastrado e o retirante é o morador.
      if (temPin) {
        _metodo = _comporMetodo(pin: true);
      }
    }
    // O código de retirada não vem mais na listagem (C4): lê só o
    // deste pacote (o RLS restringe a linha ao condomínio do
    // porteiro). Se o pacote já tem código, não pede para digitar.
    final pickup = await _service.getPickupCode(widget.package.id);
    final codigo = pickup?['codigo_retirada'] as String?;
    if (codigo != null && codigo.isNotEmpty) {
      _codigoPacote = codigo;
    }
    if (!mounted) return;
    setState(() => _carregando = false);
  }

  /// Método "por baixo" da retirada excepcional: enquanto o
  /// excepcional está marcado, os toggles editam o método que
  /// volta quando ele é desmarcado.
  DeliveryMethod? get _metodoBase =>
      _metodo == DeliveryMethod.excepcional
          ? _metodoAntesExcepcional
          : _metodo;

  void _setMetodoBase(DeliveryMethod? novo) {
    if (_metodo == DeliveryMethod.excepcional) {
      _metodoAntesExcepcional = novo;
    } else {
      _metodo = novo;
    }
  }

  /// Recompõe o método a partir dos componentes atuais, trocando
  /// só o componente passado (a foto vem de `_fotoBytes`).
  DeliveryMethod? _comporMetodo({
    bool? codigo,
    bool? pin,
    bool? assinatura,
  }) =>
      DeliveryMethod.fromComponents(
        codigo: codigo ?? _metodoBase?.requiresCode ?? false,
        pin: pin ?? _metodoBase?.requiresPin ?? false,
        assinatura: assinatura ?? _metodoBase?.requiresSignature ?? false,
        foto: _fotoBytes != null,
      );

  void _setCodigo(bool v) =>
      setState(() => _setMetodoBase(_comporMetodo(codigo: v)));

  void _setPin(bool v) => setState(() => _setMetodoBase(_comporMetodo(pin: v)));

  void _setAssinatura(bool v) =>
      setState(() => _setMetodoBase(_comporMetodo(assinatura: v)));

  void _setExcepcional(bool v) => setState(() {
        if (v) {
          _metodoAntesExcepcional = _metodo;
          _metodo = DeliveryMethod.excepcional;
        } else {
          _metodo = _metodoAntesExcepcional;
        }
      });

  /// R4: devolve null quando NENHUM método de validação foi
  /// selecionado (e não é retirada excepcional). Antes o método
  /// defaultava para 'assinatura' mesmo com a assinatura
  /// desmarcada — a entrega era registrada como "assinatura" sem
  /// prova nenhuma.
  DeliveryMethod? _metodoSelecionado() => _metodo;

  Future<void> _pegarFoto() async {
    // Murphy (item 7): a câmera pode falhar (permissão, hardware) —
    // avisa e deixa tentar de novo, em vez de estourar em silêncio.
    try {
      final picker = ImagePicker();
      final x = await picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 70,
        maxWidth: 1280,
      );
      if (x == null) return;
      final bytes = await x.readAsBytes();
      if (!mounted) return;
      setState(() {
        _fotoBytes = bytes;
        _setMetodoBase(_comporMetodo());
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não foi possível tirar a foto. Verifique a câmera e tente novamente.',
          ),
        ),
      );
    }
  }

  Future<void> _confirmar() async {
    _codeField.clearError();
    setState(() {
      _isLoading = true;
      _erro = null;
    });
    try {
      final metodo = _metodoSelecionado();
      // R4: sem prova nenhuma não confirma — exige código, PIN,
      // assinatura ou foto (ou a retirada excepcional, com
      // justificativa obrigatória).
      if (metodo == null) {
        throw ArgumentError(
          'Escolha ao menos um método de validação (código, PIN, '
          'assinatura ou foto) ou marque a retirada como excepcional.',
        );
      }
      if (_metodo == DeliveryMethod.excepcional &&
          _obsCtrl.text.trim().isEmpty) {
        throw ArgumentError(
          'A retirada excepcional precisa de uma justificativa.',
        );
      }
      if ((_metodoBase?.requiresCode ?? false) &&
          BarcodeService.normalizePickupCode(_codigoCtrl.text).isEmpty) {
        throw ArgumentError('Informe o código de retirada.');
      }
      if ((_metodoBase?.requiresPin ?? false) &&
          _pinCtrl.text.trim().length != 4) {
        throw ArgumentError('Informe o PIN de 4 dígitos.');
      }
      final assinatura = (_metodoBase?.requiresSignature ?? false)
          ? await _signature.toPngBytes()
          : null;
      if ((_metodoBase?.requiresSignature ?? false) && assinatura == null) {
        throw ArgumentError('Peça a assinatura de quem está retirando.');
      }

      final pkg = widget.package;
      final nomeRetirante = _retiranteTipo == 'morador'
          ? (pkg.resident?.fullName ?? 'Morador')
          : (_retiranteTipo == 'autorizado'
              ? (_autorizadoSelecionado?.nome ?? _nomeCtrl.text)
              : _nomeCtrl.text);
      final codigoRetirada = (_metodoBase?.requiresCode ?? false)
          ? BarcodeService.normalizePickupCode(_codigoCtrl.text)
          : null;

      final confirmed = await _service.confirmDelivery(
        pkg: pkg,
        metodo: metodo,
        pin: (_metodoBase?.requiresPin ?? false)
            ? _pinCtrl.text.trim()
            : null,
        codigoRetirada: codigoRetirada,
        retiranteNome: nomeRetirante.trim(),
        retiranteDocumento:
            _docCtrl.text.trim().isEmpty ? null : _docCtrl.text.trim(),
        retiranteTipo: _retiranteTipo,
        retiranteAutorizadoPor: _autorizadoPorCtrl.text.trim().isEmpty
            ? null
            : _autorizadoPorCtrl.text.trim(),
        observacao: _metodo == DeliveryMethod.excepcional
            ? _obsCtrl.text.trim()
            : null,
        assinaturaBytes: assinatura,
        fotoBytes: _fotoBytes,
        // Item 11: quem entregou (porteiro logado) fica registrado
        // em `entregue_por` e aparece nos detalhes e no recibo.
        entreguePor: await _service.currentOperatorName(),
      );
      if (!mounted) return;
      // Pico-fim (item 15): em vez de fechar em silêncio, mostra o
      // estado de sucesso com o resumo. Murphy (item 7): o upload
      // de comprovante falha sem estourar (URL nula no retorno) —
      // a entrega está válida, mas o comprovante não foi salvo: o
      // sucesso avisa e oferece tentar de novo, nunca some quieto.
      setState(() {
        _isLoading = false;
        _assinaturaBytes = assinatura;
        _success = (
          nome: nomeRetirante.trim(),
          codigo: codigoRetirada,
          horario: DateTime.now(),
        );
        _fotoFalhou =
            _fotoBytes != null && confirmed.fotoEntregaUrl == null;
        _assinaturaFalhou =
            assinatura != null && confirmed.assinaturaUrl == null;
      });
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().replaceFirst('Invalid argument(s): ', '');
      // Item 9: erro de código NÃO fecha a folha — fica no campo
      // (shake + borda vermelha + o que fazer). Os demais erros
      // continuam no aviso vermelho acima do botão.
      final isCodeError = msg.contains('Código de retirada');
      setState(() {
        _isLoading = false;
        _erro = isCodeError ? null : msg;
      });
      if (isCodeError) {
        _codeField.showError(msg.contains('inválido')
            ? 'Código incorreto. Confira os 6 dígitos com o morador e tente de novo.'
            : msg);
      } else {
        _codeField.clearError();
      }
    }
  }

  /// Murphy (item 7): tenta de novo o upload do comprovante que
  /// falhou — sobe o arquivo e grava a URL no pacote. A entrega já
  /// está registrada e continua válida com as outras provas; só o
  /// comprovante estava faltando.
  Future<void> _retryProofUpload() async {
    final pkg = widget.package;
    var ok = true;
    try {
      if (_fotoFalhou && _fotoBytes != null) {
        final url = await _service.uploadProof(
          _fotoBytes!,
          packageId: pkg.id,
          kind: 'foto',
        );
        if (url == null) {
          ok = false;
        } else {
          await SupabaseService()
              .updatePackage(pkg.id, {'foto_entrega_url': url});
          _fotoFalhou = false;
        }
      }
      if (_assinaturaFalhou && _assinaturaBytes != null) {
        final url = await _service.uploadProof(
          _assinaturaBytes!,
          packageId: pkg.id,
          kind: 'assinatura',
        );
        if (url == null) {
          ok = false;
        } else {
          await SupabaseService()
              .updatePackage(pkg.id, {'assinatura_url': url});
          _assinaturaFalhou = false;
        }
      }
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Comprovante enviado.'
              : 'Ainda não foi possível enviar. Verifique a conexão e tente novamente.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pkg = widget.package;
    // Pico-fim (item 15): depois de confirmar, o sucesso substitui
    // o formulário (o "Concluir" dele fecha a folha com true).
    if (_success != null) return _buildSuccessView(context);
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color ?? Theme.of(context).colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadii.sheetTop)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: _carregando
              ? const SizedBox(
                  height: 200,
                  child: Center(child: CircularProgressIndicator()))
              // Fitts (item 2): o "Confirmar entrega" fica fixo
              // embaixo, na zona do polegar — antes ele era o último
              // item da rolagem e sumia em formulário longo.
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: SingleChildScrollView(
                        padding:
                            const EdgeInsets.fromLTRB(
                                AppGrid.margin, 12, AppGrid.margin, 16),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                        Center(
                          child: Container(
                            width: 40,
                            height: 4,
                            decoration: BoxDecoration(
                              color:
                                Theme.of(context).colorScheme.outline,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Registrar entrega',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${pkg.packageCode ?? 'Sem código'} • ${pkg.resident?.fullName ?? 'Sem morador'}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (pkg.destinatario != null &&
                            pkg.destinatario!.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Destinatário no rótulo: ${pkg.destinatario}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                        const SizedBox(height: 16),

                        // Quem retirou
                        DeliveryRetiranteForm(
                          retiranteTipo: _retiranteTipo,
                          onRetiranteTipoChanged: (v) =>
                              setState(() => _retiranteTipo = v),
                          autorizados: _autorizados,
                          autorizadoSelecionado: _autorizadoSelecionado,
                          onAutorizadoSelecionadoChanged: (v) =>
                              setState(() => _autorizadoSelecionado = v),
                          nomeCtrl: _nomeCtrl,
                          docCtrl: _docCtrl,
                          autorizadoPorCtrl: _autorizadoPorCtrl,
                          residentName: pkg.resident?.fullName,
                        ),

                        // Validação
                        DeliveryProofCapture(
                          metodoBase: _metodoBase,
                          metodo: _metodo,
                          pinEnabled: _pinEnabled,
                          codigoPacote: _codigoPacote,
                          codigoCtrl: _codigoCtrl,
                          pinCtrl: _pinCtrl,
                          obsCtrl: _obsCtrl,
                          codeField: _codeField,
                          signature: _signature,
                          fotoBytes: _fotoBytes,
                          onSetCodigo: _setCodigo,
                          onSetPin: _setPin,
                          onSetAssinatura: _setAssinatura,
                          onSetExcepcional: _setExcepcional,
                          onTakePhoto: _pegarFoto,
                          onClearPhoto: () => setState(() {
                            _fotoBytes = null;
                            _setMetodoBase(_comporMetodo());
                          }),
                        ),

                        const SizedBox(height: 12),
                        // LGPD
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .outlineVariant,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              VadivamIcon(VadivamIcons.shieldQuestionMark,
                                  size: 16,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Coleta realizada conforme a LGPD (Lei 13.709/2018). '
                                  'Os dados de retirada (nome, documento, assinatura e foto) '
                                  'são usados apenas para registro, controle e segurança da operação, '
                                  'com acesso restrito à portaria/administração.',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                            ],
                          ),
                        ),

                      ],
                    ),
                  ),
                ),
              ),
                    // O erro fica logo acima do botão fixo, sempre
                    // visível — antes ficava no fim da rolagem e
                    // podia passar despercebido.
                    if (_erro != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                            AppGrid.margin, 4, AppGrid.margin, 8),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .errorContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              VadivamIcon(VadivamIcons.circleExclamationPoint,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .error,
                                  size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _erro!,
                                  style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .error),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                          AppGrid.margin, 0, AppGrid.margin, 24),
                      child: FilledButton.icon(
                        onPressed: _isLoading ? null : _confirmar,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.azul,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(double.infinity, 48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                        ),
                        icon: _isLoading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white),
                              )
                            : const VadivamIcon(VadivamIcons.circleCheck),
                        label: Text(_isLoading
                            ? 'Registrando...'
                            : 'Confirmar entrega'),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  /// Pico-fim (item 15): estado de sucesso da entrega confirmada —
  /// check + resumo (morador, código usado, horário). Se algum
  /// comprovante falhou no upload (item 7), avisa aqui e oferece
  /// tentar de novo; o "Concluir" fecha a folha com true.
  Widget _buildSuccessView(BuildContext context) {
    final success = _success!;
    final dateFormat =
        '${success.horario.day.toString().padLeft(2, '0')}/${success.horario.month.toString().padLeft(2, '0')}/${success.horario.year} às ${success.horario.hour.toString().padLeft(2, '0')}:${success.horario.minute.toString().padLeft(2, '0')}';
    final failedProof =
        _fotoFalhou && _assinaturaFalhou ? 'a foto e a assinatura' : _fotoFalhou ? 'a foto' : 'a assinatura';
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color ??
            Theme.of(context).colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadii.sheetTop)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              AppGrid.margin, 24, AppGrid.margin, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const VadivamIcon(
                VadivamIcons.circleCheck,
                size: 72,
                color: AppColors.azul,
              ),
              const SizedBox(height: 16),
              Text(
                'Entrega registrada',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SuccessRow(label: 'Retirado por', value: success.nome),
                    if (success.codigo != null)
                      _SuccessRow(
                        label: 'Código usado',
                        value: success.codigo!,
                        tabular: true,
                      ),
                    _SuccessRow(label: 'Horário', value: dateFormat),
                  ],
                ),
              ),
              if (_fotoFalhou || _assinaturaFalhou) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? AppColors.darkPendingContainer
                        : AppColors.pendingContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      VadivamIcon(
                        VadivamIcons.octagonExclamationPoint,
                        size: 20,
                        color: Theme.of(context).brightness == Brightness.dark
                            ? AppColors.darkPending
                            : AppColors.pending,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'A entrega foi registrada, mas $failedProof não '
                          'foi enviada. Verifique a conexão e tente novamente.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _retryProofUpload,
                  icon: const VadivamIcon(VadivamIcons.refreshCw, size: 18),
                  label: const Text('Tentar enviar novamente'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor:
                        Theme.of(context).colorScheme.onSurface,
                    side: BorderSide(
                        color: Theme.of(context).colorScheme.outline),
                    minimumSize: const Size(double.infinity, 48),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.azul,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
                child: const Text('Concluir'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Linha "rótulo: valor" do resumo de sucesso (item 15).
class _SuccessRow extends StatelessWidget {
  final String label;
  final String value;
  final bool tabular;

  const _SuccessRow({
    required this.label,
    required this.value,
    this.tabular = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontFeatures: tabular
                        ? const [FontFeature.tabularFigures()]
                        : null,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
