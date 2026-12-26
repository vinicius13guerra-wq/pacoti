import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/package.dart';

/// Gera o recibo de entrega em PDF (para o morador que não tem o app).
class ReceiptPdf {
  static Future<Uint8List> build(Package pkg, {String? publicUrl}) async {
    final doc = pw.Document();
    final fmt = DateFormat('dd/MM/yyyy HH:mm');
    final proof = pkg.deliveryProof;

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('Pacoti',
                    style: pw.TextStyle(
                        fontSize: 24, fontWeight: pw.FontWeight.bold)),
                pw.Text('Comprovante de entrega',
                    style: const pw.TextStyle(fontSize: 12)),
              ],
            ),
            pw.Divider(),
            pw.SizedBox(height: 8),
            _row('Código da encomenda', pkg.packageCode ?? '—'),
            _row('Transportadora', pkg.deliveryTypeName),
            _row('Morador responsável', pkg.resident?.fullName ?? '—'),
            if (pkg.resident != null)
              _row('Endereço',
                  'Bloco ${pkg.resident!.block}, Apto ${pkg.resident!.apartment}'),
            if (pkg.destinatario != null)
              _row('Destinatário no rótulo', pkg.destinatario!),
            _row('Recebido na portaria', fmt.format(pkg.receivedAt.toLocal())),
            pw.SizedBox(height: 12),
            pw.Text('Entrega',
                style:
                    pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 6),
            _row(
                'Entregue em',
                pkg.deliveredAt == null
                    ? '—'
                    : fmt.format(pkg.deliveredAt!.toLocal())),
            _row('Quem recebeu', pkg.retiranteNome ?? '—'),
            if (pkg.retiranteDocumento != null)
              _row('Documento', pkg.retiranteDocumento!),
            _row('Validação', proof.metodoLabel),
            if (pkg.entreguePor != null) _row('Porteiro', pkg.entreguePor!),
            // Item 11 (1.0.30+31): quem cadastrou a encomenda na
            // portaria (nulo em registros antigos).
            if (pkg.registradoPorNome != null)
              _row('Registrado por', pkg.registradoPorNome!),
            _row('Status', proof.statusLabel),
            pw.SizedBox(height: 16),
            pw.Text(
              'Registro tratado conforme a LGPD (Lei 13.709/2018). '
              'Dados mantidos com segurança e acessados apenas para registro, '
              'controle e segurança da operação.',
              style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
            ),
            if (publicUrl != null) ...[
              pw.SizedBox(height: 8),
              pw.Text('Comprovante online: $publicUrl',
                  style: const pw.TextStyle(fontSize: 9)),
            ],
          ],
        ),
      ),
    );
    return doc.save();
  }

  static pw.Widget _row(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 160,
            child: pw.Text(label,
                style:
                    const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
          ),
          pw.Expanded(
            child: pw.Text(value, style: const pw.TextStyle(fontSize: 11)),
          ),
        ],
      ),
    );
  }
}
