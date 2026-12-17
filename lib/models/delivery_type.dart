import 'package:flutter/material.dart';

class DeliveryType {
  final String id;
  final String name;
  final String iconEmoji;
  final Color color;
  final bool isCustom;

  const DeliveryType({
    required this.id,
    required this.name,
    required this.iconEmoji,
    required this.color,
    this.isCustom = false,
  });

  static const List<DeliveryType> defaults = [
    DeliveryType(
      id: 'correios',
      name: 'Correios',
      iconEmoji: '\u{1F4EE}',
      color: Color(0xFFE53935),
    ),
    DeliveryType(
      id: 'mercado_livre',
      name: 'Mercado Livre',
      iconEmoji: '\u{1F7E1}',
      color: Color(0xFFFFEB3B),
    ),
    DeliveryType(
      id: 'shopee',
      name: 'Shopee',
      iconEmoji: '\u{1F6CD}\u{FE0F}',
      color: Color(0xFFEE4D2D),
    ),
    DeliveryType(
      id: 'amazon',
      name: 'Amazon',
      iconEmoji: '\u{1F4E6}',
      color: Color(0xFFFF9900),
    ),
    DeliveryType(
      id: 'shein',
      name: 'Shein',
      iconEmoji: '\u{1F457}',
      color: Color(0xFF000000),
    ),
    DeliveryType(
      id: 'outros',
      name: 'Outros',
      iconEmoji: '\u{1F4EC}',
      color: Color(0xFF757575),
      isCustom: true,
    ),
  ];

  static const DeliveryType custom = DeliveryType(
    id: 'custom',
    name: 'Personalizado',
    iconEmoji: '\u{270F}\u{FE0F}',
    color: Color(0xFF757575),
    isCustom: true,
  );
}
