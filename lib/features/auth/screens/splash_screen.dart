import '../../../core/role_home.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/api_client.dart';
import '../../../core/services/push_notification_service.dart';
import '../../../core/storage/auth_storage.dart';
import '../../../core/theme/app_theme.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeIn;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
    _fadeIn = Tween<double>(begin: 0, end: 1).animate(CurvedAnimation(parent: _controller, curve: Curves.easeIn));
    _scale  = Tween<double>(begin: 0.8, end: 1).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutBack));
    _controller.forward();
    _navigate();
  }

  Future<void> _navigate() async {
    await Future.delayed(const Duration(seconds: 2));
    if (!mounted) return;
    // Actualización obligatoria: antes de entrar a nada se pregunta al servidor. Si no responde, se sigue
    // (la comprobación fuerte es el 426 en cada petición).
    try {
      final r = await ApiClient.dio.get('/app/version', queryParameters: {
        'platform': ApiClient.appPlatform,
        'version': ApiClient.appVersion ?? '',
      });
      if (r.data is Map && r.data['update_required'] == true) {
        if (!mounted) return;
        context.go('/update-required', extra: {'store_url': r.data['store_url'] ?? ''});
        return;
      }
    } catch (_) {}
    if (!mounted) return;
    final isLoggedIn = await AuthStorage.isLoggedIn();
    final role       = await AuthStorage.getRole();
    if (!mounted) return;
    // Con la sesión ya abierta también se registra el móvil para los avisos (no solo al escribir la contraseña).
    if (isLoggedIn) PushNotificationService.registerToken();
    // Cada perfil a su pantalla (antes solo el de motero entraba solo).
    final home = isLoggedIn ? await entryRoute(role) : null;
    if (!mounted) return;
    context.go(home ?? '/login');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: FadeTransition(
          opacity: _fadeIn,
          child: ScaleTransition(
            scale: _scale,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 120, height: 120,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [BoxShadow(color: AppColors.orange.withValues(alpha: 0.4), blurRadius: 40, spreadRadius: 10)],
                  ),
                  child: Image.asset('assets/images/logo.png', fit: BoxFit.contain),
                ),
                const SizedBox(height: 24),
                RichText(
                  text: const TextSpan(
                    style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900),
                    children: [
                      TextSpan(text: 'GAS',       style: TextStyle(color: AppColors.orange)),
                      TextSpan(text: 'troRoute',  style: TextStyle(color: AppColors.white)),
                      TextSpan(text: 'AI',        style: TextStyle(color: AppColors.cyan)),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'auth.splash_tagline'.tr(),
                  style: const TextStyle(color: AppColors.grey, fontSize: 12, letterSpacing: 3),
                ),
                const SizedBox(height: 48),
                const SizedBox(
                  width: 24, height: 24,
                  child: CircularProgressIndicator(color: AppColors.orange, strokeWidth: 2),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
