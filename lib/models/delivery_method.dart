/// Método de validação da entrega. A conversão string <-> enum
/// acontece só na borda do banco (`retirada_metodo`); em memória
/// o método é sempre este enum — os testes por substring
/// (`contains('pin')`, `startsWith('codigo_')`) não existem mais.
enum DeliveryMethod {
  pin,
  codigoRetirada,
  assinatura,
  foto,
  pinAssinatura,
  codigoAssinatura,
  codigoFotoAssinatura,
  excepcional;

  /// A validação exige o PIN do morador.
  bool get requiresPin => this == pin || this == pinAssinatura;

  /// A validação exige o código de retirada.
  bool get requiresCode =>
      this == codigoRetirada ||
      this == codigoAssinatura ||
      this == codigoFotoAssinatura;

  /// A validação exige a assinatura de quem retira.
  bool get requiresSignature =>
      this == assinatura ||
      this == pinAssinatura ||
      this == codigoAssinatura ||
      this == codigoFotoAssinatura;

  /// O método inclui foto do pacote/pessoa.
  bool get requiresPhoto => this == foto || this == codigoFotoAssinatura;

  /// Rótulo exibido nos detalhes e no recibo — as mesmas strings
  /// do `metodoLabel` antigo. 'foto' não tinha caso no switch
  /// antigo (caía no `default:` e exibia a própria string), por
  /// isso o rótulo preserva a string como era exibida.
  String get label => switch (this) {
        codigoRetirada => 'Código de retirada',
        pin => 'PIN do morador',
        assinatura => 'Assinatura',
        foto => 'foto',
        pinAssinatura => 'PIN + assinatura',
        codigoAssinatura => 'Código de retirada + assinatura',
        codigoFotoAssinatura => 'Código + foto do pacote + assinatura',
        excepcional => 'Retirada excepcional (justificada)',
      };

  /// Valor gravado no banco (`retirada_metodo`).
  String get dbValue => switch (this) {
        pin => 'pin',
        codigoRetirada => 'codigo_retirada',
        assinatura => 'assinatura',
        foto => 'foto',
        pinAssinatura => 'pin_assinatura',
        codigoAssinatura => 'codigo_assinatura',
        codigoFotoAssinatura => 'codigo_foto_assinatura',
        excepcional => 'excepcional',
      };

  /// DB string -> enum, ou null quando não é um método válido.
  static DeliveryMethod? fromDbValue(String? value) => switch (value) {
        'pin' => pin,
        'codigo_retirada' => codigoRetirada,
        'assinatura' => assinatura,
        'foto' => foto,
        'pin_assinatura' => pinAssinatura,
        'codigo_assinatura' => codigoAssinatura,
        'codigo_foto_assinatura' => codigoFotoAssinatura,
        'excepcional' => excepcional,
        _ => null,
      };

  /// Monta o método a partir dos componentes selecionados na
  /// folha de entrega — a mesma prioridade da montagem antiga
  /// por strings: os pares pin+assinatura, código+assinatura e
  /// código+assinatura+foto têm método próprio; fora deles, o
  /// primeiro componente na ordem pin > código > assinatura >
  /// foto vence e os demais são ignorados (como antes). Nada
  /// selecionado devolve null.
  static DeliveryMethod? fromComponents({
    required bool pin,
    required bool codigo,
    required bool assinatura,
    required bool foto,
  }) {
    if (pin && assinatura && !codigo && !foto) {
      return DeliveryMethod.pinAssinatura;
    }
    if (codigo && assinatura && !pin && !foto) {
      return DeliveryMethod.codigoAssinatura;
    }
    if (codigo && assinatura && foto) {
      return DeliveryMethod.codigoFotoAssinatura;
    }
    if (pin) return DeliveryMethod.pin;
    if (codigo) return DeliveryMethod.codigoRetirada;
    if (assinatura) return DeliveryMethod.assinatura;
    if (foto) return DeliveryMethod.foto;
    return null;
  }
}
