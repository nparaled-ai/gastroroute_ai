import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/profile_menu_button.dart';
import '../providers/app_notification_service.dart';
import '../providers/friendship_service.dart';
import '../providers/route_service.dart';
import '../providers/rider_profile_service.dart';
import '../providers/route_tracking_service.dart';
import '../../../core/services/route_tracking_manager.dart';
import '../../../core/services/push_notification_service.dart';
import '../providers/achievement_service.dart';

class RiderHomeScreen extends StatefulWidget {
  const RiderHomeScreen({super.key});

  @override
  State<RiderHomeScreen> createState() => _RiderHomeScreenState();
}

class _RiderHomeScreenState extends State<RiderHomeScreen> {
  int _pendingRequests  = 0;
  int _acceptedRecently = 0;
  int _pendingRoutes    = 0;
  int _unreadNotifications = 0;
  int _pendingAchievements  = 0;
  String? _nickname;

  /// Ruta que sale ahora desde donde estás, o null. Ver [_checkDeparture].
  Map<String, dynamic>? _departingRoute;

  StreamSubscription<TrackingState>? _trackingSub;

  /// Ventana alrededor de la hora de salida, igual que en el detalle:
  /// generosa por detrás, porque salir con retraso es lo normal.
  static const _windowBefore = Duration(minutes: 30);
  static const _windowAfter  = Duration(hours: 3);

  /// Distancia máxima al origen. Amplia: el punto de salida real suele ser el
  /// bar o la gasolinera de al lado, no la coordenada exacta.
  static const double _nearOriginM = 1000;
  String? _gender;

  /// Metros hasta la salida cuando la tarjeta es de «estás lejos»; null = ya estás allí.
  double? _departingMetres;
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    _loadProfile();
    _loadNotifications();
    _recoverTracking();
    _openRouteFromPush();
    _checkDeparture();
    // Al volver a la app (por ejemplo desde Maps) se vuelve a medir: la tarjeta
    // pasa de «a 12 km» a «empezar» sin tener que cerrar nada.
    _lifecycle = AppLifecycleListener(onResume: _checkDeparture);

    // La tarjeta desaparece en cuanto arranca una grabación, venga de donde
    // venga: de la propia tarjeta, del detalle de la ruta o de recuperar una
    // interrumpida.
    //
    // Sin esto la tarjeta solo se calculaba al crear la pantalla, así que al
    // volver a Inicio con la ruta ya grabándose seguía ofreciendo empezarla.
    _trackingSub = RouteTrackingManager.instance.stream.listen((s) {
      if (!mounted) return;
      if (s.isActive && _departingRoute != null) {
        setState(() => _departingRoute = null);
        return;
      }
      // Repintar también al terminar una grabación: si no, la pantalla se
      // queda con la tarjeta escondida por el filtro del build hasta que algo
      // más la obligue a reconstruirse.
      setState(() {});
    });
  }

  @override
  void dispose() {
    _trackingSub?.cancel();
    _lifecycle?.dispose();
    super.dispose();
  }

  /// Busca una ruta que salga ahora desde donde estás, para ofrecerla arriba.
  ///
  /// Dentro de la ventana de salida y con el permiso de ubicación ya concedido
  /// (aquí NO se pide). A menos de 1 km del origen ofrece empezar; si estás más
  /// lejos, dice a cuánto y ofrece cómo llegar. Las del catálogo no tienen la
  /// versión lejana: ya llevan su tramo de acercamiento.
  ///
  /// Se hace también desde Inicio porque si el motero abre la app y se queda
  /// aquí, antes no se enteraba de nada y tenía que ir a buscar la ruta.
  ///
  /// Es una tarjeta y no un diálogo a propósito: no interrumpe, y sigue ahí
  /// si no le hace caso a la primera.
  Future<void> _checkDeparture() async {
    if (RouteTrackingManager.instance.isTracking) return;

    final permission = await Geolocator.checkPermission();
    if (permission != LocationPermission.always &&
        permission != LocationPermission.whileInUse) {
      return;
    }

    final result = await RouteService.getMyRoutes();
    final upcoming = result['upcoming'] as List? ?? [];
    if (!mounted) return;

    final now = DateTime.now();

    // Candidatas: las que están en su ventana de salida.
    final candidates = upcoming
        .map((r) => Map<String, dynamic>.from(r as Map))
        .where((r) {
          final departure = _departureOf(r);
          if (departure == null) return false;
          // Hasta saber a qué distancia está no se sabe cuánto antes avisar:
          // pasan las de hoy y las que ya están en la media hora.
          final soon = now.isAfter(departure.subtract(_windowBefore)) ||
              DateUtils.isSameDay(now, departure);
          return soon && now.isBefore(departure.add(_windowAfter));
        })
        .toList();

    if (candidates.isEmpty) {
      if (_departingRoute != null) setState(() => _departingRoute = null);
      return;
    }

    Position position;
    try {
      position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium),
      ).timeout(const Duration(seconds: 8));
    } catch (_) {
      return;
    }

    if (!mounted) return;

    Map<String, dynamic>? near;
    Map<String, dynamic>? far;
    double? farMetres;

    for (final route in candidates) {
      final lat = _coord(route['origin_lat']);
      final lng = _coord(route['origin_lng']);
      if (lat == null || lng == null) continue;

      final metres = RouteTrackingManager.haversine(
        position.latitude, position.longitude, lat, lng,
      );

      if (!departureCardDue(now, _departureOf(route)!, metres)) continue;

      if (metres <= _nearOriginM) {
        near = route;
        break;
      }

      final fromCatalog = route['source_type'] == 'catalog' || route['catalog_route_id'] != null;
      if (!fromCatalog && (farMetres == null || metres < farMetres)) {
        far = route;
        farMetres = metres;
      }
    }

    // Se vuelve a mirar AQUÍ, no solo al entrar: entre medias hay tres esperas
    // (permiso, rutas, GPS: hasta 8 s) y _recoverTracking() corre en paralelo.
    if (!mounted || RouteTrackingManager.instance.isTracking) return;

    setState(() {
      _departingRoute = near ?? far;
      _departingMetres = near == null ? farMetres : null;
    });
  }

  /// Google Maps desde donde estás hasta la salida (sin `origin`: usa tu posición).
  Future<void> _openGetToStart(Map<String, dynamic> route) async {
    final uri = Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': '${_coord(route['origin_lat'])},${_coord(route['origin_lng'])}',
      'travelmode': 'driving',
    });
    if (!await canLaunchUrl(uri)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('route_detail.maps_unavailable'.tr()),
        backgroundColor: AppColors.error,
      ));
      return;
    }
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  /// Combina `departure_date` y `departure_time`, que llegan como texto.
  static DateTime? _departureOf(Map<String, dynamic> route) {
    final date = route['departure_date']?.toString();
    if (date == null || date.isEmpty) return null;

    final day = DateTime.tryParse(date);
    if (day == null) return null;

    final parts = (route['departure_time']?.toString() ?? '').split(':');
    final hour = parts.isNotEmpty ? int.tryParse(parts[0]) ?? 9 : 9;
    final minute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;

    return DateTime(day.year, day.month, day.day, hour, minute);
  }

  /// Coordenada del servidor a double: llega como TEXTO por el cast decimal:7.
  static double? _coord(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString());
  }

  /// Abre la ruta del push que arrancó la app, si lo hubo.
  ///
  /// Se hace aquí y no en PushNotificationService porque aquel corre antes de
  /// `runApp`: navegar desde ahí no hace nada. Al llegar a esta pantalla ya hay
  /// sesión resuelta y Navigator montado, que es lo que hace falta.
  ///
  /// El postFrameCallback espera a que el primer frame esté pintado; sin él la
  /// navegación se lanzaría mientras esta misma pantalla se está construyendo.
  void _openRouteFromPush() {
    if (PushNotificationService.consumePendingModeration()) {
      WidgetsBinding.instance.addPostFrameCallback((_) => PushNotificationService.openModeration());
      return;
    }
    final routeId = PushNotificationService.consumePendingRoute();
    debugPrint('[push] Inicio recoge ruta pendiente: $routeId');
    if (routeId == null) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.push('/rider/routes/$routeId');
    });
  }

  /// Recupera una ruta que quedó grabándose (app cerrada por el sistema,
  /// reinicio del móvil). El servidor sabe qué tracking sigue abierto y el
  /// track parcial está guardado en local.
  Future<void> _recoverTracking() async {
    final tracking = await RouteTrackingService.getActive();
    if (tracking == null || !mounted) return;

    final recovered = await RouteTrackingManager.instance.resume(
      trackingId: tracking['id'] as int,
      routeId: tracking['route_id'] as int,
      data: tracking,
    );

    if (!mounted) return;

    // El servidor dice que hay una ruta grabándose, pero en este móvil no está
    // su recorrido. Pasa si se reinstaló la app, se borraron sus datos o se
    // empezó la ruta en otro móvil. Eso SÍ hay que decirlo: la ruta se queda
    // abierta en el servidor y, como no hay nada que recuperar, la barra
    // inferior no va a aparecer para avisar.
    if (!recovered) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('tracking.resume_failed'.tr()),
        backgroundColor: AppColors.error,
        duration: const Duration(seconds: 8),
        action: SnackBarAction(
          label: 'tracking.resume_failed_action'.tr(),
          textColor: AppColors.white,
          onPressed: () =>
              context.push('/rider/routes/${tracking['route_id']}'),
        ),
      ));
      return;
    }

    // Cuando se recupera bien no se dice nada: la barra inferior ya enseña
    // que hay una ruta grabándose, con sus kilómetros. Un aviso encima sobra.
    //
    // Antes se saltaba SIEMPRE a la pantalla de ruta en curso, y era un
    // estorbo: durante una ruta el motero abre la app para cualquier cosa —en
    // la moto basta con que arranque sola la app del fabricante para que la
    // nuestra pase a segundo plano y haya que volver a entrar— y se le
    // empujaba a una pantalla que encima tenía que cerrar.
    //
    // Ahora el acceso lo da la barra inferior, visible en toda la app
    // (ActiveTrackingBar). El salto se reserva para cuando hay algo que
    // decidir: que la llegada al destino ya esté detectada y espere
    // confirmación.
    if (!RouteTrackingManager.instance.state.arrived) return;

    context.push('/rider/tracking', extra: tracking);
  }

  Future<void> _loadProfile() async {
    final result = await RiderProfileService.getProfile();
    if (!mounted) return;
    setState(() {
      _nickname = result['profile']?['nickname'];
      _gender   = result['profile']?['gender'];
    });
  }

  Future<void> _loadNotifications() async {
    final friendResults = await Future.wait([
      FriendshipService.getPendingReceived(),
      FriendshipService.getPendingSent(),
      RouteService.getMyRoutes(),
    ]);
    final unread = await AppNotificationService.getUnreadCount();
    if (!mounted) return;
    final received = friendResults[0]['requests'] as List? ?? [];
    final sent     = friendResults[1]['requests'] as List? ?? [];
    final routes   = friendResults[2]['received']  as List? ?? [];

    // Filtrar aceptadas y rechazadas ya vistas
    final prefs    = await SharedPreferences.getInstance();
    final seenIds  = prefs.getStringList('seen_accepted_requests') ?? [];
    final unseenNotifications = sent.where((s) =>
        (s['status'] == 'accepted' || s['status'] == 'rejected') &&
        !seenIds.contains('${s['friendship_id']}'),
    ).length;
    final unseenRoutes = routes.where((r) =>
        r['is_confirmed'] != true,
    ).length;

    // Logros desbloqueados que el motero todavía no ha visto celebrar.
    final pendingAchievements = await AchievementService.pending();

    if (!mounted) return;
    setState(() {
      _pendingRequests      = received.length;
      _acceptedRecently     = unseenNotifications;
      _pendingRoutes        = unseenRoutes;
      _unreadNotifications  = unread;
      _pendingAchievements  = pendingAchievements.length;
    });
  }

  /// Abre los logros. Si hay alguno sin celebrar, primero la celebración.
  ///
  /// Sin esto el contador de la tarjeta no se limpiaría nunca: los logros solo
  /// se marcan como vistos en la pantalla de celebración, y a esa únicamente
  /// se llegaba terminando otra ruta.
  Future<void> _openAchievements() async {
    final pending = await AchievementService.pending();
    if (!mounted) return;

    if (pending.isNotEmpty) {
      context.go('/rider/celebration', extra: {
        'achievements': pending,
        'next': '/rider/achievements',
      });
      return;
    }

    await context.push('/rider/achievements');
    _loadNotifications();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        title: RichText(
          text: const TextSpan(
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            children: [
              TextSpan(text: 'GAS', style: TextStyle(color: AppColors.orange)),
              TextSpan(text: 'troRoute', style: TextStyle(color: AppColors.white)),
              TextSpan(text: 'AI', style: TextStyle(color: AppColors.cyan)),
            ],
          ),
        ),
        actions: [
          Stack(
            children: [
              IconButton(
                icon: const Icon(Icons.notifications_outlined, color: AppColors.white),
                onPressed: () async {
                  await context.push('/rider/notifications');
                  _loadNotifications();
                },
              ),
              if (_unreadNotifications > 0)
                Positioned(
                  top: 6, right: 6,
                  child: Container(
                    width: 16, height: 16,
                    decoration: const BoxDecoration(
                      color: AppColors.error,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        _unreadNotifications > 9 ? '9+' : '$_unreadNotifications',
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          // El perfil, el cambio de perfil y salir, en un solo botón.
          ProfileMenuButton(nickname: _nickname),
        ],
      ),
      // Desplazable: la columna era fija y, al añadir la tarjeta de salida,
      // los accesos de abajo (logros, amigos) se salían de la pantalla y no
      // había forma de llegar a ellos. Tampoco cabían ya en pantallas
      // pequeñas ni con el tamaño de letra del sistema aumentado.
      body: SingleChildScrollView(
        // El margen inferior suma el alto de la barra de navegación del
        // sistema: sin eso la última tarjeta queda medio tapada por los
        // botones del móvil al llegar al final del desplazamiento.
        padding: EdgeInsets.fromLTRB(
          24, 24, 24, 32 + MediaQuery.of(context).padding.bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 16),
            Text(
              _gender == 'motera'
                  ? 'home.welcome_female'.tr()
                  : 'home.welcome_male'.tr(),
              style: const TextStyle(color: AppColors.white, fontSize: 24, fontWeight: FontWeight.w700),
            ),
            if (_nickname != null && _nickname!.isNotEmpty) ...[  
              const SizedBox(height: 4),
              RichText(
                text: TextSpan(
                  children: [
                    const TextSpan(
                      text: ' ',
                      style: TextStyle(color: AppColors.grey, fontSize: 15),
                    ),
                    TextSpan(
                      text: '@$_nickname',
                      style: const TextStyle(
                        color: AppColors.orange,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 4),
            Text('home.subtitle'.tr(),
                style: const TextStyle(color: AppColors.grey, fontSize: 14)),

            // Tarjeta de salida: si hoy sales de ruta, estés en la salida o
            // lejos de ella. Ver _checkDeparture.
            // La condición de grabando se repite aquí, aunque _checkDeparture
            // ya la mire: es el último filtro antes de pintar, y es el único
            // que no depende de en qué orden hayan terminado las esperas.
            if (_departingRoute != null &&
                !RouteTrackingManager.instance.isTracking) ...[
              const SizedBox(height: 24),
              _DepartureCard(
                title: '${_departingRoute!['title'] ?? ''}',
                time: '${_departingRoute!['departure_time'] ?? ''}',
                metres: _departingMetres,
                onOpen: () => context.push(
                  '/rider/routes/${_departingRoute!['id']}',
                ),
                onGetToStart: () => _openGetToStart(_departingRoute!),
              ),
            ],

            const SizedBox(height: 32),

            _QuickAccessCard(
              icon: Icons.person_outlined,
              title: 'home.my_profile'.tr(),
              desc: 'home.my_profile_desc'.tr(),
              color: AppColors.orange,
              onTap: () => context.go('/rider/profile'),
            ),
            const SizedBox(height: 16),
            _QuickAccessCard(
              icon: Icons.add_road,
              title: 'home.create_route'.tr(),
              desc: 'home.create_route_desc'.tr(),
              color: AppColors.orange,
              onTap: () => context.push('/rider/create-route'),
            ),
            const SizedBox(height: 16),
            _QuickAccessCard(
              icon: Icons.route,
              title: 'home.my_routes'.tr(),
              desc: _pendingRoutes > 0
                  ? 'home.my_routes_pending'.plural(_pendingRoutes)
                  : 'home.my_routes_desc'.tr(),
              color: AppColors.cyan,
              badge: _pendingRoutes,
              badgeColor: AppColors.orange,
              onTap: () async {
                await context.push('/rider/my-routes');
                _loadNotifications();
              },
            ),
            const SizedBox(height: 16),
            _QuickAccessCard(
              icon: Icons.landscape_outlined,
              title: 'home.catalog'.tr(),
              desc: 'home.catalog_desc'.tr(),
              color: AppColors.cyan,
              onTap: () => context.push('/rider/catalog'),
            ),
            const SizedBox(height: 16),
            _QuickAccessCard(
              icon: Icons.emoji_events_outlined,
              title: 'home.achievements'.tr(),
              desc: _pendingAchievements > 0
                  ? 'home.achievements_new'.plural(_pendingAchievements)
                  : 'home.achievements_desc'.tr(),
              color: AppColors.gold,
              badge: _pendingAchievements,
              badgeColor: AppColors.orange,
              onTap: _openAchievements,
            ),
            const SizedBox(height: 16),
            _QuickAccessCard(
              icon: Icons.people_outlined,
              title: 'home.friends'.tr(),
              desc: _pendingRequests > 0
                  ? 'home.friends_pending'.plural(_pendingRequests)
                  : _acceptedRecently > 0
                      ? 'home.friends_notification'.plural(_acceptedRecently)
                      : 'home.friends_desc'.tr(),
              color: AppColors.gold,
              badge: _pendingRequests + _acceptedRecently,
              badgeColor: _pendingRequests > 0 ? AppColors.error : AppColors.cyan,
              onTap: () async {
                await context.push('/rider/friends');
                _loadNotifications();
              },
            ),
            const SizedBox(height: 16),
            _QuickAccessCard(
              icon: Icons.restaurant_outlined,
              title: 'home.gastronomy'.tr(),
              desc: 'home.gastronomy_desc'.tr(),
              color: AppColors.gold,
              onTap: () {},
            ),
          ],
        ),
      ),
    );
  }
}

/// Si ya toca enseñar la tarjeta de salida. En la salida, desde 30 minutos
/// antes; lejos, además un minuto por cada km (en línea recta), para que dé
/// tiempo a llegar. El final de la ventana lo filtra quien llama.
@visibleForTesting
bool departureCardDue(DateTime now, DateTime departure, double metres) {
  final km = metres > 1000 ? (metres / 1000).round() : 0;
  return !now.isBefore(departure.subtract(Duration(minutes: 30 + km)));
}

/// Aviso de que sales de ruta ahora, en la pantalla principal.
///
/// Es una tarjeta y no un diálogo: no interrumpe lo que el motero estuviera
/// haciendo y, si no le hace caso a la primera, sigue ahí.
class _DepartureCard extends StatelessWidget {
  final String title;
  final String time;
  final double? metres;
  final VoidCallback onOpen;
  final VoidCallback onGetToStart;

  const _DepartureCard({
    required this.title,
    required this.time,
    required this.metres,
    required this.onOpen,
    required this.onGetToStart,
  });

  @override
  Widget build(BuildContext context) {
    final far = metres != null;
    final km = far
        ? NumberFormat(metres! < 10000 ? '0.#' : '0', context.locale.languageCode)
            .format(metres! / 1000)
        : '';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.orange.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.orange),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.two_wheeler, color: AppColors.orange, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                far
                    ? 'home.departing_far'.tr(namedArgs: {'time': time, 'km': km})
                    : 'home.departing_today'.tr(namedArgs: {'time': time}),
                style: const TextStyle(
                    color: AppColors.orange,
                    fontWeight: FontWeight.w700,
                    fontSize: 14),
              ),
            ),
          ]),
          const SizedBox(height: 6),
          // El nombre abre la ruta: lejos, el botón lleva a Maps.
          InkWell(
            onTap: onOpen,
            child: Text(title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.white, fontSize: 15)),
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: far ? onGetToStart : onOpen,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.orange,
              minimumSize: const Size(double.infinity, 44),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: Text(far ? 'route_detail.get_to_start'.tr() : 'tracking.start_now'.tr(),
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: Colors.white, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

class _QuickAccessCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String desc;
  final Color color;
  final VoidCallback onTap;
  final int badge;
  final Color badgeColor;

  const _QuickAccessCard({
    required this.icon,
    required this.title,
    required this.desc,
    required this.color,
    required this.onTap,
    this.badge = 0,
    this.badgeColor = AppColors.error,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: badge > 0 ? AppColors.error.withValues(alpha: 0.6) : AppColors.greyDark,
            width: badge > 0 ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 52, height: 52,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: color, size: 28),
                ),
                if (badge > 0)
                  Positioned(
                    top: -6, right: -6,
                    child: Container(
                      width: 20, height: 20,
                      decoration: BoxDecoration(
                        color: badgeColor,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Text(
                          badge > 9 ? '9+' : '$badge',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          color: AppColors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(desc,
                      style: TextStyle(
                          color: badge > 0 ? AppColors.error : AppColors.grey,
                          fontSize: 13,
                          fontWeight: badge > 0 ? FontWeight.w600 : FontWeight.normal)),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios, color: AppColors.grey, size: 16),
          ],
        ),
      ),
    );
  }
}
