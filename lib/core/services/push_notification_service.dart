import 'dart:convert';
import 'package:easy_localization/easy_localization.dart';
import 'dart:io';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../../features/rider/providers/app_notification_service.dart';
import '../api/auth_service.dart';
import '../role_home.dart';
import '../router.dart';
import '../storage/auth_storage.dart';
import 'route_tracking_manager.dart';

// Handler para mensajes en background (top-level, fuera de clase)
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Firebase ya está inicializado antes de llegar aquí
}

class PushNotificationService {
  static final _fln = FlutterLocalNotificationsPlugin();
  static final _messaging = FirebaseMessaging.instance;

  static const _androidChannel = AndroidNotificationChannel(
    'gastroroute_default',
    'GAStroRouteAI',
    description: 'Notificaciones de rutas y amigos',
    importance: Importance.high,
    sound: RawResourceAndroidNotificationSound('sound_moto'),
  );

  /// Canal de los avisos de Moderación: SIN sonido propio, para que Android use el
  /// tono de notificación estándar del móvil y no el de la moto.
  static const _moderationChannel = AndroidNotificationChannel(
    'gastroroute_moderation',
    'Moderación',
    importance: Importance.high,
  );

  /// Vuelve a crear el canal con el texto en el idioma del motero.
  ///
  /// `init()` corre antes de `runApp`, cuando aún no hay idioma cargado y `.tr()`
  /// devolvería la clave. Android actualiza nombre y descripción de un canal que
  /// ya existe (no su importancia), así que basta con crearlo otra vez.
  static Future<void> refreshChannelTexts() async {
    try {
      await _fln
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(AndroidNotificationChannel(
            _androidChannel.id,
            _androidChannel.name,
            description: 'channels.default_desc'.tr(),
            importance: _androidChannel.importance,
            sound: _androidChannel.sound,
          ));
      await _fln
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(AndroidNotificationChannel(
            _moderationChannel.id,
            'channels.moderation'.tr(),
            description: 'channels.moderation_desc'.tr(),
            importance: _moderationChannel.importance,
          ));
    } catch (e) {
      debugPrint('[push] no se pudo actualizar el texto del canal: $e');
    }
  }

  /// Al pulsar una notificación local (app en primer plano).
  static void _onNotificationTapped(NotificationResponse response) {
    final payload = response.payload;
    debugPrint('[push] toque con app en PRIMER PLANO, payload=$payload');
    if (payload == null) return;

    // Aviso de llegada a destino: lleva a la ruta en curso, que es donde está
    // el botón de finalizar y el resumen.
    if (payload == 'tracking') {
      router.push('/rider/tracking');
      return;
    }

    try {
      open(Map<String, dynamic>.from(jsonDecode(payload) as Map));
    } catch (_) {}
  }

  /// Aviso que arrancó la app.
  ///
  /// Necesario porque `init()` se ejecuta ANTES de `runApp`: en ese momento no
  /// hay árbol de widgets ni Navigator, así que navegar desde ahí no hace nada
  /// —la llamada se pierde sin error— y además el `redirect` de autenticación
  /// del router aún no ha decidido si el motero tiene sesión. Se guarda aquí y
  /// la pantalla de inicio la consume cuando ya puede navegar de verdad.
  static Map<String, dynamic>? _pending;

  static Map<String, dynamic>? consumePending() {
    final p = _pending;
    _pending = null;
    return p;
  }

  /// `go` tarda en aplicarse (el `redirect` del router es asíncrono): un `push` inmediato se apila sobre la
  /// pantalla ANTERIOR y «atrás» vuelve al perfil equivocado. Se espera a estar ya en el inicio pedido.
  static Future<void> _irA(String home) async {
    router.go(home);
    // Las pantallas abiertas con `push` no cambian la `uri`: hay que mirar que encima del inicio no quede nada.
    bool enInicio() {
      final c = router.routerDelegate.currentConfiguration;
      return c.uri.path == home && c.matches.length == 1;
    }

    for (var i = 0; i < 60 && !enInicio(); i++) {
      await Future.delayed(const Duration(milliseconds: 50));
    }
  }

  /// Pantalla de Moderación de un aviso, o null si basta con su inicio. La usan el push y la campana.
  static String? pantallaModeracion(Map<String, dynamic> data) {
    switch ('${data['screen'] ?? ''}') {
      case 'moderation_routes':           return '/admin/moderation/routes';
      case 'moderation_comments':         return '/admin/moderation/comments';
      case 'moderation_catalog_comments': return '/admin/moderation/catalog-comments';
      case 'moderation_reports':          return '/admin/moderation/reports';
    }
    // Ruta publicada para todos: se ve esa ruta.
    final routeId = int.tryParse('${data['route_id']}');
    return routeId == null ? null : '/admin/moderation/public-routes/$routeId';
  }

  /// Lleva a donde toca el aviso, cambiando antes al perfil al que va dirigido
  /// (`target_role`: motero o moderación). Mientras se graba una ruta no se
  /// cambia de perfil.
  static Future<void> open(Map<String, dynamic> data) async {
    final screen = '${data['screen'] ?? ''}';
    final target = '${data['target_role'] ?? (screen.startsWith('moderation') ? 'admin' : 'rider')}';
    final routeId = int.tryParse('${data['route_id']}');
    final role = await AuthStorage.getRole();
    final moderando = role == 'admin' || role == 'moderator';
    final cambiar = target == 'admin' ? !moderando : (target == 'rider' && role != 'rider');

    if (cambiar) {
      if (RouteTrackingManager.instance.isTracking) return;
      var r = await AuthService.switchRole(target);
      if (r['success'] != true && target == 'admin') r = await AuthService.switchRole('moderator');
      if (r['success'] != true) return;
    }

    if (target == 'admin') {
      await _irA(homeForRole('admin')!);
      final pantalla = pantallaModeracion(data);
      if (pantalla != null) router.push(pantalla);
      return;
    }

    if (target != 'rider') return;
    if (cambiar) await _irA(homeForRole('rider')!);
    final groupId = int.tryParse('${data['group_id']}');
    final tipo = '${data['notif_type'] ?? ''}';
    if (tipo == 'friend_request' || tipo == 'friend_accepted' || tipo == 'friend_rejected') {
      // Mismo destino que al tocarla en la campana: pedida → Recibidas, aceptada → Amigos, rechazada → Enviadas.
      router.push('/rider/friends',
          extra: {'tab': tipo == 'friend_request' ? 1 : (tipo == 'friend_rejected' ? 2 : 0)});
    } else if (screen == 'expenses' && groupId != null) {
      router.push('/rider/expense-groups/$groupId');
    } else if (routeId != null) {
      router.push('/rider/routes/$routeId');
    } else if (screen == 'notifications') {
      router.push('/rider/notifications');
    }
  }

  static Future<void> init() async {
    // Registrar handler de background
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

    // Pedir permisos (iOS + Android 13+)
    await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    // Crear canal Android
    await _fln
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(_androidChannel);

    // Inicializar flutter_local_notifications
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosInit = DarwinInitializationSettings();
    await _fln.initialize(
      const InitializationSettings(android: androidInit, iOS: iosInit),
      onDidReceiveNotificationResponse: _onNotificationTapped,
    );

    // Al tocar un push que llega con la app en segundo plano.
    FirebaseMessaging.onMessageOpenedApp.listen((m) {
      debugPrint('[push] toque con app en SEGUNDO PLANO, data=${m.data}');
      open(m.data);
    });

    // Y el mismo caso con la app cerrada del todo: el push que la arrancó no
    // pasa por onMessageOpenedApp, hay que preguntarlo explícitamente. Es el
    // escenario normal del aviso de salida, así que sin esto el motero abre la
    // app y no acaba donde esperaba.
    //
    // Aquí NO se navega: esto corre antes de runApp. Solo se anota.
    final initial = await _messaging.getInitialMessage();
    debugPrint('[push] arranque: getInitialMessage='
        '${initial == null ? "null (no se abrio desde un push)" : "data=${initial.data}"}');
    if (initial != null) _pending = initial.data;

    // Mensaje en primer plano → mostrar notificación local
    FirebaseMessaging.onMessage.listen((message) {
      final notification = message.notification;
      if (notification == null) return;
      // Los avisos de moderación suenan con el tono normal del móvil, no con el de la moto.
      final moderacion = message.data['target_role'] == 'admin';
      _fln.show(
        notification.hashCode,
        notification.title,
        notification.body,
        NotificationDetails(
          android: moderacion
              ? AndroidNotificationDetails(
                  _moderationChannel.id,
                  _moderationChannel.name,
                  importance: Importance.high,
                  priority: Priority.high,
                  icon: '@mipmap/ic_launcher',
                )
              : AndroidNotificationDetails(
                  _androidChannel.id,
                  _androidChannel.name,
                  channelDescription: _androidChannel.description,
                  importance: Importance.high,
                  priority: Priority.high,
                  icon: '@mipmap/ic_launcher',
                  sound: const RawResourceAndroidNotificationSound('sound_moto'),
                ),
          iOS: moderacion
              ? const DarwinNotificationDetails()
              : const DarwinNotificationDetails(sound: 'sound_moto.mp3'),
        ),
        // Para que tocarla lleve a su sitio (y a su perfil) también en primer plano.
        payload: jsonEncode(message.data),
      );
    });

    // Refrescar token si cambia (cuando ya esté autenticado)
    _messaging.onTokenRefresh.listen((_) => registerToken());
  }

  static Future<void> registerToken() async {
    try {
      // El de Firebase también en iPhone (el de Apple, getAPNSToken, el servidor no lo sabe usar);
      // Firebase necesita antes que iOS haya dado el suyo.
      if (Platform.isIOS && await _messaging.getAPNSToken() == null) return;
      final token = await _messaging.getToken();
      if (token != null) {
        await AppNotificationService.registerDevice(token);
      }
    } catch (_) {}
  }
}
