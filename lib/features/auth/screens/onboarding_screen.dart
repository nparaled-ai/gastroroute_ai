import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/auth_service.dart';
import '../../../core/api/google_auth_service.dart';
import '../../../core/services/push_notification_service.dart';
import '../../../core/storage/auth_storage.dart';
import '../../../core/theme/app_theme.dart';
import '../../rider/screens/account_screen.dart';

/// La cuenta ya está creada y verificada, pero no tiene ningún perfil: primero se pregunta cómo se va a usar la
/// app y después el apodo del perfil de motero. El alta de negocios todavía está pendiente.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _nickname = TextEditingController();
  bool _askNickname = false;
  bool _businessNotice = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Con Google se sabe el nombre: se propone y el motero lo cambia si quiere.
    AuthStorage.getSuggestedNickname().then((name) {
      if (mounted && name != null && _nickname.text.isEmpty) _nickname.text = name;
    });
  }

  @override
  void dispose() {
    _nickname.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final r = await AuthService.createRiderProfile(_nickname.text.trim());
    if (!mounted) return;
    if (r['error'] != null) {
      setState(() {
        _busy = false;
        _error = '${r['error']}';
      });
      return;
    }
    PushNotificationService.registerToken();
    context.go('/rider/home');
  }

  Future<void> _logout() async {
    await AuthService.logout();
    try {
      await GoogleAuthService.signOut();
    } catch (_) {}
    if (mounted) context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_askNickname,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _askNickname = false);
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.surface,
          elevation: 0,
          automaticallyImplyLeading: false,
          leading: _askNickname
              ? IconButton(
                  icon: const Icon(Icons.arrow_back, color: AppColors.white),
                  onPressed: () => setState(() => _askNickname = false),
                )
              : null,
          title: Text(_askNickname ? 'onboarding.rider_title'.tr() : 'onboarding.title'.tr(),
              style: const TextStyle(color: AppColors.white, fontWeight: FontWeight.w700)),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...(_askNickname ? _nicknameStep() : _useStep()),
                const SizedBox(height: 32),
                TextButton(
                  onPressed: _busy ? null : _logout,
                  child: Text('auth.logout'.tr(), style: const TextStyle(color: AppColors.greyText)),
                ),
                TextButton(
                  onPressed: _busy ? null : () => confirmDeleteAccount(context),
                  child: Text('account.delete'.tr(), style: const TextStyle(color: AppColors.grey, fontSize: 13)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _heading(String text) => Text(text,
      style: const TextStyle(color: AppColors.white, fontSize: 22, fontWeight: FontWeight.w700));

  List<Widget> _useStep() => [
        _heading('onboarding.question'.tr()),
        const SizedBox(height: 8),
        Text('onboarding.hint'.tr(), style: const TextStyle(color: AppColors.greyText, fontSize: 14)),
        const SizedBox(height: 24),
        _UseOption(
          title: 'onboarding.ride'.tr(),
          subtitle: 'onboarding.ride_desc'.tr(),
          checked: true,
          onTap: () {},
        ),
        const SizedBox(height: 12),
        _UseOption(
          title: 'onboarding.business'.tr(),
          subtitle: 'onboarding.business_desc'.tr(),
          checked: false,
          onTap: () => setState(() => _businessNotice = true),
        ),
        if (_businessNotice) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.cyan.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.cyan.withValues(alpha: 0.4)),
            ),
            child: Text('onboarding.business_pending'.tr(),
                style: const TextStyle(color: AppColors.white, fontSize: 13, height: 1.4)),
          ),
        ],
        const SizedBox(height: 24),
        ElevatedButton(
          onPressed: () => setState(() => _askNickname = true),
          child: Text('onboarding.continue'.tr()),
        ),
      ];

  List<Widget> _nicknameStep() => [
        _heading('onboarding.name_question'.tr()),
        const SizedBox(height: 24),
        TextField(
          controller: _nickname,
          maxLength: 30,
          style: const TextStyle(color: AppColors.white),
          decoration: InputDecoration(
            labelText: 'auth.nickname'.tr(),
            hintText: 'auth.nickname_hint'.tr(),
            prefixIcon: const Icon(Icons.person_outlined, color: AppColors.grey),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: const TextStyle(color: AppColors.error, fontSize: 13)),
        ],
        const SizedBox(height: 24),
        ElevatedButton(
          onPressed: _busy ? null : _create,
          child: _busy
              ? const SizedBox(
                  width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
              : Text('onboarding.start'.tr()),
        ),
      ];
}

class _UseOption extends StatelessWidget {
  const _UseOption({required this.title, required this.subtitle, required this.checked, required this.onTap});

  final String title;
  final String subtitle;
  final bool checked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: checked ? AppColors.orange.withValues(alpha: 0.12) : AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: checked ? AppColors.orange : AppColors.grey.withValues(alpha: 0.3)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(checked ? Icons.check_box : Icons.check_box_outline_blank,
              color: checked ? AppColors.orange : AppColors.grey),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(color: AppColors.white, fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(subtitle, style: const TextStyle(color: AppColors.greyText, fontSize: 13)),
            ]),
          ),
        ]),
      ),
    );
  }
}
