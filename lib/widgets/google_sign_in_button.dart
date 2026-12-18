import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/api/google_auth_service.dart';
import '../core/role_home.dart';
import '../core/services/push_notification_service.dart';
import '../core/theme/app_theme.dart';

/// Botón «Continuar con Google»: entra si la cuenta existe y la crea si es nueva
/// (pide antes aceptar los términos). Lo comparten el inicio de sesión y el registro.
class GoogleSignInButton extends StatefulWidget {
  final String label;
  final bool disabled;
  final ValueChanged<String?> onError;
  final ValueChanged<bool>? onBusy;

  /// Se llama con la sesión ya iniciada y antes de entrar en la app (el login lo usa para activar la huella).
  final Future<void> Function()? onLoggedIn;
  const GoogleSignInButton({super.key, required this.label, required this.onError, this.disabled = false, this.onBusy, this.onLoggedIn});

  @override
  State<GoogleSignInButton> createState() => _GoogleSignInButtonState();
}

class _GoogleSignInButtonState extends State<GoogleSignInButton> {
  bool _loading = false;

  void _setLoading(bool v) {
    setState(() => _loading = v);
    widget.onBusy?.call(v);
  }

  /// Cuenta NUEVA de Google: antes de crearla hay que aceptar los terminos y la politica de privacidad.
  Future<bool> _askConsent() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('legal.consent_title'.tr()),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('legal.consent_body'.tr(), style: const TextStyle(color: AppColors.greyText, fontSize: 14, height: 1.45)),
          const SizedBox(height: 12),
          TextButton(onPressed: () => context.push('/legal/terms'), child: Text('legal.terms'.tr())),
          TextButton(onPressed: () => context.push('/legal/privacy'), child: Text('legal.privacy'.tr())),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('common.cancel'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('legal.consent_accept'.tr())),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _signIn() async {
    _setLoading(true); widget.onError(null);
    var result = await GoogleAuthService.signIn();
    if (!mounted) return;

    if (result['consent_required'] == true) {
      _setLoading(false);
      if (!await _askConsent() || !mounted) return;
      _setLoading(true);
      result = await GoogleAuthService.signIn(acceptTerms: true);
      if (!mounted) return;
    }
    _setLoading(false);

    if (result['cancelled'] == true) return;

    if (result['verify_pending'] == true) {
      context.go('/verify-email', extra: {'email': result['email']});
      return;
    }
    if (result['error'] != null) {
      widget.onError(result["error"]);
      return;
    }
    if (result['select_role'] == true) {
      context.go('/select-role', extra: {
        'user_id': result['user_id'],
        'roles':   result['roles'],
        'password': '',
        'selection_token': result['selection_token'],
      });
      return;
    }
    if (result['success'] == true) {
      PushNotificationService.registerToken();
      await widget.onLoggedIn?.call();
      final home = await entryRoute(result['role']);
      if (home != null && mounted) context.go(home);
    }
  }

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: (_loading || widget.disabled) ? null : _signIn,
      icon: _loading
          ? const SizedBox(width: 18, height: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.white))
          : const _GoogleIcon(),
      label: Text(widget.label,
          style: const TextStyle(color: AppColors.white, fontSize: 15, fontWeight: FontWeight.w600)),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(double.infinity, 52),
        side: const BorderSide(color: AppColors.greyDark),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}

class _GoogleIcon extends StatelessWidget {
  const _GoogleIcon();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 20, height: 20,
      child: CustomPaint(painter: _GoogleLogoPainter()),
    );
  }
}

class _GoogleLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final r  = size.width / 2;

    final colors = [
      const Color(0xFF4285F4), // blue
      const Color(0xFF34A853), // green
      const Color(0xFFFBBC05), // yellow
      const Color(0xFFEA4335), // red
    ];

    final sweeps = [90.0, 90.0, 90.0, 90.0];
    final starts = [-90.0, 0.0, 90.0, 180.0];

    for (int i = 0; i < 4; i++) {
      final paint = Paint()
        ..color = colors[i]
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.25;
      canvas.drawArc(
        Rect.fromCircle(center: Offset(cx, cy), radius: r * 0.7),
        starts[i] * 3.14159 / 180,
        sweeps[i] * 3.14159 / 180,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_) => false;
}
