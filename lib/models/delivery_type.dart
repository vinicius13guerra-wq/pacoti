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
      iconEmoji: '📮',
      color: Color(0xFFE53935),
    ),
    DeliveryType(
      id: 'mercado_livre',
      name: 'Mercado Livre',
      iconEmoji: '🟡',
      color: Color(0xFFFFEB3B),
    ),
    DeliveryType(
      id: 'shopee',
      name: 'Shopee',
      iconEmoji: '🛍️',
      color: Color(0xFFEE4D2D),
    ),
    DeliveryType(
      id: 'amazon',
      name: 'Amazon',
      iconEmoji: '📦',
      color: Color(0xFFFF9900),
    ),
    DeliveryType(
      id: 'shein',
      name: 'Shein',
      iconEmoji: '👗',
      color: Color(0xFF000000),
    ),
    DeliveryType(
      id: 'outros',
      name: 'Outros',
      iconEmoji: '📬',
      color: Color(0xFF757575),
      isCustom: true,
    ),
  ];

  static const DeliveryType custom = DeliveryType(
    id: 'custom',
    name: 'Personalizado',
    iconEmoji: '✏️',
    color: Color(0xFF757575),
    isCustom: true,
  );
}
