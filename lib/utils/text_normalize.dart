/// Normalização de texto (item 10 / Postel): aceita entrada
/// "suja" (acentos, maiúsculas, espaços, traços) e devolve uma
/// forma canônica. Sem dependência nova: os acentos saem por mapa
/// manual, não por pacote de diacríticos.
///
/// API fixa — outros workers importam estes nomes, não mudar:
/// - [digitsOnly]: só dígitos.
/// - [noAccents]: sem acentos, minúsculo, sem espaços nas pontas.
/// - [pickupCode]: código de retirada = só dígitos.
/// - [normalizeWhatsapp], [isValidWhatsapp], [validateWhatsapp],
///   [formatWhatsapp], [waMeUrl]: telefone brasileiro (item 3,
///   1.0.32+33) — forma canônica com 55, máscara e link wa.me.
class TextNormalize {
  static String digitsOnly(String input) =>
      input.replaceAll(RegExp(r'[^0-9]'), '');

  /// Telefone brasileiro (WhatsApp) — forma canônica: só dígitos,
  /// com o código do país 55 (13 dígitos no celular, 12 no fixo).
  /// Aceita colagem com ou sem 55: "+55 (31) 99999-9999",
  /// "55 31 99999-9999", "31 99999-9999", "(31) 99999-9999".
  ///
  /// Desambiguação por tamanho (não por prefixo): o `startsWith('55')`
  /// antigo tratava DDD 55 (Santa Maria/RS) como código do país —
  /// "55 99999-9999" virava +55999999999 (DDD 99, número errado).
  /// 12/13 dígitos começando com 55 já são internacionais; 10/11
  /// são nacionais e ganham o 55; 8/9 (sem DDD) voltam como estão
  /// para a validação recusar — não dá para inventar o DDD.
  static String normalizeWhatsapp(String input) {
    final digits = digitsOnly(input);
    if (digits.isEmpty) return '';
    if ((digits.length == 12 || digits.length == 13) &&
        digits.startsWith('55')) {
      return digits;
    }
    if (digits.length == 10 || digits.length == 11) {
      return '55$digits';
    }
    return digits;
  }

  /// true quando [digits] (forma canônica) é um número brasileiro
  /// válido: 55 + DDD (2) + 8 ou 9 dígitos.
  static bool isValidWhatsapp(String digits) =>
      digits.length == 12 || digits.length == 13;

  /// Mensagem de validação para o campo de WhatsApp (null = válido;
  /// vazio = opcional, válido).
  static String? validateWhatsapp(String? value) {
    final digits = normalizeWhatsapp(value ?? '');
    if (digits.isEmpty) return null;
    if (!isValidWhatsapp(digits)) {
      return 'Informe o número com DDD — ex.: (31) 99999-9999';
    }
    return null;
  }

  /// Máscara de exibição "(31) 99999-9999": ignora o 55 inicial
  /// quando presente, para o campo continuar curto. Usada na
  /// digitação e na exibição do número gravado.
  static String formatWhatsapp(String input) {
    var digits = digitsOnly(input);
    if ((digits.length == 12 || digits.length == 13) &&
        digits.startsWith('55')) {
      digits = digits.substring(2);
    }
    if (digits.isEmpty) return '';
    if (digits.length <= 2) return '($digits';
    if (digits.length <= 6) {
      return '(${digits.substring(0, 2)}) ${digits.substring(2)}';
    }
    // Fixo (DDD + 8 dígitos): "(31) 3333-4444" — o corte 5+4 do
    // celular daria "(31) 33334-444".
    if (digits.length == 10) {
      return '(${digits.substring(0, 2)}) ${digits.substring(2, 6)}-${digits.substring(6)}';
    }
    return '(${digits.substring(0, 2)}) ${digits.substring(2, 7)}-${digits.substring(7)}';
  }

  /// Link wa.me no formato internacional correto: só dígitos, SEM
  /// o '+' — o formato documentado é https://wa.me/<número>, e o
  /// '+' na URL quebrava o destino em alguns aparelhos.
  static String waMeUrl(String normalizedDigits, String message) =>
      'https://wa.me/$normalizedDigits?text=${Uri.encodeComponent(message)}';

  static const Map<String, String> _accents = {
    'á': 'a',
    'à': 'a',
    'â': 'a',
    'ã': 'a',
    'ä': 'a',
    'Á': 'a',
    'À': 'a',
    'Â': 'a',
    'Ã': 'a',
    'Ä': 'a',
    'é': 'e',
    'è': 'e',
    'ê': 'e',
    'ë': 'e',
    'É': 'e',
    'È': 'e',
    'Ê': 'e',
    'Ë': 'e',
    'í': 'i',
    'ì': 'i',
    'î': 'i',
    'ï': 'i',
    'Í': 'i',
    'Ì': 'i',
    'Î': 'i',
    'Ï': 'i',
    'ó': 'o',
    'ò': 'o',
    'ô': 'o',
    'õ': 'o',
    'ö': 'o',
    'Ó': 'o',
    'Ò': 'o',
    'Ô': 'o',
    'Õ': 'o',
    'Ö': 'o',
    'ú': 'u',
    'ù': 'u',
    'û': 'u',
    'ü': 'u',
    'Ú': 'u',
    'Ù': 'u',
    'Û': 'u',
    'Ü': 'u',
    'ç': 'c',
    'Ç': 'c',
    'ñ': 'n',
    'Ñ': 'n',
  };

  static String noAccents(String input) {
    final buffer = StringBuffer();
    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      buffer.write(_accents[ch] ?? ch);
    }
    return buffer.toString().toLowerCase().trim();
  }

  static String pickupCode(String input) => digitsOnly(input);
}

