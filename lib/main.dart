import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_core/firebase_core.dart';
import 'dart:io' show Platform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'core/api/api_client.dart';
import 'core/api/auth_service.dart';
import 'core/storage/auth_storage.dart';
import 'core/theme/app_theme.dart';
import 'core/router.dart';
import 'core/services/push_notification_service.dart';
import 'widgets/active_tracking_bar.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await EasyLocalization.ensureInitialized();
  await Firebase.initializeApp();
  await PushNotificationService.init();

  // Versión instalada y plataforma: van en cada petición para que el servidor pueda exigir actualizar.
  ApiClient.appVersion = (await PackageInfo.fromPlatform()).version;
  ApiClient.appPlatform = Platform.isIOS ? 'ios' : 'android';

  onUnauthorized = () {
    AuthService.forgetDeviceWithoutSession();
    router.go('/login');
  };
  // Actualización obligatoria: pantalla sin salida (si ya está en ella, no se repite).
  onUpdateRequired = (d) {
    if (router.routerDelegate.currentConfiguration.uri.path == '/update-required') return;
    router.go('/update-required', extra: {'store_url': d['store_url'] ?? ''});
  };
  // Cupo agotado: un aviso que se lee (no una barra de 2 s), con la fecha en que se repone.
  onQuotaReached = (d) {
    final ctx = router.routerDelegate.navigatorKey.currentContext;
    if (ctx == null) return;
    showDialog<void>(
      context: ctx,
      builder: (c) => AlertDialog(
        title: Text('quota.title'.tr()),
        content: Text('${d['message'] ?? ''}'),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: Text('quota.ok'.tr()))],
      ),
    );
  };

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ),
  );

  runApp(
    EasyLocalization(
      supportedLocales: const [
        Locale('es'),
        Locale('en'),
        Locale('fr'),
        Locale('de'),
        Locale('it'),
        Locale('pt'),
        Locale('ca'),
      ],
      path: 'assets/translations',
      fallbackLocale: const Locale('es'),
      child: const GastroRouteApp(),
    ),
  );
}

class GastroRouteApp extends StatefulWidget {
  const GastroRouteApp({super.key});

  @override
  State<GastroRouteApp> createState() => _GastroRouteAppState();
}

class _GastroRouteAppState extends State<GastroRouteApp> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Con el idioma ya cargado (y cada vez que cambia), los canales de
    // notificación de Android con su texto traducido.
    final locale = context.locale;
    ApiClient.appLanguage = locale.languageCode;
    AuthStorage.saveLanguage(locale.languageCode);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && locale == context.locale) {
        PushNotificationService.refreshChannelTexts();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'GAStroRouteAI',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      routerConfig: router,
      localizationsDelegates: context.localizationDelegates,
      supportedLocales: context.supportedLocales,
      locale: context.locale,

      // La barra de "ruta en curso" se monta aquí, una sola vez, por encima
      // del Navigator: así sale en todas las pantallas sin tener que
      // acordarse de añadirla a cada una (son 27 rutas).
      //
      // Va en un Column y no en un Stack a propósito: el Column encoge la app,
      // de modo que los botones flotantes, las pestañas y el final de los
      // scrolls quedan por encima de la barra sin tocar ni una pantalla. Con
      // un Stack habría que ir corrigiendo márgenes uno por uno.
      builder: (context, child) => Column(
        children: [
          Expanded(child: child ?? const SizedBox.shrink()),
          const ActiveTrackingBar(),
        ],
      ),
    );
  }
}
