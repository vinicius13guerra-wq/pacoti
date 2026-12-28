import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';

import '../config/app_theme.dart';
import '../models/package.dart';
import '../services/delivery_service.dart';
import '../services/receipt_pdf.dart';
import '../widgets/delivery_sheet.dart';

/// Modal de detalhes da encomenda: aparece ao tocar no card no Rastreio.
/// Mostra todos os dados (inclusive os que já aparecem no card), a entrega,
/// quem recebeu, como foi validada, comprovantes e ações.
class PackageDetailsSheet extends StatefulWidget {
  final Package package;
  final VoidCallback? onChanged;

  const PackageDetailsSheet({
    super.key,
    required this.package,
    this.onChanged,
  });

  static Future<void> show(
    BuildContext context,
    Package pkg, {
    VoidCallback? onChanged,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => PackageDetailsSheet(package: pkg, onChanged: onChanged),
    );
  }

  @override
  State<PackageDetailsSheet> createState() => _PackageDetailsSheetState();
}

class _PackageDetailsSheetState extends State<PackageDetailsSheet> {
  Package get pkg => widget.package;

  // Código de retirada deste pacote, lido sob demanda (C4): a
  // listagem não traz o código; os detalhes leem só o deste pacote
  // (o RLS restringe a linha ao condomínio do porteiro).
  String? _codigoRetirada;
  DateTime? _codigoRetiradaUsadoEm;

  // Item 8 (1.0.31+32): contestação registrada nesta abertura da
  // folha — widget.package é um snapshot e não muda sozinho, então
  // o estado local mostra a caixa vermelha na hora, sem esperar o
  // reload (o reload traz o flag do banco na próxima abertura).
  DateTime? _contestadaEmLocal;
  String? _contestacaoMotivoLocal;
  DateTime? get _contestadaEm => _contestadaEmLocal ?? pkg.contestadaEm;
  String? get _contestacaoMotivo =>
      _contestacaoMotivoLocal ?? pkg.contestacaoMotivo;

  @override
  void initState() {
    super.initState();
    _carregarCodigoRetirada();
  }

  Future<void> _carregarCodigoRetirada() async {
    final pickup = await DeliveryService().getPickupCode(pkg.id);
    final codigo = pickup?['codigo_retirada'] as String?;
    if (codigo == null || codigo.isEmpty || !mounted) return;
    final usado = pickup?['codigo_retirada_usado_em'];
    setState(() {
      _codigoRetirada = codigo;
      _codigoRetiradaUsadoEm = usado == null
          ? null
          : DateTime.tryParse(usado.toString());
    });
  }

  String _fmt(DateTime? d) =>
      d == null ? '—' : DateFormat('dd/MM/yyyy • HH:mm').format(d.toLocal());

  String statusLabel() {
    switch (pkg.status) {
      case 'recebido':
        return 'Recebido';
      case 'entregue':
        return 'Entregue';
      case 'cancelado':
        return 'Cancelado';
      default:
        return pkg.status;
    }
  }

  Color statusColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    switch (pkg.status) {
      case 'recebido':
        return isDark ? AppColors.darkPending : AppColors.pending;
      case 'entregue':
        return Theme.of(context).colorScheme.onSurfaceVariant;
      case 'cancelado':
        return Theme.of(context).colorScheme.error;
      default:
        return Theme.of(context).colorScheme.onSurfaceVariant;
    }
  }

  @override
  Widget build(BuildContext context) {
    final proof = pkg.deliveryProof;
    final isEntregue = pkg.status == 'entregue';

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: Theme.of(context).cardTheme.color ?? Theme.of(context).colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          ),
          child: Column(
            children: [
              // Handle
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.outline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              // Header fixo
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Destino do Hero do card (item 4): o código
                          // cresce do Rastreio até aqui — e volta.
                          Hero(
                            tag: 'package-code-${pkg.id}',
                            child: Text(
                              pkg.packageCode ?? 'Sem código',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            pkg.deliveryTypeName.isEmpty
                                ? 'Tipo não informado'
                                : pkg.deliveryTypeName,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: statusColor(context)
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        statusLabel(),
                        style: Theme.of(context)
                            .textTheme
                            .labelMedium
                            ?.copyWith(color: statusColor(context)),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                  children: [
                    // Essencial primeiro (item 5): morador, código de
                    // retirada e status (no cabeçalho). O resto fica
                    // atrás de expansões, fechadas por padrão.
                    _SectionTitle(
                        icon: Icons.person_outline,
                        title: 'Morador responsável'),
                    if (pkg.resident != null) ...[
                      _InfoRow(label: 'Nome', value: pkg.resident!.fullName),
                      _InfoRow(
                        label: 'Endereço',
                        value:
                            'Bloco ${pkg.resident!.block}, Apto ${pkg.resident!.apartment}',
                      ),
                      if (pkg.resident!.whatsapp != null &&
                          pkg.resident!.whatsapp!.isNotEmpty)
                        _InfoRow(
                            label: 'WhatsApp', value: pkg.resident!.whatsapp!),
                    ] else
                      const _InfoRow(
                          label: 'Morador', value: 'Sem morador vinculado'),
                    if (pkg.destinatario != null &&
                        pkg.destinatario!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      _HighlightBox(
                        icon: Icons.local_shipping_outlined,
                        color: Theme.of(context).brightness ==
                                Brightness.dark
                            ? AppColors.azulOnDark
                            : AppColors.azul,
                        text: 'Destinatário no rótulo: ${pkg.destinatario}',
                      ),
                    ],

                    // Código de retirada — essencial, com botão de
                    // cópia de 48dp (item 1).
                    if (_codigoRetirada != null && _codigoRetirada!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 4),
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
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Código de retirada',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                    ),
                                    // Von Restorff (item 8): o código de
                                    // retirada é o elemento MAIS saliente
                                    // da folha — o maior texto dela, com
                                    // espaçamento entre os dígitos. O
                                    // "usado em" vai numa linha pequena
                                    // abaixo, para não competir com ele.
                                    Text(
                                      _codigoRetirada!,
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineMedium
                                          ?.copyWith(
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                            letterSpacing: 4,
                                          ),
                                    ),
                                    if (_codigoRetiradaUsadoEm != null)
                                      Text(
                                        'Usado em ${_fmt(_codigoRetiradaUsadoEm)}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                      ),
                                  ],
                                ),
                              ),
                              IconButton(
                                onPressed: _copiarCodigoRetirada,
                                icon: const Icon(Icons.copy_rounded),
                                tooltip: 'Copiar código',
                              ),
                            ],
                          ),
                        ),
                      ),

                    // Gradiente de meta (item 9): o progresso em 3 passos
                    // (recebida → avisada → entregue) logo abaixo do
                    // código de retirada. Cancelada não tem progresso.
                    if (pkg.status != 'cancelado') ...[
                      const SizedBox(height: 16),
                      _ProgressSteps(
                        notified: pkg.lastNotifiedAt != null,
                        delivered: isEntregue,
                      ),
                    ],

                    // Item 8 (1.0.31+32): a caixa de contestação ficava
                    // DENTRO da expansão "Dados da entrega" (fechada por
                    // padrão) — depois de contestar, nada na folha
                    // mostrava o estado e parecia que tinha sumido. Agora
                    // fica no nível da folha, visível ao abrir, até a
                    // contestação ser resolvida.
                    if (isEntregue && _contestadaEm != null) ...[
                      const SizedBox(height: 16),
                      _HighlightBox(
                        icon: Icons.report_problem_outlined,
                        color: Theme.of(context).colorScheme.error,
                        text: 'Contestada em ${_fmt(_contestadaEm)}'
                            '${(_contestacaoMotivo ?? '').isNotEmpty ? ' — $_contestacaoMotivo' : ''}',
                      ),
                    ],

                    const SizedBox(height: 16),
                    // Logística atrás de expansão, fechada por padrão.
                    _DetailsExpansion(
                      title: 'Detalhes da encomenda',
                      icon: Icons.inventory_2_outlined,
                      children: [
                        _InfoRow(
                            label: 'Código', value: pkg.packageCode ?? '—'),
                        _InfoRow(
                          label: 'Transportadora',
                          value: pkg.deliveryTypeName.isEmpty
                              ? '—'
                              : pkg.deliveryTypeName,
                        ),
                        if (pkg.customDeliveryType != null &&
                            pkg.customDeliveryType!.isNotEmpty)
                          _InfoRow(
                              label: 'Outra transportadora',
                              value: pkg.customDeliveryType!),
                        _InfoRow(
                          label: 'Recebido na portaria',
                          value: _fmt(pkg.receivedAt),
                        ),
                        // Item 11 (1.0.30+31): quem cadastrou a
                        // encomenda — registrado desde 21/12/2026
                        // (registrado_por_nome); nulo em registros
                        // antigos.
                        // Item 4 (1.0.32+33): linhas antigas carregam
                        // o e-mail sintetizado do Auth
                        // (u<cod>@c<cond>.pacoti.app) em vez do nome
                        // — a linha some até a limpeza dos dados
                        // (ver REPORT.md) em vez de exibir o código.
                        if (pkg.registradoPorNome != null &&
                            pkg.registradoPorNome!.isNotEmpty &&
                            !pkg.registradoPorNome!.contains('@pacoti.app'))
                          _InfoRow(
                            label: 'Registrado por',
                            value: pkg.registradoPorNome!,
                          ),
                        if (pkg.lastNotifiedAt != null)
                          _InfoRow(
                            label: 'Última notificação (WhatsApp)',
                            value: _fmt(pkg.lastNotifiedAt),
                          ),
                      ],
                    ),

                    if (isEntregue) ...[
                      const SizedBox(height: 8),
                      _DetailsExpansion(
                        title: 'Dados da entrega',
                        icon: Icons.check_circle_outline,
                        children: [
                          _InfoRow(
                            label: 'Entregue em',
                            value: _fmt(pkg.deliveredAt),
                          ),
                          _InfoRow(
                            label: 'Quem recebeu',
                            value: pkg.retiranteNome ??
                                pkg.resident?.fullName ??
                                '—',
                          ),
                          if (pkg.retiranteDocumento != null &&
                              pkg.retiranteDocumento!.isNotEmpty)
                            _InfoRow(
                                label: 'Documento',
                                value: pkg.retiranteDocumento!),
                          _InfoRow(
                            label: 'Vínculo',
                            value: _retiranteTipoLabel(pkg.retiranteTipo),
                          ),
                          if (pkg.retiranteAutorizadoPor != null &&
                              pkg.retiranteAutorizadoPor!.isNotEmpty)
                            _InfoRow(
                                label: 'Autorizado por',
                                value: pkg.retiranteAutorizadoPor!),
                          // Item 4: mesmo guarda do "Registrado por"
                          // — entregue_por antigo pode trazer o
                          // e-mail sintetizado (u<cod>@c<cond>
                          // .pacoti.app) quando o perfil não carregou
                          // na entrega; a linha some até a limpeza.
                          if (pkg.entreguePor != null &&
                              pkg.entreguePor!.isNotEmpty &&
                              !pkg.entreguePor!.contains('@pacoti.app'))
                            _InfoRow(
                                label: 'Porteiro que entregou',
                                value: pkg.entreguePor!),
                          _InfoRow(
                            label: 'Validação',
                            value: proof.metodoLabel,
                          ),
                          _InfoRow(
                            label: 'Status de confirmação',
                            // Item 8: usa a contestação efetiva (local
                            // ou do banco) — o proof vem do snapshot e
                            // ficaria desatualizado enquanto a folha
                            // fica aberta após contestar.
                            value: _contestadaEm != null
                                ? 'Contestada pelo morador'
                                : proof.statusLabel,
                          ),
                          if (pkg.observacaoEntrega != null &&
                              pkg.observacaoEntrega!.isNotEmpty)
                            _InfoRow(
                                label: 'Observação',
                                value: pkg.observacaoEntrega!),

                          // Comprovantes (links/URLs)
                          if (pkg.assinaturaUrl != null ||
                              pkg.fotoEntregaUrl != null) ...[
                            const SizedBox(height: 12),
                            Text(
                              'Comprovantes',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                if (pkg.assinaturaUrl != null)
                                  Expanded(
                                    child: _ProofThumb(
                                      url: pkg.assinaturaUrl!,
                                      label: 'Assinatura',
                                      icon: Icons.draw_outlined,
                                    ),
                                  ),
                                if (pkg.assinaturaUrl != null &&
                                    pkg.fotoEntregaUrl != null)
                                  const SizedBox(width: 8),
                                if (pkg.fotoEntregaUrl != null)
                                  Expanded(
                                    child: _ProofThumb(
                                      url: pkg.fotoEntregaUrl!,
                                      label: 'Foto',
                                      icon: Icons.photo_camera_outlined,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),

                      // Ações de confirmação ficam FORA da expansão:
                      // são urgentes (janela de 24h).
                      // Item 12 (1.0.30+31): antes, os botões só
                      // apareciam com confirmacao_pendente == true —
                      // e o copyWith descartava o campo na atualização
                      // otimista, então a folha recém-entregue não
                      // mostrava nada ("não acontece nada"). Agora a
                      // condição é só "entregue e não contestada".
                      if (_contestadaEm == null) ...[
                        const SizedBox(height: 16),
                        _HighlightBox(
                          icon: Icons.hourglass_bottom_rounded,
                          color: Theme.of(context).brightness ==
                                  Brightness.dark
                              ? AppColors.darkPending
                              : AppColors.pending,
                          text: pkg.confirmacaoPendente
                              ? 'Aguardando confirmação do morador (janela de 24h). '
                                  'Avise no WhatsApp se o morador disser que não recebeu.'
                              : 'Entrega confirmada. Se o morador disser que não recebeu, conteste aqui para registrar.',
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => _confirmarRecebimento(context),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Theme.of(context)
                                      .colorScheme
                                      .onSurface,
                                  side: BorderSide(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface),
                                  minimumSize: const Size(0, 48),
                                ),
                                icon: const Icon(
                                    Icons.check_circle_outline_rounded),
                                label: const Text('Morador confirmou'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => _contestar(context),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Theme.of(context)
                                      .colorScheme
                                      .error,
                                  side: BorderSide(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .error),
                                  minimumSize: const Size(0, 48),
                                ),
                                icon: const Icon(Icons.report_problem_outlined),
                                label: const Text('Contestar'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ] else ...[
                      const SizedBox(height: 16),
                      _HighlightBox(
                        icon: Icons.info_outline,
                        color: Theme.of(context).brightness ==
                                Brightness.dark
                            ? AppColors.darkPending
                            : AppColors.pending,
                        text:
                            'Encomenda ainda na portaria. Para registrar a entrega, use o botão "Entregar" no card.',
                      ),
                    ],

                    // Conectividade uniforme (item 13): a linha do tempo
                    // da entrega — eventos ligados por uma linha, não
                    // itens soltos. O passo futuro fica apagado.
                    const SizedBox(height: 16),
                    _SectionTitle(
                        icon: Icons.history_rounded, title: 'Histórico'),
                    _Timeline(events: [
                      _TimelineEvent(
                        title: 'Recebida na portaria',
                        date: _fmt(pkg.receivedAt),
                        done: true,
                      ),
                      _TimelineEvent(
                        title: 'Avisada no WhatsApp',
                        date: pkg.lastNotifiedAt != null
                            ? _fmt(pkg.lastNotifiedAt)
                            : 'Ainda não avisada',
                        done: pkg.lastNotifiedAt != null,
                      ),
                      _TimelineEvent(
                        title: 'Entregue',
                        date: pkg.deliveredAt != null
                            ? _fmt(pkg.deliveredAt)
                            : 'Aguardando retirada',
                        done: isEntregue,
                      ),
                    ]),

                    const SizedBox(height: 16),

                    // Recibo em PDF (compartilhável)
                    if (pkg.status == 'entregue')
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: OutlinedButton.icon(
                          onPressed: _shareReceipt,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Theme.of(context)
                                .colorScheme
                                .onSurface,
                            side: BorderSide(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurface),
                            minimumSize: const Size(double.infinity, 48),
                          ),
                          icon: const Icon(Icons.picture_as_pdf_outlined),
                          label: const Text('Compartilhar recibo em PDF'),
                        ),
                      ),

                    // LGPD
                    _LgpdBox(),
                  ],
                ),
              ),
              // Fitts (item 2): a ação principal ("Entregar") fica
              // fixa embaixo, na zona do polegar — antes só existia
              // no card, e a folha mandava voltar para lá. Ao
              // confirmar, a folha fecha e o Rastreio atualiza.
              if (pkg.status == 'recebido') ...[
                const Divider(height: 1),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    child: FilledButton.icon(
                      onPressed: () async {
                        final ok = await DeliverySheet.show(context, pkg);
                        if (ok == true && mounted) {
                          Navigator.of(context).pop();
                          widget.onChanged?.call();
                        }
                      },
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: const Text('Entregar'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.azul,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(double.infinity, 48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Future<void> _copiarCodigoRetirada() async {
    final codigo = _codigoRetirada;
    if (codigo == null || codigo.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: codigo));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Código de retirada copiado')),
    );
  }

  Future<void> _shareReceipt() async {
    try {
      final bytes = await ReceiptPdf.build(pkg);
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'pacoti-recibo-${pkg.packageCode ?? pkg.id}.pdf',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erro ao gerar PDF: $e')),
      );
    }
  }

  String _retiranteTipoLabel(String? tipo) {
    switch (tipo) {
      case 'morador':
        return 'Próprio morador';
      case 'autorizado':
        return 'Pessoa autorizada';
      case 'outro':
        return 'Outra pessoa';
      case 'funcionario':
        return 'Funcionário da portaria';
      default:
        return '—';
    }
  }

  Future<void> _confirmarRecebimento(BuildContext context) async {
    try {
      await DeliveryService().confirmReceipt(pkg.id);
      if (!context.mounted) return;
      Navigator.of(context).pop();
      widget.onChanged?.call();
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erro: $e')),
      );
    }
  }

  Future<void> _contestar(BuildContext context) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Morador contestou'),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Motivo (ex.: não recebi, nome errado...)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Registrar contestação'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final motivo = ctrl.text.trim();
    try {
      await DeliveryService().contestDelivery(pkg.id, motivo);
      if (!context.mounted) return;
      // Item 8 (1.0.31+32): a folha NÃO fecha — antes ela fechava e
      // o reload mostrava o card entregue sem nenhum sinal da
      // contestação (a caixa vivia dentro de uma expansão fechada),
      // então parecia que tinha sumido. Agora a folha fica aberta, o
      // estado local acende a caixa vermelha na hora e o Rastreio
      // recarrega por trás com o flag do banco.
      setState(() {
        _contestadaEmLocal = DateTime.now();
        _contestacaoMotivoLocal = motivo;
      });
      widget.onChanged?.call();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Contestação registrada')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erro: $e')),
      );
    }
  }
}

/// Expansão do disclosure progressivo (item 5): título sempre
/// visível, conteúdo fechado por padrão. Sem borda e sem padding
/// extra, para alinhar com as seções fixas da folha.
class _DetailsExpansion extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<Widget> children;

  const _DetailsExpansion({
    required this.title,
    required this.icon,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return ExpansionTile(
      leading: Icon(icon,
          size: 18, color: Theme.of(context).colorScheme.onSurface),
      title: Text(
        title.toUpperCase(),
        style: Theme.of(context).textTheme.titleSmall,
      ),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 8),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      shape: const Border(),
      collapsedShape: const Border(),
      children: children,
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final IconData icon;
  final String title;
  const _SectionTitle({required this.icon, required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon,
              size: 18, color: Theme.of(context).colorScheme.onSurface),
          const SizedBox(width: 6),
          Text(
            title.toUpperCase(),
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurfaceVariant,
                  ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HighlightBox extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;
  const _HighlightBox({
    required this.icon,
    required this.color,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProofThumb extends StatelessWidget {
  final String url;
  final String label;
  final IconData icon;
  const _ProofThumb({
    required this.url,
    required this.label,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => _openFull(context),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: 90,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.outlineVariant,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
              color: Theme.of(context).colorScheme.outline),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon,
                size: 28,
                color: Theme.of(context).colorScheme.onSurface),
            const SizedBox(height: 4),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }

  void _openFull(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => Dialog(
        child: InteractiveViewer(
          child: Image.network(
            url,
            errorBuilder: (_, __, ___) => const Padding(
              padding: EdgeInsets.all(24),
              child: Text('Imagem não disponível'),
            ),
          ),
        ),
      ),
    );
  }
}

class _LgpdBox extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.outlineVariant,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.privacy_tip_outlined,
              size: 16,
              color: Theme.of(context).colorScheme.onSurface),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Registro tratado conforme a LGPD (Lei 13.709/2018). '
              'Os dados de entrega (nome, documento, assinatura e foto) são '
              'mantidos com segurança e acessados apenas para fins de registro, '
              'controle e segurança da operação.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

/// Gradiente de meta (item 9): o progresso da encomenda em 3 passos
/// — recebida → avisada → entregue — em vez de só um selo de status.
/// O passo atual em destaque, os próximos apagados; entregue = 3/3.
/// O mesmo widget existe em package_card.dart (sem arquivo
/// compartilhado novo: os dois arquivos são do mesmo worker).
class _ProgressSteps extends StatelessWidget {
  final bool notified;
  final bool delivered;

  const _ProgressSteps({required this.notified, required this.delivered});

  /// Passo atual (0 recebida, 1 avisada, 2 entregue); -1 = tudo feito.
  int get _current => delivered ? -1 : (notified ? 2 : 1);

  bool _done(int i) => _current == -1 || i < _current;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    const labels = ['Recebida', 'Avisada', 'Entregue'];
    final current = _current;

    Widget dot(int i) {
      final done = _done(i);
      final isCurrent = i == current;
      return Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color:
              done ? AppColors.azul : colorScheme.surfaceContainerHighest,
          border:
              isCurrent ? Border.all(color: AppColors.azul, width: 2) : null,
        ),
        child: Center(
          child: done
              ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
              : Text(
                  '${i + 1}',
                  style: textTheme.labelMedium?.copyWith(
                    color: isCurrent
                        ? AppColors.azul
                        : colorScheme.onSurfaceVariant,
                    fontWeight:
                        isCurrent ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
        ),
      );
    }

    Widget line(int i) {
      // O trecho antes do passo i: azul quando o passo anterior já
      // foi feito (ou tudo feito).
      final filled = current == -1 || i <= current;
      return Expanded(
        child: Container(
          height: 2,
          color: filled ? AppColors.azul : colorScheme.outlineVariant,
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [dot(0), line(1), dot(1), line(2), dot(2)],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            for (var i = 0; i < 3; i++)
              Expanded(
                child: Text(
                  labels[i],
                  textAlign: TextAlign.center,
                  style: textTheme.labelSmall?.copyWith(
                    color: _done(i) || i == current
                        ? colorScheme.onSurface
                        : colorScheme.onSurfaceVariant,
                    fontWeight:
                        i == current ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _TimelineEvent {
  final String title;
  final String date;
  final bool done;

  const _TimelineEvent({
    required this.title,
    required this.date,
    required this.done,
  });
}

/// Conectividade uniforme (item 13): eventos da entrega ligados
/// visualmente por uma linha vertical, não itens soltos. O evento
/// futuro fica apagado (ponto vazado + texto secundário).
class _Timeline extends StatelessWidget {
  final List<_TimelineEvent> events;

  const _Timeline({required this.events});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      children: [
        for (var i = 0; i < events.length; i++)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 20,
                child: Column(
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: events[i].done
                            ? AppColors.azul
                            : colorScheme.surface,
                        border: Border.all(
                          color: events[i].done
                              ? AppColors.azul
                              : colorScheme.outline,
                          width: 2,
                        ),
                      ),
                    ),
                    if (i < events.length - 1)
                      Container(
                        width: 2,
                        height: 32,
                        color: colorScheme.outlineVariant,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        events[i].title,
                        style: textTheme.bodyMedium?.copyWith(
                          color: events[i].done
                              ? colorScheme.onSurface
                              : colorScheme.onSurfaceVariant,
                          fontWeight: events[i].done
                              ? FontWeight.w600
                              : FontWeight.normal,
                        ),
                      ),
                      Text(
                        events[i].date,
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontFeatures: const [
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

