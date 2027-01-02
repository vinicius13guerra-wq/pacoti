import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_theme.dart';
import '../services/session_flow.dart';
import '../services/session_service.dart';
import '../widgets/pacoti_wordmark.dart';

/// Splash animada (1.0.36+37): portaria parada + moto entrando da
/// direita e freando (~1,2 s). Toque em qualquer lugar pula.
/// A sessão é resolvida em paralelo; a navegação só acontece quando
/// animação-ou-pulo E sessão estiverem resolvidas. Se a sessão
/// demorar, aparece o spinner até resolver.
/// Tempo mínimo de exibição ~3 s (1.0.39+40, item 2b): a animação de
/// 1,2 s + ~1,8 s segurando a cena final antes de navegar. A decisão
/// antiga ("Sem delay fixo", item 18 do lote 1.0.36+37) foi revertida
/// a pedido do usuário em 02/01 — ele achou a splash rápida demais.
/// O toque continua pulando direto (cancela o hold).
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

enum _NextStep { home, auth, shiftExpired }

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  static const _rideDuration = Duration(milliseconds: 1200);

  /// Cena final segurada após a animação, para o total de ~3 s.
  static const _holdDuration = Duration(milliseconds: 1800);

  late final AnimationController _controller;
  late final Animation<Offset> _motoSlide;
  late final Animation<double> _brandFade;

  Timer? _holdTimer;

  _NextStep? _nextStep;
  bool _sessionResolved = false;
  bool _animationDone = false;
  bool _holdDone = false;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(duration: _rideDuration, vsync: this);

    // A moto entra da direita e freia: desaceleração com leve
    // retorno (easeOutBack). O deslocamento é 1,2x a largura da
    // moto, então ela começa totalmente fora da tela.
    _motoSlide = Tween<Offset>(
      begin: const Offset(1.2, 0),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutBack),
    );

    // Logo e slogan entram com fade depois da freada.
    _brandFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.65, 1.0, curve: Curves.easeIn),
      ),
    );

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        // Se o usuário já pulou (_skip), o hold já foi cancelado e
        // a navegação já foi tentada: não recriar o timer.
        if (_holdDone) return;
        setState(() => _animationDone = true);
        // Animação pronta: segurar a cena final por _holdDuration
        // antes de navegar (tempo mínimo de ~3 s no total).
        _holdTimer = Timer(_holdDuration, () {
          if (!mounted) return;
          _holdDone = true;
          _maybeNavigate();
        });
        _maybeNavigate();
      }
    });

    _controller.forward();
    _resolveSession();
  }

  /// Resolve o destino em paralelo com a animação, sem navegar:
  /// a navegação espera os dois (ver [_maybeNavigate]).
  Future<void> _resolveSession() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (!mounted) return;
    if (user == null) {
      _nextStep = _NextStep.auth;
    } else if (await SessionService().isShiftExpired()) {
      if (!mounted) return;
      _nextStep = _NextStep.shiftExpired;
    } else {
      _nextStep = _NextStep.home;
    }
    _sessionResolved = true;
    if (mounted) setState(() {});
    _maybeNavigate();
  }

  Future<void> _maybeNavigate() async {
    if (_navigated ||
        !_animationDone ||
        !_holdDone ||
        !_sessionResolved) {
      return;
    }
    final step = _nextStep;
    if (step == null || !mounted) return;
    _navigated = true;
    switch (step) {
      case _NextStep.home:
        Navigator.of(context).pushReplacementNamed('/home');
      case _NextStep.auth:
        Navigator.of(context).pushReplacementNamed('/auth');
      case _NextStep.shiftExpired:
        // Sessão por turno: porteiro com o turno vencido volta para
        // o login (com o motivo), em vez de entrar no app.
        await SessionFlow.handleShiftExpired(context);
    }
  }

  /// Toque pula a animação E o hold: vai direto para o fim e navega
  /// assim que a sessão resolver. A guarda [_navigated] impede a
  /// navegação dupla (pulo + fim da animação). O toque durante o hold
  /// também pula (o hold é cancelado).
  void _skip() {
    if (_navigated) return;
    _holdTimer?.cancel();
    _animationDone = true;
    _holdDone = true;
    _controller.stop();
    _controller.value = 1.0;
    if (mounted) setState(() {});
    _maybeNavigate();
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    // Cena inteira sem corte (1.0.39+40, item 2c): a caixa da cena é
    // dimensionada pela dimensão limitante — largura = min(largura da
    // tela, altura da tela × 9/16) — e centralizada. O AspectRatio
    // (9/16) anterior deveria fazer isso, mas no aparelho do Lucas a
    // cena ainda cortava.
    final sceneWidth = size.width < size.height * 9 / 16
        ? size.width
        : size.height * 9 / 16;
    final sceneHeight = sceneWidth * 16 / 9;
    return Scaffold(
      backgroundColor: AppColors.papelao,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _skip,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Cena inteira sem corte (1.0.38+39): fundo + moto dentro
            // de UMA MESMA caixa 9/16 — a proporção exata da arte
            // (1152x2048) — centralizada sobre o papelão do Scaffold.
            // Em celular mais alto sobram barras de papelão em cima e
            // embaixo; em celular mais largo, nas laterais. Antes o
            // fundo usava BoxFit.cover na tela e cortava em cima e
            // embaixo, e a moto era posicionada em relação à tela.
            Positioned.fill(
              child: Center(
                child: SizedBox(
                  key: const Key('splash_scene_box'),
                  width: sceneWidth,
                  height: sceneHeight,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final boxWidth = constraints.maxWidth;
                      final boxHeight = constraints.maxHeight;
                      return Stack(
                        // A moto entra da direita, de fora da tela:
                        // sem clip ela desliza por cima do papelão
                        // até parar dentro da caixa (como antes).
                        clipBehavior: Clip.none,
                        children: [
                          Positioned.fill(
                            child: Image.asset(
                              'assets/images/splash_fundo_portaria.png',
                              // A arte tem exatamente 9/16, então fill
                              // preenche a caixa sem distorcer nem cortar.
                              fit: BoxFit.fill,
                            ),
                          ),
                          Positioned(
                            right: 0,
                            // As rodas da moto param na altura da frente
                            // da portaria (o pin azul do fundo). Agora
                            // relativo à caixa da imagem, não à tela.
                            // A moto vai escalada para ~55% da largura
                            // da caixa: as duas camadas foram geradas com
                            // perspectiva/escala diferentes e a moto em
                            // tamanho real engoliria a portaria. A camada
                            // da moto é um PNG 1152x2048 com fundo
                            // TRANSPARENTE (1.0.39+40, item 2a: o fundo
                            // bege foi removido em código com flood-fill
                            // + feather; a sombra do chão também), então
                            // ela se funde com o fundo sem retângulo.
                            bottom: boxHeight * 0.24,
                            width: boxWidth * 0.55,
                            child: SlideTransition(
                              position: _motoSlide,
                              child: Image.asset(
                                'assets/images/splash_moto.png',
                                fit: BoxFit.fitWidth,
                              ),
                            ),
                          ),
                          // Logo e slogan no espaço vazio do topo da cena.
                          Positioned(
                            top: boxHeight * 0.07,
                            left: 0,
                            right: 0,
                            child: FadeTransition(
                              opacity: _brandFade,
                              child: Column(
                                children: [
                                  // Wordmark como texto (1.0.38+39,
                                  // Task 5): símbolo + "pacoti" em Roboto,
                                  // não o logo.svg com wordmark desenhado.
                                  const PacotiWordmark(
                                    height: 56,
                                    color: AppColors.marrom,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'Gerenciamento de encomendas',
                                    textAlign: TextAlign.center,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                          color: AppColors.marrom70,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
            // Sessão lenta (offline): a animação já terminou e a
            // tela não pode ficar parada sem feedback — o spinner
            // atual aparece até resolver.
            if (_animationDone && !_sessionResolved)
              Positioned(
                bottom: size.height * 0.08,
                left: 0,
                right: 0,
                child: const Center(
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        AppColors.azul,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
