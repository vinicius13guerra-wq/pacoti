import 'package:flutter/material.dart';

/// Skeleton estático (item 10): caixa cinza no lugar do conteúdo
/// enquanto carrega. Sem animação/shimmer — sem dependência nova.
/// Caixa compartilhada pelos skeletons da Home e do Rastreio
/// (cada tela mantém o seu layout, que espelha o conteúdo real).
class SkeletonBox extends StatelessWidget {
  final double? width;
  final double height;
  final double radius;

  const SkeletonBox({super.key, this.width, required this.height, this.radius = 8});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}
