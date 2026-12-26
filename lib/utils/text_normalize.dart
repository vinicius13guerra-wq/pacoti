/// Normalização de texto (item 10 / Postel): aceita entrada
/// "suja" (acentos, maiúsculas, espaços, traços) e devolve uma
/// forma canônica. Sem dependência nova: os acentos saem por mapa
/// manual, não por pacote de diacríticos.
///
/// API fixa — outros workers importam estes nomes, não mudar:
/// - [digitsOnly]: só dígitos.
/// - [noAccents]: sem acentos, minúsculo, sem espaços nas pontas.
/// - [pickupCode]: código de retirada = só dígitos.
class TextNormalize {
  static String digitsOnly(String input) =>
      input.replaceAll(RegExp(r'[^0-9]'), '');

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
