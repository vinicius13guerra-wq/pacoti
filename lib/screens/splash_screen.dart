import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_theme.dart';
import '../services/auth_service.dart';
import '../services/session_service.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late Animation<double> _fadeAnimation;
  late Animation<double> _bounceAnimation;
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 2500),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.5, curve: Curves.easeIn),
      ),
    );

    _scaleAnimation = Tween<double>(begin: 0.3, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.7, curve: Curves.elasticOut),
      ),
    );

    _bounceAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.6, 1.0, curve: Curves.easeInOut),
      ),
    );

    _controller.forward();

    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 1200),
      vsync: this,
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 0.6, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    // Item 18 (Parkinson): NÃO há mais delay fixo aqui — o achado
    // U6 falava em 3,5s e existia mesmo: um Timer de 3500ms segurava
    // a navegação mesmo com a sessão já resolvida. A splash agora
    // aparece só enquanto a checagem de sessão carrega: navega no
    // primeiro frame, assim que `_navigateToNextScreen` resolver
    // (sessão local + expiração de turno). A animação de 2500ms
    // continua, mas não bloqueia mais a entrada no app.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _navigateToNextScreen();
    });
  }

  Future<void> _navigateToNextScreen() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (!mounted) return;
    if (user != null) {
      // Sessão por turno: porteiro com o turno vencido volta para
      // o login (com o motivo), em vez de entrar no app.
      if (await SessionService().isShiftExpired()) {
        await AuthService().signOut();
        if (!mounted) return;
        Navigator.of(context).pushReplacementNamed(
          '/auth',
          arguments: await SessionService().shiftEndedMessageText(),
        );
        return;
      }
      Navigator.of(context).pushReplacementNamed('/home');
    } else {
      Navigator.of(context).pushReplacementNamed('/auth');
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Fundo papelão claro com a logo colorida: o P é azul em todo
    // lugar (a mono clara sobre marrom deixava o P branco/rosa).
    return Scaffold(
      backgroundColor: AppColors.papelao,
      body: Center(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            return Transform.scale(
              scale: _scaleAnimation.value,
              child: Opacity(
                opacity: _fadeAnimation.value,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Logo mono clara com bounce e pulso suave.
                    Transform.translate(
                      offset: Offset(0, -30 * (1 - _bounceAnimation.value)),
                      child: AnimatedBuilder(
                        animation: _pulseAnimation,
                        builder: (context, child) {
                          return Opacity(
                            opacity: 0.7 + 0.3 * _pulseAnimation.value,
                            child: SvgPicture.asset(
                              'assets/images/logo.svg',
                              width: 220,
                              placeholderBuilder: (_) => const SizedBox(
                                width: 220,
                                height: 78,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 24),
                    FadeTransition(
                      opacity: _fadeAnimation,
                      child: Text(
                        'Gerenciamento de encomendas',
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(
                              color: AppColors.marrom70,
                            ),
                      ),
                    ),
                    const SizedBox(height: 60),
                    // Loading indicator
                    AnimatedBuilder(
                      animation: _pulseController,
                      builder: (context, child) {
                        return Transform.rotate(
                          angle: _pulseController.value * 2 * 3.14159265359,
                          child: const SizedBox(
                            width: 28,
                            height: 28,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                AppColors.azul,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
