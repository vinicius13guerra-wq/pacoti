import '../models/package.dart';
import '../models/resident.dart';

/// Construtor único da mensagem de WhatsApp ao morador, usado pelo
/// ResidentNotifier (mensagem real) e pela pré-visualização em
/// WhatsAppSettingsScreen. Antes cada um tinha sua própria cadeia
/// de replaceAll, que precisava concordar à mão.
///
/// O plural é uma tabela explícita de variantes singular → plural,
/// aplicada ao texto final (vale para o modelo padrão e para modelos
/// personalizados escritos no mesmo formato) — não uma cirurgia
/// espalhada no notificador.
class WhatsAppMessage {
  static const defaultTemplate =
      'Olá {nome}, sua encomenda chegou na portaria! Veja sua encomenda e o código de retirada aqui: {link}';

  /// Página do morador (link secreto por morador), no domínio
  /// próprio do Pacoti. O redirecionamento no Cloudflare espera o
  /// token no caminho (pacoti.app/m/<token>) e devolve a página com
  /// ?m=<token> — por isso o link é montado como base/token.
  /// Fonte única da base (antes vivia no ResidentNotifier; o
  /// EvolutionNotifier usa a mesma).
  static const moradorPageBaseUrl = 'https://pacoti.app/m';

  /// Valores de exemplo da pré-visualização em Ajustes.
  static const previewResidentName = 'lucas guerra';
  static const previewPackageCode = 'BR12345';
  static const previewPickupCode = '482913';
  static const previewDeliveryType = 'Correios';
  static const previewMoradorLink = 'https://pacoti.app/m/exemplo-de-token';

  /// Singular -> plural no texto final, nesta ordem.
  static const Map<String, String> pluralVariants = {
    'sua encomenda': 'suas encomendas',
    'Sua encomenda': 'Suas encomendas',
    'chegou na portaria': 'chegaram na portaria',
    'uma encomenda': 'encomendas',
    'Código de retirada': 'Códigos de retirada',
    'o código de retirada': 'os códigos de retirada',
  };

  /// Nome do tipo de entrega para exibição: o nome personalizado
  /// (tipo "Outros") tem prioridade sobre o nome do tipo.
  static String deliveryTypeLabel(Package p) {
    final custom = (p.customDeliveryType ?? '').trim();
    if (custom.isNotEmpty) return custom;
    return p.deliveryTypeName.trim();
  }

  /// Mensagem real: [template] é o modelo salvo em Ajustes (ou o
  /// padrão), [moradorLink] é o link secreto do morador ou null
  /// quando ele ainda não tem token. [pickupCodes] vem na mesma
  /// ordem de [packages] (um código por pacote).
  static String build({
    required String template,
    required Resident resident,
    required List<Package> packages,
    required List<String> pickupCodes,
    String? moradorLink,
  }) {
    // Códigos com o tipo de entrega de cada pacote. Pacote único
    // usa o código puro (o tipo vai no {tipo} do modelo); com
    // vários, cada um vira "ABC123 (Mercado Livre)".
    final codes = packages.map((p) {
      final code = (p.packageCode ?? '').trim().isNotEmpty
          ? p.packageCode!.trim()
          : p.deliveryTypeName;
      final type = deliveryTypeLabel(p);
      if (packages.length == 1 || type.isEmpty) return code;
      return '$code ($type)';
    }).toList();
    // {tipo}: pacote único usa o tipo dele; com vários, o tipo já
    // vai dentro de cada código, então deixa vazio (e os espaços
    // duplos são limpos abaixo) em vez de repetir "Mercado Livre,
    // Shopee (ABC123 (Mercado Livre), ...)".
    final tipo = packages.length == 1
        ? deliveryTypeLabel(packages.first)
        : '';
    return _render(
      template: template,
      residentName: resident.name,
      codes: codes,
      packageCount: packages.length,
      tipo: tipo,
      pickupCodes: pickupCodes,
      link: moradorLink ?? '',
      plural: packages.length > 1,
      discardTemplateWithoutLink: true,
      cleanupDoubleSpaces: true,
    );
  }

  /// Pré-visualização em Ajustes: os mesmos placeholders, com os
  /// valores de exemplo. Não descarta modelo sem {link} nem limpa
  /// espaços duplos — a pré-visualização mostra o modelo como
  /// digitado, com 1 pacote.
  static String preview({required String template}) {
    return _render(
      template: template,
      residentName: previewResidentName,
      codes: const [previewPackageCode],
      packageCount: 1,
      tipo: previewDeliveryType,
      pickupCodes: const [previewPickupCode],
      link: previewMoradorLink,
      plural: false,
      discardTemplateWithoutLink: false,
      cleanupDoubleSpaces: false,
    );
  }

  static String _render({
    required String template,
    required String residentName,
    required List<String> codes,
    required int packageCount,
    required String tipo,
    required List<String> pickupCodes,
    required String link,
    required bool plural,
    required bool discardTemplateWithoutLink,
    required bool cleanupDoubleSpaces,
  }) {
    final messageTemplate = link.isEmpty
        ? template
        : (template.contains('{link}') || !discardTemplateWithoutLink
            ? template
            : defaultTemplate);
    var message = messageTemplate
        .replaceAll('{nome}', residentName)
        .replaceAll('{codigo}', codes.join(', '))
        .replaceAll('{codigos}', codes.join(', '))
        .replaceAll('{quantidade}', packageCount.toString())
        .replaceAll('{tipo}', tipo)
        .replaceAll('{codigo_retirada}', pickupCodes.join(', '))
        .replaceAll('{link}', link);
    if (plural) {
      // Singular -> plural no texto final (vale para o modelo padrão
      // e para modelos personalizados escritos no mesmo formato).
      for (final entry in pluralVariants.entries) {
        message = message.replaceAll(entry.key, entry.value);
      }
    }
    // Garante que o código de retirada sempre vai na mensagem, mesmo
    // que a mensagem salva em Ajustes seja a antiga, sem o
    // placeholder {codigo_retirada} — só quando NÃO há link: com
    // link, o código fica na página, não na mensagem.
    if (link.isEmpty && !messageTemplate.contains('{codigo_retirada}')) {
      message +=
          '\nCódigo${plural ? 's' : ''} de retirada: ${pickupCodes.join(', ')}';
    }
    // Limpa espaços duplos (ex.: "{tipo} vazio" no modelo padrão
    // com vários pacotes).
    if (cleanupDoubleSpaces) {
      message = message.replaceAll(RegExp(r' {2,}'), ' ');
    }
    return message;
  }
}
