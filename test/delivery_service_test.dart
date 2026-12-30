import 'package:flutter_test/flutter_test.dart';

import 'package:pacoti/services/delivery_service.dart';

void main() {
  test('pickup code has 4 digits', () {
    expect(DeliveryService.generatePickupCode().length, 4);
  });

  test('pickup code is numeric', () {
    final code = DeliveryService.generatePickupCode();
    expect(int.tryParse(code), isNotNull);
  });
}
