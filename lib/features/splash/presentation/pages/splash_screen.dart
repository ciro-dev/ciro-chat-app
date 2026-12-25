import 'package:ciro_chat_app/features/auth/presentation/bloc/auth_cubit.dart';
import 'package:ciro_chat_app/core/routing/app_links.dart';
import 'package:ciro_chat_app/core/routing/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_logo.dart';
import '../../../../features/chat/presentation/bloc/chat_cubit.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.linkTarget});

  /// The link that opened the app, to go to instead of the home page.
  final String? linkTarget;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _fadeAnim;
  late final Animation<double> _scaleAnim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _fadeAnim = CurvedAnimation(parent: _ctrl, curve: Curves.easeIn);
    _scaleAnim = Tween<double>(
      begin: 0.85,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutBack));
    _ctrl.forward();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final waited = Stopwatch()..start();
      final isAuth = await context.read<AuthCubit>().verifyAuthStatus();

      if (!mounted) return;
      if (isAuth) {
        // What is left of the 5 seconds. The home page shows the stored chats,
        // and the new ones when they come.
        await context.read<ChatCubit>().hydrateRooms().timeout(
          AuthCubit.startLimit - waited.elapsed,
          onTimeout: () {},
        );
        if (mounted) context.go(widget.linkTarget ?? AppRouterName.home);
      } else {
        context.go(withLinkTarget(AppRouterName.auth, widget.linkTarget));
      }
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: FadeTransition(
          opacity: _fadeAnim,
          child: ScaleTransition(
            scale: _scaleAnim,
            child: Image.asset(
              'assets/splash screen.jpg',
              width: 300,
              fit: BoxFit.contain,
            ),
          ),
        ),
      ),
    );
  }
}
