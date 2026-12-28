import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../config/app_theme.dart';
import '../models/delivery_proof.dart';
import '../models/package.dart';
import '../services/delivery_service.dart';
import '../services/supabase_service.dart';
import '../utils/text_normalize.dart';
import '../widgets/app_grid.dart';
import '../widgets/shake_field.dart';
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
  bool _usarCodigo = false;
  bool _usarPin = false;
  bool _usarAssinatura = true;
  bool _excepcional = false;

  final _signature = SignaturePadController();
  Uint8List? _fotoBytes;
  Uint8List? _assinaturaBytes;
  bool _isLoading = false;
  bool _carregando = true;
  String? _erro;

  /// Item 9 (1.0.30+31): erro de código fica no campo — balança,
  /// borda vermelha e mensagem do que fazer. A folha NÃO fecha.
  String? _codeError;
  int _shakeCount = 0;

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
      _usarPin = temPin;
    }
    // O código de retirada não vem mais na listagem (C4): lê só o
    // deste pacote (o RLS restringe a linha ao condomínio do
    // porteiro). Se o pacote já tem código, não pede para digitar.
    final pickup = await _service.getPickupCode(widget.package.id);
    final codigo = pickup?['codigo_retirada'] as String?;
    if (codigo != null && codigo.isNotEmpty) {
      _codigoPacote = codigo;
      _usarCodigo = false;
    }
    if (!mounted) return;
    setState(() => _carregando = false);
  }

  /// R4: devolve null quando NENHUM método de validação foi
  /// selecionado (e não é retirada excepcional). Antes o método
  /// defaultava para 'assinatura' mesmo com a assinatura
  /// desmarcada — a entrega era registrada como "assinatura" sem
  /// prova nenhuma.
  String? _metodoSelecionado() {
    if (_excepcional) return 'excepcional';
    final partes = <String>[];
    if (_usarPin) partes.add('pin');
    if (_usarCodigo) partes.add('codigo_retirada');
    if (_usarAssinatura) partes.add('assinatura');
    if (_fotoBytes != null) partes.add('foto');
    if (partes.isEmpty) return null;
    if (_usarPin && _usarAssinatura && partes.length == 2)
      return 'pin_assinatura';
    if (_usarCodigo && _usarAssinatura && partes.length == 2) {
      return 'codigo_assinatura';
    }
    if (_usarCodigo && _usarAssinatura && _fotoBytes != null) {
      return 'codigo_foto_assinatura';
    }
    if (_usarPin) return 'pin';
    if (_usarCodigo) return 'codigo_retirada';
    if (_usarAssinatura) return 'assinatura';
    if (_fotoBytes != null) return 'foto';
    return null;
  }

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
      setState(() => _fotoBytes = bytes);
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

  /// Postel (item 10): aceita espaços e traços no código ("123 456",
  /// "123-456") — normaliza para só dígitos antes de validar.
  /// Códigos antigos com letras passam como estão (o pickupCode só
  /// vale para o caso só-dígitos).
  String _normalizePickupCode(String input) {
    final raw = input.trim();
    if (RegExp(r'^[\d\s-]+$').hasMatch(raw)) {
      return TextNormalize.pickupCode(raw);
    }
    return raw;
  }

  Future<void> _confirmar() async {
    setState(() {
      _isLoading = true;
      _erro = null;
      _codeError = null;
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
      if (_excepcional && _obsCtrl.text.trim().isEmpty) {
        throw ArgumentError(
          'A retirada excepcional precisa de uma justificativa.',
        );
      }
      if (_usarCodigo && _normalizePickupCode(_codigoCtrl.text).isEmpty) {
        throw ArgumentError('Informe o código de retirada.');
      }
      if (_usarPin && _pinCtrl.text.trim().length != 4) {
        throw ArgumentError('Informe o PIN de 4 dígitos.');
      }
      final assinatura = _usarAssinatura ? await _signature.toPngBytes() : null;
      if (_usarAssinatura && assinatura == null) {
        throw ArgumentError('Peça a assinatura de quem está retirando.');
      }

      final pkg = widget.package;
      final nomeRetirante = _retiranteTipo == 'morador'
          ? (pkg.resident?.fullName ?? 'Morador')
          : (_retiranteTipo == 'autorizado'
              ? (_autorizadoSelecionado?.nome ?? _nomeCtrl.text)
              : _nomeCtrl.text);
      final codigoRetirada =
          _usarCodigo ? _normalizePickupCode(_codigoCtrl.text) : null;

      final confirmed = await _service.confirmDelivery(
        pkg: pkg,
        metodo: metodo,
        pin: _usarPin ? _pinCtrl.text.trim() : null,
        codigoRetirada: codigoRetirada,
        retiranteNome: nomeRetirante.trim(),
        retiranteDocumento:
            _docCtrl.text.trim().isEmpty ? null : _docCtrl.text.trim(),
        retiranteTipo: _retiranteTipo,
        retiranteAutorizadoPor: _autorizadoPorCtrl.text.trim().isEmpty
            ? null
            : _autorizadoPorCtrl.text.trim(),
        observacao: _excepcional ? _obsCtrl.text.trim() : null,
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
        if (isCodeError) {
          _erro = null;
          _codeError = msg.contains('inválido')
              ? 'Código incorreto. Confira os 6 dígitos com o morador e tente de novo.'
              : msg;
          _shakeCount++;
        } else {
          _erro = msg;
          _codeError = null;
        }
      });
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
                        Text('QUEM ESTÁ RETIRANDO?',
                            style: Theme.of(context).textTheme.titleSmall),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: [
                            _ChoiceChip(
                              label: 'Próprio morador',
                              icon: Icons.person_rounded,
                              selected: _retiranteTipo == 'morador',
                              onTap: () =>
                                  setState(() => _retiranteTipo = 'morador'),
                            ),
                            _ChoiceChip(
                              label: 'Autorizado',
                              icon: Icons.badge_outlined,
                              selected: _retiranteTipo == 'autorizado',
                              onTap: () =>
                                  setState(() => _retiranteTipo = 'autorizado'),
                            ),
                            _ChoiceChip(
                              label: 'Outra pessoa',
                              icon: Icons.people_outline,
                              selected: _retiranteTipo == 'outro',
                              onTap: () =>
                                  setState(() => _retiranteTipo = 'outro'),
                            ),
                            _ChoiceChip(
                              label: 'Portaria',
                              icon: Icons.support_agent_rounded,
                              selected: _retiranteTipo == 'funcionario',
                              onTap: () => setState(
                                  () => _retiranteTipo = 'funcionario'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        if (_retiranteTipo == 'autorizado') ...[
                          if (_autorizados.isNotEmpty)
                            DropdownButtonFormField<AuthorizedPerson>(
                              value: _autorizadoSelecionado,
                              items: _autorizados
                                  .map((a) => DropdownMenuItem(
                                        value: a,
                                        child: Text(
                                            '${a.nome}${a.parentesco != null ? ' (${a.parentesco})' : ''}'),
                                      ))
                                  .toList(),
                              onChanged: (v) =>
                                  setState(() => _autorizadoSelecionado = v),
                              decoration: const InputDecoration(
                                labelText: 'Morador autorizado',
                                prefixIcon: Icon(Icons.verified_user_outlined),
                              ),
                            ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _nomeCtrl,
                            decoration: const InputDecoration(
                              labelText:
                                  'Nome de quem retira (se não for um autorizado cadastrado)',
                              prefixIcon: Icon(Icons.person_outline),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ] else if (_retiranteTipo == 'outro') ...[
                          TextFormField(
                            controller: _nomeCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Nome de quem está retirando *',
                              prefixIcon: Icon(Icons.person_outline),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (_retiranteTipo != 'morador' &&
                            _retiranteTipo != 'funcionario') ...[
                          TextFormField(
                            controller: _docCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Documento (CPF/RG) de quem retira',
                              prefixIcon: Icon(Icons.badge_outlined),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (_retiranteTipo == 'morador')
                          TextFormField(
                            controller: _nomeCtrl,
                            decoration: InputDecoration(
                              labelText: 'Nome de quem retira',
                              hintText: pkg.resident?.fullName ?? 'Morador',
                              prefixIcon: const Icon(Icons.person_outline),
                            ),
                          ),
                        if (_retiranteTipo == 'outro' ||
                            _retiranteTipo == 'autorizado') ...[
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _autorizadoPorCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Autorizado por (nome do morador)',
                              prefixIcon: Icon(Icons.phone_in_talk_outlined),
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),

                        // Validação
                        Text('COMO A ENTREGA FOI VALIDADA?',
                            style: Theme.of(context).textTheme.titleSmall),
                        const SizedBox(height: 8),
                        _CheckTile(
                          value: _usarCodigo,
                          icon: Icons.pin_outlined,
                          title: 'Código de retirada (uso único)',
                          subtitle:
                              'O morador recebe o código pelo WhatsApp e repassa a quem for retirar.',
                          onChanged: (v) => setState(() => _usarCodigo = v),
                        ),
                        if (_usarCodigo)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: ShakeField(
                              shakeCount: _shakeCount,
                              child: TextFormField(
                                controller: _codigoCtrl,
                                // Teclado completo (não só numérico): o
                                // código de retirada é gerado só com
                                // números, mas encomendas antigas podem ter
                                // códigos com letras — e o teclado numérico
                                // impedia de digitá-los.
                                keyboardType: TextInputType.text,
                                textCapitalization:
                                    TextCapitalization.characters,
                                inputFormatters: [
                                  LengthLimitingTextInputFormatter(6),
                                ],
                                onChanged: (_) {
                                  // Item 9: digitou de novo — limpa o
                                  // erro do campo (a borda volta ao normal).
                                  if (_codeError != null) {
                                    setState(() => _codeError = null);
                                  }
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
                                  labelText: 'Código de retirada (6 dígitos)',
                                  prefixIcon: const Icon(Icons.key_outlined),
                                  // Item 9: erro aqui = borda vermelha.
                                  errorText: _codeError,
                                ),
                              ),
                            ),
                          ),
                        if (_codigoPacote != null &&
                            _codigoPacote!.isNotEmpty &&
                            !_usarCodigo)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.key_outlined,
                                    size: 18,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Código do pacote',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                        // Von Restorff (item 8): o código
                                        // grande e espaçado, como nos
                                        // detalhes — é o que se confere
                                        // com o morador.
                                        Text(
                                          _codigoPacote!,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleLarge
                                              ?.copyWith(
                                                fontFeatures: const [
                                                  FontFeature.tabularFigures(),
                                                ],
                                                letterSpacing: 4,
                                              ),
                                        ),
                                        Text(
                                          'Confira com o morador se necessário',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        // Item 6.1: sem PIN habilitado no condomínio,
                        // a opção nem aparece.
                        if (_pinEnabled)
                          _CheckTile(
                            value: _usarPin,
                            icon: Icons.lock_outline_rounded,
                            title: 'PIN do morador',
                            subtitle:
                                'PIN de 4 dígitos cadastrado pelo morador no app.',
                            onChanged: (v) => setState(() => _usarPin = v),
                          ),
                        if (_pinEnabled && _usarPin)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: TextFormField(
                              controller: _pinCtrl,
                              keyboardType: TextInputType.number,
                              obscureText: true,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(4),
                              ],
                              style: const TextStyle(
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                              decoration: const InputDecoration(
                                labelText: 'PIN (4 dígitos)',
                                prefixIcon: Icon(Icons.password_rounded),
                              ),
                            ),
                          ),
                        _CheckTile(
                          value: _usarAssinatura,
                          icon: Icons.draw_outlined,
                          title: 'Assinatura de quem retira',
                          subtitle:
                              'Assine abaixo com o dedo (obrigatório para retirante).',
                          onChanged: (v) => setState(() => _usarAssinatura = v),
                        ),
                        if (_usarAssinatura) ...[
                          const SizedBox(height: 8),
                          SignaturePad(controller: _signature),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: () => _signature.clear(),
                              style: TextButton.styleFrom(
                                foregroundColor: Theme.of(context)
                                            .brightness ==
                                        Brightness.dark
                                    ? AppColors.azulOnDark
                                    : AppColors.azul,
                                // Alvo de toque 48dp (item 1).
                                minimumSize: const Size(0, 48),
                              ),
                              icon: const Icon(Icons.refresh_rounded, size: 18),
                              label: const Text('Limpar'),
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _pegarFoto,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Theme.of(context)
                                      .colorScheme
                                      .onSurface,
                                  side: BorderSide(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface),
                                  minimumSize:
                                      const Size(double.infinity, 48),
                                ),
                                icon: const Icon(Icons.photo_camera_outlined),
                                label: Text(_fotoBytes == null
                                    ? 'Foto do pacote/pessoa (opcional)'
                                    : 'Foto capturada'),
                              ),
                            ),
                            if (_fotoBytes != null)
                              IconButton(
                                onPressed: () =>
                                    setState(() => _fotoBytes = null),
                                icon: const Icon(Icons.close),
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Retirada excepcional
                        _CheckTile(
                          value: _excepcional,
                          icon: Icons.report_gmailerrorred_outlined,
                          title: 'Retirada excepcional',
                          subtitle:
                              'Quando o código/PIN não pôde ser usado. Fica marcada em amarelo na auditoria.',
                          onChanged: (v) => setState(() => _excepcional = v),
                        ),
                        if (_excepcional)
                          TextFormField(
                            controller: _obsCtrl,
                            maxLines: 2,
                            decoration: const InputDecoration(
                              labelText: 'Justificativa *',
                              hintText:
                                  'Ex.: interfone/morador não atendeu; código expirou...',
                              prefixIcon: Icon(Icons.notes_outlined),
                            ),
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
                              Icon(Icons.privacy_tip_outlined,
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
                              Icon(Icons.error_outline,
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
                            : const Icon(Icons.check_circle_outline),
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
              const Icon(
                Icons.check_circle_rounded,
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
                      Icon(
                        Icons.warning_amber_rounded,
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
                  icon: const Icon(Icons.refresh_rounded, size: 18),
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

class _ChoiceChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _ChoiceChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      avatar: Icon(
        icon,
        size: 16,
        color: selected
            ? Colors.white
            : (Theme.of(context).brightness == Brightness.dark
                ? AppColors.azulOnDark
                : AppColors.azul),
      ),
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: AppColors.azul,
      labelStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: selected
                ? Colors.white
                : Theme.of(context).colorScheme.onSurface,
          ),
    );
  }
}

class _CheckTile extends StatelessWidget {
  final bool value;
  final IconData icon;
  final String title;
  final String subtitle;
  final ValueChanged<bool> onChanged;

  const _CheckTile({
    required this.value,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return CheckboxListTile(
      value: value,
      onChanged: (v) => onChanged(v ?? false),
      activeColor: AppColors.azul,
      checkColor: Colors.white,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      secondary: Icon(icon,
          color: Theme.of(context).colorScheme.onSurface),
      title: Text(title, style: Theme.of(context).textTheme.bodyMedium),
      subtitle: Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
    );
  }
}
