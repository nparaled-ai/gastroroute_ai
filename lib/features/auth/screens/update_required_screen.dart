import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/theme/app_theme.dart';

/// Actualización obligatoria: pantalla SIN salida (ni atrás, ni cerrar). Solo se sale instalando la versión nueva.
class UpdateRequiredScreen extends StatelessWidget {
  final String storeUrl;
  const UpdateRequiredScreen({super.key, required this.storeUrl});

  Future<void> _abrirTienda() async {
    final uri = Uri.tryParse(storeUrl);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.system_update, size: 72, color: AppColors.orange),
                const SizedBox(height: 24),
                Text(
                  'update.title'.tr(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.white, fontSize: 22, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                Text(
                  'update.body'.tr(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.grey, fontSize: 15, height: 1.4),
                ),
                const SizedBox(height: 32),
                if (storeUrl.isNotEmpty)
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _abrirTienda,
                      child: Text('update.button'.tr()),
                    ),
                  )
                else
                  Text(
                    'update.no_link'.tr(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.grey, fontSize: 13),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
