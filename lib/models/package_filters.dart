/// Filtros avançados da tela de Rastreio (F6): os dez campos da
/// folha de filtros, antes um `Map<String, dynamic>` com chaves
/// string que três lugares tinham que soletrar igual — um erro de
/// digitação em qualquer um descartava o filtro em silêncio.
///
/// O objeto é imutável: a folha edita uma cópia (controladores
/// locais) e devolve um novo [PackageFilters] no aplicar; limpar
/// é devolver `const PackageFilters()` — filtros vazios SÃO o
/// estado sem filtro, não há segunda representação.
///
/// Status e aviso NÃO são campos aqui: são chips da tela
/// (`_statusFilter` / `_notifyFilter` no Rastreio) e viajam como
/// parâmetros próprios do `getPackages`, não como filtro avançado.
class PackageFilters {
  /// Nome do morador (busca por texto — é o `searchQuery` do
  /// `getPackages`). Texto vazio vira null na folha.
  final String? residentName;

  /// Bloco do morador (filtro no cliente: atravessa o join).
  final String? block;

  /// Apartamento do morador (filtro no cliente: atravessa o join).
  final String? apartment;

  /// Nome do tipo de entrega digitado na folha. Só vale para
  /// exibir/resolver: a consulta usa [deliveryTypeId].
  final String? deliveryType;

  /// UUID do tipo de entrega resolvido a partir de [deliveryType]
  /// (`SupabaseService.getDeliveryTypeId`). Null = tipo não
  /// resolvido ou não filtrado — um nome que não resolve não
  /// filtra nada, como antes.
  final String? deliveryTypeId;

  /// Intervalo de recebimento (data_recebimento): [dateFrom] é o
  /// primeiro dia incluído e [dateTo] o último dia incluído.
  ///
  /// [dateTo] também é o "recebido antes de" da Home:
  /// `HomeScreen._countOldPending` conta pendentes antigas com
  /// `dateTo: cutoff` — o alias é este campo, não um parâmetro
  /// separado.
  final DateTime? dateFrom;
  final DateTime? dateTo;

  /// Intervalo de entrega (data_entrega).
  final DateTime? deliveredDateFrom;
  final DateTime? deliveredDateTo;

  /// Intervalo do aviso por WhatsApp (last_notified_at).
  final DateTime? notifiedDateFrom;
  final DateTime? notifiedDateTo;

  const PackageFilters({
    this.residentName,
    this.block,
    this.apartment,
    this.deliveryType,
    this.deliveryTypeId,
    this.dateFrom,
    this.dateTo,
    this.deliveredDateFrom,
    this.deliveredDateTo,
    this.notifiedDateFrom,
    this.notifiedDateTo,
  });

  /// Nenhum filtro preenchido — é o estado sem filtro (o que o
  /// limpar da folha devolve).
  bool get isEmpty =>
      (residentName?.trim().isEmpty ?? true) &&
      (block?.trim().isEmpty ?? true) &&
      (apartment?.trim().isEmpty ?? true) &&
      (deliveryType?.trim().isEmpty ?? true) &&
      deliveryTypeId == null &&
      dateFrom == null &&
      dateTo == null &&
      deliveredDateFrom == null &&
      deliveredDateTo == null &&
      notifiedDateFrom == null &&
      notifiedDateTo == null;

  bool get isNotEmpty => !isEmpty;

  /// Tem filtro avançado: nome, bloco, apartamento, tipo ou
  /// qualquer data preenchidos. É o ÚNICO cálculo de "filtros
  /// avançados" — antes ele existia duas vezes no Rastreio com
  /// condições diferentes (a decisão do resumo-RPC e o selo
  /// "filtros ativos"): as duas concordavam em todo estado que a
  /// folha consegue produzir (o guarda `map.isNotEmpty` era
  /// redundante — o mapa sempre trazia as dez chaves — e o
  /// `isNotEmpty` sem trim só diferia para texto só com espaços,
  /// que a folha já grava aparado), então as duas usam este
  /// getter. Status e aviso NÃO entram aqui: são chips da tela,
  /// não filtros avançados.
  ///
  /// Vale o tipo já resolvido: [deliveryTypeId] é o id resolvido
  /// a partir do nome, não o nome — um nome que não resolve não
  /// conta como filtro avançado, como antes.
  bool get hasAdvanced =>
      (residentName?.trim().isNotEmpty ?? false) ||
      (block?.trim().isNotEmpty ?? false) ||
      (apartment?.trim().isNotEmpty ?? false) ||
      deliveryTypeId != null ||
      dateFrom != null ||
      dateTo != null ||
      deliveredDateFrom != null ||
      deliveredDateTo != null ||
      notifiedDateFrom != null ||
      notifiedDateTo != null;

  PackageFilters copyWith({
    String? residentName,
    String? block,
    String? apartment,
    String? deliveryType,
    String? deliveryTypeId,
    DateTime? dateFrom,
    DateTime? dateTo,
    DateTime? deliveredDateFrom,
    DateTime? deliveredDateTo,
    DateTime? notifiedDateFrom,
    DateTime? notifiedDateTo,
  }) {
    return PackageFilters(
      residentName: residentName ?? this.residentName,
      block: block ?? this.block,
      apartment: apartment ?? this.apartment,
      deliveryType: deliveryType ?? this.deliveryType,
      deliveryTypeId: deliveryTypeId ?? this.deliveryTypeId,
      dateFrom: dateFrom ?? this.dateFrom,
      dateTo: dateTo ?? this.dateTo,
      deliveredDateFrom: deliveredDateFrom ?? this.deliveredDateFrom,
      deliveredDateTo: deliveredDateTo ?? this.deliveredDateTo,
      notifiedDateFrom: notifiedDateFrom ?? this.notifiedDateFrom,
      notifiedDateTo: notifiedDateTo ?? this.notifiedDateTo,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PackageFilters &&
          residentName == other.residentName &&
          block == other.block &&
          apartment == other.apartment &&
          deliveryType == other.deliveryType &&
          deliveryTypeId == other.deliveryTypeId &&
          dateFrom == other.dateFrom &&
          dateTo == other.dateTo &&
          deliveredDateFrom == other.deliveredDateFrom &&
          deliveredDateTo == other.deliveredDateTo &&
          notifiedDateFrom == other.notifiedDateFrom &&
          notifiedDateTo == other.notifiedDateTo);

  @override
  int get hashCode => Object.hash(
        residentName,
        block,
        apartment,
        deliveryType,
        deliveryTypeId,
        dateFrom,
        dateTo,
        deliveredDateFrom,
        deliveredDateTo,
        notifiedDateFrom,
        notifiedDateTo,
      );
}
