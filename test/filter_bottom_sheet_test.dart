import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:icons_d2/vadivam.dart';

import 'package:pacoti/models/package_filters.dart';
import 'package:pacoti/widgets/filter_bottom_sheet.dart';

void main() {
  // Adendo (1.0.40+41): todos os prefixIcons do filtro medem 16 e
  // cada um é envolvido num Center, com o slot do prefixIcon fixado
  // em 36×36. O teste da 1.0.39+40 media a CAIXA do VadivamIcon
  // (tester.getSize) e afirmava 16×16 — ele FALHARIA se rodado: a
  // caixa retorna 36×36, porque o slot prefixIcon envolve o ícone
  // num ConstrainedBox com o mínimo das constraints e o
  // RenderConstrainedBox prende o SizedBox de 16 PARA CIMA. Este
  // teste mede o GLIFO (o SvgPicture interno de cada VadivamIcon)
  // e afirma 16×16, e trava a estrutura que garante isso: o Center
  // entre o slot e o ícone, que absorve o mínimo do slot.
  // Troca de ícones do adendo (escolhas do Vinicius, 02/01 12:55):
  // Apto door-open -> house, Tipo truck -> package, Datas calendar
  // -> calendar-days, Limpar list-x -> funnel-x (agora size 16,
  // era 15). Nome (user-search) e Bloco (building) já eram esses.
  // Falha antes do adendo (sem Center: glifo a 36dp; ícones antigos)
  // e passa depois.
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
      VadivamIcons.house,
      VadivamIcons.package,
      VadivamIcons.calendarDays,
    };
    final prefixIcons = tester
        .widgetList<VadivamIcon>(find.byType(VadivamIcon))
        .where((w) => filterIcons.contains(w.icon))
        .toList();
    expect(prefixIcons, hasLength(10));
    for (final icon in prefixIcons) {
      expect(icon.size, 16);
    }
    // O GLIFO, não a caixa: o SvgPicture interno de cada ícone
    // mede 16×16 na tela.
    for (final icon in prefixIcons) {
      final glyph = find.descendant(
        of: find.byWidget(icon),
        matching: find.byType(SvgPicture),
      );
      expect(glyph, findsOneWidget);
      expect(tester.getSize(glyph), const Size(16, 16));
    }

    // O botão Limpar agora é funnel-x em 16 (era list-x em 15).
    final clearAll = tester
        .widgetList<VadivamIcon>(find.byType(VadivamIcon))
        .where((w) => w.icon == VadivamIcons.funnelX)
        .toList();
    expect(clearAll, hasLength(1));
    expect(clearAll.single.size, 16);
    expect(
      tester
          .widgetList<VadivamIcon>(find.byType(VadivamIcon))
          .where((w) => w.icon == VadivamIcons.listX),
      isEmpty,
    );

    // Cada prefixIcon é um Center que envolve o VadivamIcon — o
    // Center é o que impede o slot de prender o glifo em 36dp.
    // O slot do prefixIcon é 36×36 em todos os campos de texto...
    const slot = BoxConstraints(minWidth: 36, minHeight: 36);
    expect(find.byType(TextField), findsNWidgets(4));
    for (final field in tester.widgetList<TextField>(find.byType(TextField))) {
      final decoration = field.decoration!;
      expect(decoration.prefixIconConstraints, slot);
      expect(decoration.prefixIcon, isA<Center>());
      final icon = (decoration.prefixIcon as Center).child as VadivamIcon;
      expect(filterIcons, contains(icon.icon));
      expect(icon.size, 16);
    }
    // ...e em todos os campos de data (o TextField interno também
    // usa um InputDecorator, então são 4 + 6 = 10 no total).
    expect(find.byType(InputDecorator), findsNWidgets(10));
    for (final decorator in tester
        .widgetList<InputDecorator>(find.byType(InputDecorator))) {
      final decoration = decorator.decoration;
      expect(decoration.prefixIconConstraints, slot);
      expect(decoration.prefixIcon, isA<Center>());
      final icon = (decoration.prefixIcon as Center).child as VadivamIcon;
      expect(filterIcons, contains(icon.icon));
      expect(icon.size, 16);
    }
    // Os 6 campos de data (De/Até × recebimento/entrega/aviso)
    // usam calendar-days.
    final dateDecorators = tester
        .widgetList<InputDecorator>(find.byType(InputDecorator))
        .where((d) =>
            d.decoration.labelText == 'De' ||
            d.decoration.labelText == 'Até')
        .toList();
    expect(dateDecorators, hasLength(6));
    for (final decorator in dateDecorators) {
      final icon =
          (decorator.decoration.prefixIcon as Center).child as VadivamIcon;
      expect(icon.icon, VadivamIcons.calendarDays);
    }
  });
}
