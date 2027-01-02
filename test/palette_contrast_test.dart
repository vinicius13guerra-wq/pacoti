import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:pacoti/config/app_theme.dart';

// Contraste WCAG 2.1 da paleta Marinho & lima (lote 1.0.40+41).
// Teste puro em Dart: calcula a razão a partir das constantes de
// AppColors e trava a regressão "alguém volta o branco sobre lima"
// (branco sobre lima é 1,56:1 — FALHA; por isso onPrimary é marinho).
// Razões de referência (calculadas 02/01, fórmulas WCAG 2.1):
// marfim/marinho 14,09:1 | marinho/lima 10,72:1 | limaTexto/marfim
// 5,40:1 | limaTexto/branco 6,42:1 | marfim/marinhoCard 11,24:1 |
// marinho/limaContainerClaro 13,46:1 | marfim/limaContainerEscuro
// 10,95:1 | lima/limaContainerEscuro 8,33:1.
double _linearize(double c) =>
    c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _luminance(Color color) {
  // Color.r/g/b (double 0..1, Flutter 3.27+) — o código já usa
  // withValues, da mesma versão, então estes getters existem.
  final r = _linearize(color.r);
  final g = _linearize(color.g);
  final b = _linearize(color.b);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

/// Razão de contraste WCAG entre [a] e [b] (1,0 a 21,0).
double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('paleta Marinho & lima — contraste WCAG', () {
    test('onPrimary sobre primary >= 4,5 (texto do botão lima)', () {
      // Marinho sobre lima: 10,72:1. O valor antigo (branco sobre o
      // azul #2879E4) era 4,25:1 — abaixo do mínimo AA.
      expect(_contrast(AppColors.onPrimary, AppColors.primary),
          greaterThanOrEqualTo(4.5));
      expect(AppColors.primary, AppColors.lima);
      expect(AppColors.onPrimary, AppColors.marinho);
    });

    test('texto principal >= 7 nos dois temas (AAA)', () {
      // Marinho sobre marfim e marfim sobre marinho: 14,09:1.
      expect(_contrast(AppColors.marinho, AppColors.marfim),
          greaterThanOrEqualTo(7.0));
    });

    test('limaTexto sobre marfim >= 4,5 (link no claro)', () {
      // 5,40:1. Lima puro sobre marfim é 1,31:1 — nunca usar lima
      // como texto/ícone sobre fundo claro.
      expect(_contrast(AppColors.limaTexto, AppColors.marfim),
          greaterThanOrEqualTo(4.5));
      expect(_contrast(AppColors.lima, AppColors.marfim),
          lessThan(4.5));
    });

    test('limaTexto sobre branco >= 4,5 (link sobre card claro)', () {
      // 6,42:1.
      expect(_contrast(AppColors.limaTexto, Colors.white),
          greaterThanOrEqualTo(4.5));
    });

    test('texto secundário >= 4,5 nos dois temas', () {
      // Marinho 65% sobre marfim: 4,91:1. Marfim 70% sobre marinho:
      // 7,51:1.
      expect(_contrast(AppColors.marinhoSecundario, AppColors.marfim),
          greaterThanOrEqualTo(4.5));
      expect(_contrast(AppColors.marfimSecundario, AppColors.marinho),
          greaterThanOrEqualTo(4.5));
    });

    test('marfim sobre marinhoCard >= 7 (texto sobre card escuro)', () {
      // 11,24:1.
      expect(_contrast(AppColors.marfim, AppColors.marinhoCard),
          greaterThanOrEqualTo(7.0));
    });

    test('texto sobre primaryContainer >= 7 nos dois temas', () {
      // Marinho sobre limaContainerClaro: 13,46:1. Marfim sobre
      // limaContainerEscuro: 10,95:1.
      expect(
          _contrast(AppColors.marinho, AppColors.limaContainerClaro),
          greaterThanOrEqualTo(7.0));
      expect(
          _contrast(AppColors.marfim, AppColors.limaContainerEscuro),
          greaterThanOrEqualTo(7.0));
    });

    test('lima sobre limaContainerEscuro >= 4,5 (destaque no escuro)',
        () {
      // 8,33:1.
      expect(_contrast(AppColors.lima, AppColors.limaContainerEscuro),
          greaterThanOrEqualTo(4.5));
    });

    test('branco sobre lima falha — onPrimary nunca pode ser branco',
        () {
      // 1,56:1. É a guarda que trava a regressão: se alguém voltar
      // onPrimary para branco, o primeiro teste deste arquivo falha.
      expect(_contrast(Colors.white, AppColors.lima), lessThan(4.5));
    });

    test('limaTexto sobre marinhoCard falha — token só do claro', () {
      // 2,08:1. limaTexto nunca sobre fundo escuro.
      expect(_contrast(AppColors.limaTexto, AppColors.marinhoCard),
          lessThan(4.5));
    });

    test('semântica fora da paleta mantém contraste >= 4,5', () {
      // Branco sobre erro #A32829: 7,26:1. darkError sobre marinho:
      // 7,01:1. pending sobre marfim: 5,58:1. darkPending sobre
      // marinho: 11,33:1.
      expect(_contrast(Colors.white, AppColors.error),
          greaterThanOrEqualTo(4.5));
      expect(_contrast(AppColors.darkError, AppColors.marinho),
          greaterThanOrEqualTo(4.5));
      expect(_contrast(AppColors.pending, AppColors.marfim),
          greaterThanOrEqualTo(4.5));
      expect(_contrast(AppColors.darkPending, AppColors.marinho),
          greaterThanOrEqualTo(4.5));
    });
  });
}
