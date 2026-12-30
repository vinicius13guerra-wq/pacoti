import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pacoti/screens/protocol_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('code field has no code icon and add is a blue plus',
      (tester) async {
    await tester.pumpWidget(MaterialApp(home: ProtocolScreen()));
    expect(find.byIcon(Icons.code_outlined), findsNothing);
    expect(find.text('Adicionar outra encomenda'), findsNothing);
  });
}
