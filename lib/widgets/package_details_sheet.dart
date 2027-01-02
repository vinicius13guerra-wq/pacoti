import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:icons_d2/vadivam.dart';
import 'package:printing/printing.dart';

import '../config/app_theme.dart';
import '../models/package.dart';
import '../services/delivery_service.dart';
import '../services/profile_repository.dart';
import '../services/receipt_pdf.dart';
import '../utils/app_datetime.dart';
import '../widgets/delivery_sheet.dart';
import '../widgets/package_progress_steps.dart';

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

  // Nome do porteiro que registrou, resolvido pelo id quando o
  // nome gravado é o e-mail sintetizado (Task 8, 1.0.36+37).
  String? _registradoPorNomeResolvido;

  @override
  void initState() {
    super.initState();
    _carregarCodigoRetirada();
    _resolverRegistradoPor();
  }

  /// Linhas antigas (até 1.0.32+33) gravaram o e-mail sintetizado
  /// em `registrado_por_nome`. Resolve o nome de verdade pelo
  /// `registrado_por` (uid → perfil); sem perfil, fica null e a
  /// linha some — nunca mostra o e-mail.
  Future<void> _resolverRegistradoPor() async {
    final nomeGravado = pkg.registradoPorNome;
    final registrarId = pkg.registradoPor;
    if (nomeGravado == null ||
        nomeGravado.isEmpty ||
        !isSyntheticPacotiEmail(nomeGravado) ||
        registrarId == null ||
        registrarId.isEmpty) {
      return;
    }
    final profile =
        await ProfileRepository().getUserProfileById(registrarId);
    final nome = profile?.displayName.trim();
    if (nome == null || nome.isEmpty || !mounted) return;
    setState(() {
      _registradoPorNomeResolvido = nome;
    });
  }

  /// O que a linha "Registrado por" mostra: o nome gravado, quando
  /// é nome de verdade; o nome resolvido pelo id, quando o gravado
  /// é o e-mail sintetizado; null (linha some) quando não há nome.
  String? get _registradoPorDisplay {
    final nomeGravado = pkg.registradoPorNome;
    if (nomeGravado == null || nomeGravado.isEmpty) return null;
    if (!isSyntheticPacotiEmail(nomeGravado)) return nomeGravado;
    return _registradoPorNomeResolvido;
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

  String _fmt(DateTime? d) => d == null
      ? '—'
      : '${AppDateTime.formatDate(d)} • ${AppDateTime.formatTime(d)}';

  @override
  Widget build(BuildContext context) {
    final proof = pkg.deliveryProof;
    final isEntregue = pkg.status.isDelivered;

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
                        color: pkg.status.color(context)
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        pkg.status.label,
                        style: Theme.of(context)
                            .textTheme
                            .labelMedium
                            ?.copyWith(color: pkg.status.color(context)),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const VadivamIcon(VadivamIcons.x, size: 20),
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
                        icon: VadivamIcon(
                          VadivamIcons.user,
                          size: 15,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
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
                        icon: VadivamIcon(
                          VadivamIcons.truck,
                          size: 13,
                          color: Theme.of(context).brightness ==
                                  Brightness.dark
                              ? AppColors.azulOnDark
                              : AppColors.azul,
                        ),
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
                              VadivamIcon(
                                VadivamIcons.keyRound,
                                size: 15,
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
                                icon: const VadivamIcon(VadivamIcons.copy, size: 20),
                                tooltip: 'Copiar código',
                              ),
                            ],
                          ),
                        ),
                      ),

                    // Gradiente de meta (item 9): o progresso em 3 passos
                    // (recebida → avisada → entregue) logo abaixo do
                    // código de retirada. Cancelada não tem progresso.
                    if (!pkg.status.isCancelled) ...[
                      const SizedBox(height: 16),
                      PackageProgressSteps(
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
                    if (isEntregue && pkg.contestadaEm != null) ...[
                      const SizedBox(height: 16),
                      _HighlightBox(
                        icon: VadivamIcon(
                          VadivamIcons.octagonExclamationPoint,
                          size: 13,
                          color: Theme.of(context).colorScheme.error,
                        ),
                        color: Theme.of(context).colorScheme.error,
                        text: 'Contestada em ${_fmt(pkg.contestadaEm)}'
                            '${(pkg.contestacaoMotivo ?? '').isNotEmpty ? ' — ${pkg.contestacaoMotivo}' : ''}',
                      ),
                    ],

                    const SizedBox(height: 16),
                    // Logística atrás de expansão, fechada por padrão.
                    _DetailsExpansion(
                      title: 'Detalhes da encomenda',
                      icon: VadivamIcon(
                        VadivamIcons.package,
                        size: 15,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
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
                        // Task 8 (1.0.36+37): linhas antigas carregam
                        // o e-mail sintetizado do Auth
                        // (u<cod>@c<cond>.pacoti.app) em vez do nome
                        // — o nome é resolvido pelo registrado_por
                        // (id → perfil) em _resolverRegistradoPor;
                        // sem perfil, a linha some em vez de exibir
                        // o código.
                        if (_registradoPorDisplay != null)
                          _InfoRow(
                            label: 'Registrado por',
                            value: _registradoPorDisplay!,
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
                        icon: VadivamIcon(
                          VadivamIcons.circleCheck,
                          size: 15,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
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
                          // na entrega; a linha some (não há id para
                          // resolver, ao contrário do registrado_por).
                          if (pkg.entreguePor != null &&
                              pkg.entreguePor!.isNotEmpty &&
                              !isSyntheticPacotiEmail(pkg.entreguePor))
                            _InfoRow(
                                label: 'Porteiro que entregou',
                                value: pkg.entreguePor!),
                          _InfoRow(
                            label: 'Validação',
                            value: proof.metodoLabel,
                          ),
                          // Item 3 (1.0.35+36): somente-leitura —
                          // confirmar/contestar é ação do morador na
                          // página dele; o proof já reflete
                          // contestada_em ('Contestada pelo morador').
                          _InfoRow(
                            label: 'Status de confirmação',
                            value: proof.statusLabel,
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
                                      icon: VadivamIcon(
                                        VadivamIcons.penLine,
                                        size: 23,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurface,
                                      ),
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
                                      icon: VadivamIcon(
                                        VadivamIcons.camera,
                                        size: 23,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurface,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),

                    ] else ...[
                      const SizedBox(height: 16),
                      _HighlightBox(
                        icon: VadivamIcon(
                          VadivamIcons.info,
                          size: 13,
                          color: Theme.of(context).brightness ==
                                  Brightness.dark
                              ? AppColors.darkPending
                              : AppColors.pending,
                        ),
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
                        icon: VadivamIcon(
                          VadivamIcons.rotateCcw,
                          size: 15,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                        title: 'Histórico'),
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
                    if (pkg.status.isDelivered)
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
                          icon: const VadivamIcon(VadivamIcons.fileText, size: 20),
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
              if (pkg.status.isPending) ...[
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
                      icon: const VadivamIcon(VadivamIcons.check, size: 15),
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
}

/// Expansão do disclosure progressivo (item 5): título sempre
/// visível, conteúdo fechado por padrão. Sem borda e sem padding
/// extra, para alinhar com as seções fixas da folha.
class _DetailsExpansion extends StatelessWidget {
  final String title;
  final Widget icon;
  final List<Widget> children;

  const _DetailsExpansion({
    required this.title,
    required this.icon,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return ExpansionTile(
      leading: icon,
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
  final Widget icon;
  final String title;
  const _SectionTitle({required this.icon, required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          icon,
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
  final Widget icon;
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
          icon,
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
  final Widget icon;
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
            icon,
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
          VadivamIcon(VadivamIcons.shieldQuestionMark,
              size: 13,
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


