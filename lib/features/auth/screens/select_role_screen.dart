import '../../../core/services/push_notification_service.dart';
import '../../../core/role_home.dart';
import '../../../core/services/biometric_lock.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/auth_service.dart';
import '../../../core/theme/app_theme.dart';

class SelectRoleScreen extends StatefulWidget {
  final int userId;
  final List<String> roles;
  final String password;

  /// Boleto de la entrada con Google (sin contraseña).
  final String? selectionToken;

  const SelectRoleScreen({
    super.key,
    required this.userId,
    required this.roles,
    required this.password,
    this.selectionToken,
  });

  @override
  State<SelectRoleScreen> createState() => _SelectRoleScreenState();
}

class _SelectRoleScreenState extends State<SelectRoleScreen> {
  String? _selectedRole;
  bool _loading = false;
  String? _error;

  Map<String, Map<String, dynamic>> get _roleConfig => {
    'rider': {
      'label': 'profile_menu.role_rider'.tr(),
      'icon':  Icons.two_wheeler,
      'desc':  'planner.route_desc'.tr(),
      'color': AppColors.orange,
    },
    'partner': {
      'label': 'profile_menu.role_partner'.tr(),
      'icon':  Icons.store_outlined,
      'desc':  'home.gastronomy_desc'.tr(),
      'color': AppColors.cyan,
    },
    'moderator': {
      'label': 'profile_menu.role_moderator'.tr(),
      'icon':  Icons.shield_outlined,
      'desc':  'auth.role_admin_desc'.tr(),
      'color': AppColors.gold,
    },
    'admin': {
      'label': 'profile_menu.role_admin'.tr(),
      'icon':  Icons.admin_panel_settings_outlined,
      'desc':  'auth.role_admin_desc'.tr(),
      'color': AppColors.gold,
    },
  };

  Future<void> _confirm() async {
    if (_selectedRole == null) return;
    setState(() { _loading = true; _error = null; });

    final result = await AuthService.selectRole(
      userId:   widget.userId,
      role:     _selectedRole!,
      password: widget.password,
      selectionToken: widget.selectionToken,
    );

    if (!mounted) return;
    setState(() => _loading = false);

    if (result['error'] != null) {
      setState(() => _error = result['error']);
      return;
    }

    if (result['success'] == true) {
      final role = result['role'];
      // El móvil se registra para los avisos también al elegir perfil: antes solo
      // se hacía con un único perfil y quien tenía dos no recibía ninguno.
      PushNotificationService.registerToken();
      await BiometricLock.activatePending('biometric.confirm'.tr());
      if (!mounted) return;
      // Cada perfil a su pantalla; el de partner aún no tiene (vuelve al login).
      final home = await entryRoute(role);
      if (!mounted) return;
      context.go(home ?? '/login');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 60),
              Center(child: Image.asset('assets/images/logo.png', width: 70)),
              const SizedBox(height: 32),
              Text('auth.select_role_title'.tr(),
                  style: const TextStyle(color: AppColors.white, fontSize: 22, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Text('auth.select_role_subtitle'.tr(),
                  style: const TextStyle(color: AppColors.grey, fontSize: 14)),
              const SizedBox(height: 32),

              ...widget.roles.map((role) {
                final config = _roleConfig[role]!;
                final isSelected = _selectedRole == role;
                final color = config['color'] as Color;
                return GestureDetector(
                  onTap: () => setState(() => _selectedRole = role),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: isSelected ? color.withValues(alpha: 0.15) : AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: isSelected ? color : AppColors.greyDark, width: isSelected ? 2 : 1),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 52, height: 52,
                          decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(12)),
                          child: Icon(config['icon'] as IconData, color: color, size: 28),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(config['label'] as String,
                                  style: TextStyle(color: isSelected ? color : AppColors.white,
                                      fontSize: 16, fontWeight: FontWeight.w700)),
                              const SizedBox(height: 4),
                              Text(config['desc'] as String,
                                  style: const TextStyle(color: AppColors.grey, fontSize: 13)),
                            ],
                          ),
                        ),
                        if (isSelected) Icon(Icons.check_circle, color: color, size: 24),
                      ],
                    ),
                  ),
                );
              }),

              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: const TextStyle(color: AppColors.error, fontSize: 13)),
              ],

              const Spacer(),

              ElevatedButton(
                onPressed: (_selectedRole == null || _loading) ? null : _confirm,
                child: _loading
                    ? const SizedBox(width: 20, height: 20,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : Text('auth.enter_button'.tr()),
              ),

              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }
}
