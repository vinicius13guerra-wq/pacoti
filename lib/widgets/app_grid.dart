import 'package:flutter/material.dart';

/// Grid de 8 colunas (Reel: "grid de 12 colunas" adaptado para o
/// celular — 8 colunas). Margem lateral 16 e gutter 8: os mesmos
/// números que o app já usava (padding 16 nas telas, gaps de 8–12
/// entre botões). Cada botão ocupa um número inteiro de colunas e
/// a soma dos spans de uma fileira é 8.
///
/// Uso:
/// ```dart
/// GridRow(
///   spans: [
///     GridSpan(span: 4, child: TextField(...)), // metade da fileira
///     GridSpan(span: 4, child: TextField(...)),
///   ],
/// )
/// ```
/// Onde a fileira já era uma grade (hub de Relatórios, 2 por linha),
/// o GridView foi mantido e só o gutter passou a ser [AppGrid.gutter]
/// — cada célula já é span 4 de 8.
class AppGrid {
  static const int columns = 8;

  /// Margem lateral das telas (o padding 16 que o app já usava).
  static const double margin = 16.0;

  /// Espaço entre colunas (e entre botões de uma fileira).
  static const double gutter = 8.0;

  /// Largura de uma coluna dentro de [availableWidth].
  static double columnWidth(double availableWidth) =>
      (availableWidth - (columns - 1) * gutter) / columns;

  /// Largura de [span] colunas, incluindo os gutters internos.
  static double spanWidth(double availableWidth, int span) =>
      span * columnWidth(availableWidth) + (span - 1) * gutter;
}

/// Um item do grid: ocupa [span] colunas (1–8). Só funciona dentro
/// de [GridRow] — é só o dado (span + filho), o tamanho é calculado
/// pela fileira.
class GridSpan {
  final int span;
  final Widget child;

  const GridSpan({required this.span, required this.child})
      : assert(span >= 1 && span <= AppGrid.columns);
}

/// Fileira do grid: os [GridSpan]s somam 8 colunas. Precisa de
/// largura limitada — direto numa Column/ListView, nunca dentro de
/// outra Row (lá a largura é ilimitada e o cálculo não fecha).
class GridRow extends StatelessWidget {
  final List<GridSpan> spans;

  const GridRow({super.key, required this.spans});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final total = constraints.maxWidth;
        final children = <Widget>[];
        for (var i = 0; i < spans.length; i++) {
          if (i > 0) children.add(const SizedBox(width: AppGrid.gutter));
          children.add(SizedBox(
            width: AppGrid.spanWidth(total, spans[i].span),
            child: spans[i].child,
          ));
        }
        return Row(children: children);
      },
    );
  }
}
