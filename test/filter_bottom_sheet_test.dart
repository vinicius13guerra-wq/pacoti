import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:icons_d2/vadivam.dart';

import 'package:pacoti/models/package_filters.dart';
import 'package:pacoti/widgets/filter_bottom_sheet.dart';

void main() {
  // Task 6 (1.0.39+40): todos os prefixIcons do filtro medem 16 e
  // o slot do prefixIcon é fixado em 36×36 — no aparelho os ícones
  // do filtro seguiam gigantes mesmo com size 20 no código.
  // Falha antes da task (size 20, sem prefixIconConstraints) e
  // passa depois (size 16 + constraints 36×36).
  testWidgets('filter prefixIcons render at size 16', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FilterBottomSheet(
            initialFilters: const PackageFilters(),
            onApplyFilters: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();

    // 4 campos de texto + 6 campos de data (3 linhas × De/Até).
    const filterIcons = {
      VadivamIcons.userSearch,
      VadivamIcons.building,
      VadivamIcons.doorOpen,
      VadivamIcons.truck,
      VadivamIcons.calendar,
    };
    final prefixIcons = tester
        .widgetList<VadivamIcon>(find.byType(VadivamIcon))
        .where((w) => filterIcons.contains(w.icon))
        .toList();
    expect(prefixIcons, hasLength(10));
    for (final icon in prefixIcons) {
      expect(icon.size, 16);
    }
    // Tamanho renderizado, não só a propriedade: cada ícone tem
    // que medir 16×16 na tela.
    for (final icon in prefixIcons) {
      expect(tester.getSize(find.byWidget(icon)), const Size(16, 16));
    }

    // Os ícones de limpar ficam como estão: listX 15 no cabeçalho
    // (o × 15 das datas só existe quando o campo tem data).
    final clearAll = tester
        .widgetList<VadivamIcon>(find.byType(VadivamIcon))
        .where((w) => w.icon == VadivamIcons.listX)
        .toList();
    expect(clearAll, hasLength(1));
    expect(clearAll.single.size, 15);

    // O slot do prefixIcon é 36×36 em todos os campos de texto...
    const slot = BoxConstraints(minWidth: 36, minHeight: 36);
    expect(find.byType(TextField), findsNWidgets(4));
    for (final field in tester.widgetList<TextField>(find.byType(TextField))) {
      expect(field.decoration?.prefixIconConstraints, slot);
    }
    // ...e em todos os campos de data (o TextField interno também
    // usa um InputDecorator, então são 4 + 6 = 10 no total).
    expect(find.byType(InputDecorator), findsNWidgets(10));
    for (final decorator in tester
        .widgetList<InputDecorator>(find.byType(InputDecorator))) {
      expect(decorator.decoration.prefixIconConstraints, slot);
    }
  });
}
