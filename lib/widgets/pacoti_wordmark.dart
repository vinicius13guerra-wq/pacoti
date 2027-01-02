import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Wordmark "pacoti" como texto (1.0.38+39, Task 5): o símbolo v3 +
/// "pacoti" em Roboto bold minúsculo, na fonte do tema. Antes era
/// `logo.svg`, cujo wordmark é um traço geométrico feito à mão (paths)
/// e lia como fonte quadrada. O símbolo NÃO foi redesenhado — só o
/// wordmark virou texto de verdade.
///
/// A proporção vem da logo antiga: o wordmark tinha ~45% da altura do
/// símbolo (cap height ~18 numa logo de 64 de altura). [height] é a
/// altura do símbolo; o texto é proporcional a ela. [color] é marrom
/// no claro e papelão no escuro (o hero do login usa marrom nos dois
/// temas, porque a arte é clara nos dois).
class PacotiWordmark extends StatelessWidget {
  const PacotiWordmark({
    super.key,
    required this.height,
    required this.color,
  });

  /// Altura do símbolo (o texto escala junto).
  final double height;

  /// Cor do texto "pacoti".
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SvgPicture.asset(
          'assets/images/simbolo.svg',
          height: height,
          placeholderBuilder: (_) => SizedBox(
            width: height * 0.78,
            height: height,
          ),
        ),
        SizedBox(width: height * 0.18),
        Text(
          'pacoti',
          style: TextStyle(
            fontFamily: 'Roboto',
            fontSize: height * 0.45,
            fontWeight: FontWeight.bold,
            color: color,
            height: 1.0,
          ),
        ),
      ],
    );
  }
}
