import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/labels.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/rider_avatar.dart';
import '../../../widgets/route_map_image.dart';
import '../../../widgets/route_waypoints_view.dart';
import '../providers/friendship_service.dart';
import '../providers/route_service.dart' show RouteService, routeListRefresh;
import '../providers/route_share_service.dart';

class RouteResultScreen extends StatefulWidget {
  final Map<String, dynamic> result;
  const RouteResultScreen({super.key, required this.result});

  @override
  State<RouteResultScreen> createState() => _RouteResultScreenState();
}

class _RouteResultScreenState extends State<RouteResultScreen> {
  bool _publishing        = false;
  bool _saving            = false;
  bool _refreshingWeather = false;
  bool _saved             = false;
  Map<String, dynamic>? _savedRoute;
  Map<String, dynamic>? _currentWeather;

  // Edición inline de título y descripción
  bool _editingTitle       = false;
  bool _editingDescription = false;
  late TextEditingController _titleCtrl;
  late TextEditingController _descCtrl;
  final _titleFocus = FocusNode();
  final _descFocus  = FocusNode();

  Map<String, dynamic> get _route => widget.result['route'] ?? {};

  /// Viene de las «Rutas moteras» (catálogo), no de la IA.
  bool get _isFromCatalog => _route['source_type'] == 'catalog';
  bool get _isImported => (_route['tags'] as List? ?? []).contains('importada');
  Map<String, dynamic>? get _weather     => _currentWeather ?? widget.result['weather'];
  Map<String, dynamic>? get _aiSummary   => widget.result['ai_summary'];
  List                  get _waypoints   => _route['waypoints'] ?? [];
  int?  get _routesRemaining             => widget.result['routes_remaining'];
  int?  get _fuelRangeKm                 => widget.result['fuel_range_km'];

  /// El aviso de "pediste parada y esta ruta no la lleva", con el motivo.
  ///
  /// El motivo lo calcula el servidor con las horas reales de Google y llega
  /// como código (`vuelve_antes` / `sin_sitio`) más las dos horas; la frase se
  /// escribe aquí, en el idioma del motero. Si no hay motivo, no hay aviso: la
  /// lista va vacía y no ocupa nada.
  List<Widget> _mealNotice(dynamic motivo, String clave, IconData icono, Color color) {
    if (motivo == null) return const [];

    final razon  = motivo['reason'] ?? 'sin_sitio';
    final vuelve = motivo['back_at'];
    final pedida = motivo['asked'] ?? '';

    // Sin hora de vuelta no se puede decir que vuelve antes, aunque el
    // servidor lo diga: se cae al motivo genérico.
    final texto = (razon == 'vuelve_antes' && vuelve != null)
        ? '$clave.early'.tr(args: [vuelve.toString(), pedida.toString()])
        : '$clave.none'.tr(args: [pedida.toString()]);

    return [
      _SectionHeader(icon: icono, label: '$clave.title'.tr(), color: color),
      const SizedBox(height: 8),
      _SuggestionCard(icon: icono, title: texto, subtitle: '', color: color),
      const SizedBox(height: 16),
    ];
  }

  /// Si para poder comer la ruta se ha desviado a un pueblo, decirlo.
  ///
  /// Pasa cuando a la hora de comer la ruta solo pasa por puertos y miradores,
  /// donde no hay un bar. El servidor busca el pueblo más cercano y lo mete en
  /// el recorrido, así que la ruta sale algo más larga y hay que contarlo: se
  /// enseña el número, como en el selector de puntos, porque "será más larga"
  /// no le sirve de nada a nadie.
  List<Widget> _detourNotice(String campo, IconData icono, Color color) {
    final desvios = _aiSummary?['meal_detour'];
    if (desvios is! List) return const [];

    final mio = desvios.cast<Map>().where((d) => d['campo'] == campo).toList();
    if (mio.isEmpty) return const [];

    return [
      _SuggestionCard(
        icon: Icons.alt_route,
        title: 'route_result.meal_detour'.tr(args: [
          (mio.first['location'] ?? '').toString(),
          // Los minutos, no los kilómetros: es lo que el motero nota y es la
          // unidad en la que se decide el desvío desde el 02-11-2026. En
          // carretera de montaña 20 km son 35 minutos y en llano 15.
          (mio.first['minutos'] ?? mio.first['km'] ?? 0).toString(),
        ]),
        subtitle: '',
        color: color,
      ),
      const SizedBox(height: 16),
    ];
  }

  /// Los sitios que anunciaba la tarjeta elegida y que la ruta no lleva.
  ///
  /// La ruta de una tarjeta se traza por los puntos de la tarjeta, así que esto
  /// sale casi siempre vacío. Sale cuando un punto no tenía carretera o hubo
  /// que quitarlo para que la ruta cupiera en lo pedido: la tarjeta es una
  /// promesa y, si no se cumple del todo, se dice cuál de las cosas no.
  List<Widget> _cardMissingNotice() {
    final faltan = _aiSummary?['card_missing'];
    if (faltan is! List || faltan.isEmpty) return const [];

    return [
      _SuggestionCard(
        icon: Icons.wrong_location_outlined,
        title: 'route_result.card_missing'.tr(
          args: [faltan.map((e) => '$e').join(', ')],
        ),
        subtitle: '',
        color: AppColors.cyan,
      ),
      const SizedBox(height: 16),
    ];
  }

  /// El aviso de que la ruta repite carretera.
  ///
  /// Norma 2. Solo llega aquí lo que pasa del tope y **no es un globo**: salir
  /// por un valle, dar la vuelta arriba y volver por la misma carretera es un
  /// solo tramo repetido y es una forma razonable de ruta, así que no se avisa.
  /// Lo que se avisa es la estrella: dos o más idas y vueltas.
  ///
  /// Se le dice porque el servidor ya ha intentado arreglarlo cortando el brazo
  /// y no ha podido: *«hay que intentar si se puede el anillo; si no se puede,
  /// pues como ahora»*.
  List<Widget> _repeatedRoadNotice() {
    final r = _aiSummary?['repeated_road'];
    if (r is! Map) return const [];

    return [
      _SuggestionCard(
        icon: Icons.u_turn_left,
        title: 'route_result.repeated_road'.tr(args: [
          (r['km'] ?? 0).toString(),
          (r['km_total'] ?? 0).toString(),
        ]),
        subtitle: 'route_result.repeated_road_hint'.tr(args: [
          (r['mayor_km'] ?? 0).toString(),
        ]),
        color: AppColors.cyan,
      ),
      const SizedBox(height: 16),
    ];
  }

  /// El aviso de que la ruta pisa camino sin asfaltar.
  ///
  /// Norma 20. Se le dice SIEMPRE, lleve las ruedas que lleve: *«una cosa es
  /// poder ir y otra que te pille de sorpresa a 200 km de casa»*. Melo lo vio
  /// porque conoce Huesca; el que va a Cáceres por primera vez necesita que se
  /// lo digamos nosotros.
  ///
  /// El servidor solo manda aquí lo que ha confirmado por mayoría de muestras
  /// contra el mapa, así que si aparece es que está, no que podría estar.
  List<Widget> _unpavedNotice() {
    final pistas = _aiSummary?['unpaved'];
    if (pistas is! List || pistas.isEmpty) return const [];

    final tramos = pistas.cast<Map>();
    final km = tramos.fold<double>(
      0, (suma, t) => suma + ((t['km'] as num?)?.toDouble() ?? 0));
    final mayor = tramos
        .map((t) => (t['km'] as num?)?.toDouble() ?? 0)
        .reduce((a, b) => a > b ? a : b);

    return [
      _SuggestionCard(
        icon: Icons.warning_amber_rounded,
        title: 'route_result.unpaved'.tr(args: [
          dec1(context, km),
          tramos.length.toString(),
        ]),
        subtitle: 'route_result.unpaved_hint'.tr(args: [
          dec1(context, mayor),
          (tramos.first['nombre'] ?? '').toString(),
        ]),
        color: AppColors.orange,
      ),
      const SizedBox(height: 16),
    ];
  }

  @override
  void initState() {
    super.initState();
    _currentWeather = widget.result['weather'];
    _titleCtrl = TextEditingController(text: _route['title'] ?? '');
    _descCtrl  = TextEditingController(text: _route['description'] ?? '');
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _titleFocus.dispose();
    _descFocus.dispose();
    super.dispose();
  }

  void _commitTitle() {
    final val = _titleCtrl.text.trim();
    if (val.isNotEmpty) {
      widget.result['route']['title'] = val;
    } else {
      _titleCtrl.text = _route['title'] ?? '';
    }
    setState(() => _editingTitle = false);
  }

  void _commitDescription() {
    widget.result['route']['description'] = _descCtrl.text.trim();
    setState(() => _editingDescription = false);
  }

  Map<String, dynamic> _buildFormData() =>
      Map<String, dynamic>.from(widget.result['form_data'] ?? {});

  // Actualizar clima
  bool _canRefreshWeather() {
    final date = _route['departure_date'];
    if (date == null) return true;
    final target = DateTime.parse(date);
    final today  = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    final diff   = target.difference(today).inDays;
    return diff <= 5;
  }

  Widget _buildWeatherCard() {
    if (_weather != null) return const SizedBox.shrink();
    final date = _route['departure_date'];
    if (date == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.greyDark),
      ),
      child: Row(children: [
        const Icon(Icons.cloud_off_outlined, color: AppColors.grey, size: 22),
        const SizedBox(width: 10),
        Expanded(child: Text(
          'planner.weather_forecast_notice'.tr(),
          style: const TextStyle(color: AppColors.grey, fontSize: 12, height: 1.4),
        )),
      ]),
    );
  }

  Future<void> _refreshWeather() async {
    setState(() => _refreshingWeather = true);
    final result = await RouteService.refreshWeather(
      _route['origin_lat'],
      _route['origin_lng'],
      date: _route['departure_date'],
      time: _route['departure_time'],
    );
    final wps = _route['waypoints'];
    final porPunto = wps is List
        ? await RouteService.refreshWaypointsWeather(wps,
            date: _route['departure_date'], time: _route['departure_time'])
        : const [];
    if (!mounted) return;
    setState(() {
      _refreshingWeather = false;
      if (result['weather'] != null) _currentWeather = result['weather'];
      if (wps is List && porPunto.length == wps.length) {
        for (var i = 0; i < wps.length; i++) {
          if (wps[i] is Map) wps[i]['weather'] = porPunto[i];
        }
      }
    });
    if (result['weather'] != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('route_result.weather_updated'.tr()),
        backgroundColor: Colors.green,
        duration: const Duration(seconds: 2),
      ));
    }
  }

  /// Guarda la ruta si todavia no lo esta. `true` = ya esta guardada.
  ///
  /// Decidido el 04-11-2026: la ruta se guarda cuando el motero ELIGE una de las
  /// tres opciones del cuadro —guardar para mi, compartir con amigos o publicar—,
  /// y no antes. Hasta entonces el boton de compartir guardaba al abrir el
  /// cuadro, sin preguntar: quien lo cerraba sin elegir nada se encontraba con la
  /// ruta guardada (privada) sin saberlo. Se vio en el movil: dos copias del
  /// Anillo del Moncayo que nadie habia decidido guardar.
  ///
  /// Las tres opciones pasan por aqui, asi que guardar es siempre lo mismo y el
  /// aviso de «ruta sin guardar» al salir sigue siendo cierto.
  Future<bool> _ensureSaved() async {
    if (_saved && _savedRoute != null) return true;
    if (_saving) return false;

    setState(() => _saving = true);
    final saveData = Map<String, dynamic>.from(widget.result['_save_data'] ?? {});
    saveData['title']       = _route['title'];
    saveData['description'] = _route['description'];
    final result = await RouteService.saveRoute(saveData);
    if (!mounted) return false;
    setState(() => _saving = false);

    if (result['error'] != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result['error']), backgroundColor: AppColors.error));
      return false;
    }

    setState(() { _saved = true; _savedRoute = result['route']; });
    routeListRefresh.value++;
    return true;
  }

  // Opcion 1 del cuadro: guardar para mi, privada.
  Future<void> _saveOnly() async {
    if (!await _ensureSaved()) return;
    if (!mounted) return;
    _showSaveResult();
  }
  void _showSaveResult() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.check_circle, color: Colors.green, size: 64),
          const SizedBox(height: 16),
          Text('route_result.saved_title'.tr(),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.white, fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text('route_result.saved_body'.tr(),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.grey, fontSize: 13)),
        ]),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              context.go('/rider/route-generator', extra: _buildFormData());
            },
            child: Text('route_result.generate_another'.tr(),
                style: const TextStyle(color: AppColors.grey)),
          ),
          ElevatedButton(
            onPressed: () { Navigator.pop(ctx); context.go('/rider/my-routes'); },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.orange,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text('route_result.view_my_routes'.tr(),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  // Guardar y luego compartir

  // Compartir (usa _savedRoute que ya tiene ID)
  Future<void> _shareWithFriends(List<int> selectedFriendIds) async {
    // Compartir tambien es elegir: se guarda en este momento, no antes.
    if (!await _ensureSaved()) return;
    if (!mounted) return;
    final routeId = _savedRoute?['id'] ?? _route['id'];
    if (routeId == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('route_result.error_no_id'.tr()), backgroundColor: AppColors.error));
      return;
    }
    setState(() => _publishing = true);
    final result = await RouteShareService.share(routeId, visibility: 'friends', friendIds: selectedFriendIds);
    if (!mounted) return;
    setState(() => _publishing = false);
    _showShareResult(result);
  }

  Future<void> _sharePublic() async {
    if (!await _ensureSaved()) return;
    if (!mounted) return;
    final routeId = _savedRoute?['id'] ?? _route['id'];
    if (routeId == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('route_result.error_no_id'.tr()), backgroundColor: AppColors.error));
      return;
    }
    setState(() => _publishing = true);
    final result = await RouteShareService.share(routeId, visibility: 'public');
    if (!mounted) return;
    setState(() => _publishing = false);
    _showShareResult(result);
  }

  void _showShareResult(Map<String, dynamic> result) {
    if (result['error'] != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result['error']), backgroundColor: AppColors.error),
      );
      return;
    }

    // Dialog de confirmación con acciones
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.check_circle, color: Colors.green, size: 64),
          const SizedBox(height: 16),
          Text(
            result['message'] ?? 'route_result.shared_title'.tr(),
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.white, fontSize: 16, fontWeight: FontWeight.w700),
          ),
          if ((result['notified_count'] ?? 0) > 0) ...[  
            const SizedBox(height: 8),
            Text(
              'route_result.riders_notified'
                  .plural(result['notified_count'] as int),
              style: const TextStyle(color: AppColors.grey, fontSize: 13),
            ),
          ],
        ]),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              context.go('/rider/route-generator', extra: _buildFormData()..['origin'] = _route['origin']);
            },
            child: Text('route_result.generate_another'.tr(),
                style: const TextStyle(color: AppColors.grey)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              context.go('/rider/my-routes');
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.orange,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text('route_result.view_my_routes'.tr(),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  void _showShareDialog() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => _ShareBottomSheet(
        onShareFriends: (friendIds) => _shareWithFriends(friendIds),
        onSharePublic:  () => _sharePublic(),
        onSaveOnly:     () => _saveOnly(),
      ),
    );
  }

  Future<void> _openInGoogleMaps() async {
    final url = _route['google_maps_url'];
    if (url == null) return;
    try {
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        await launchUrl(uri, mode: LaunchMode.platformDefault);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('route_result.error_open_maps'
                  .tr(namedArgs: {'error': '$e'})),
              backgroundColor: AppColors.error));
      }
    }
  }

  Widget _buildDayWarning() {
    final distKm = ((_route['distance_km'] ?? 0) as num).toDouble();
    final hours  = ((_route['duration_minutes'] ?? 0) as num).toDouble() / 60;
    if (distKm <= 500 && hours <= 8) return const SizedBox.shrink();
    final bool critical = distKm > 700 || hours > 12;
    final color = critical ? AppColors.error : AppColors.gold;
    final icon  = critical ? Icons.warning_rounded : Icons.info_outline;
    final message = critical
        ? 'route_result.warn_very_long'.tr(namedArgs: {'km': '${distKm.toInt()}', 'h': dec1(context, hours)})
        : 'route_result.warn_long'.tr(namedArgs: {'km': '${distKm.toInt()}', 'h': dec1(context, hours)});

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(message,
              style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w600))),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _ActionBtn(label: 'route_result.regenerate_shorter'.tr(), icon: Icons.auto_awesome, color: color,
              onTap: () => context.go('/rider/route-generator', extra: {..._buildFormData(), 'duration_mode': 'ai'}))),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(child: _ActionBtn(label: 'Limitar a 6 horas', icon: Icons.access_time, color: AppColors.cyan,
              onTap: () => context.go('/rider/route-generator', extra: {..._buildFormData(), 'duration_mode': 'hours', 'hours': 6}))),
          const SizedBox(width: 8),
          Expanded(child: _ActionBtn(label: 'Limitar a 350 km', icon: Icons.speed, color: AppColors.orange,
              onTap: () => context.go('/rider/route-generator', extra: {..._buildFormData(), 'duration_mode': 'km', 'km': 350}))),
        ]),
      ]),
    );
  }

  /// Salir de la pantalla con la ruta SIN guardar.
  ///
  /// Decidido el 04-11-2026. Hasta hoy no avisaba de nada: la ruta solo existe en
  /// la base cuando se pulsa uno de los dos botones que guardan («Guardar y
  /// compartir» o el icono de compartir), asi que quien generaba una ruta —unos 15
  /// centavos de IA y Google— o la repetia y se iba con la flecha o el gesto de
  /// atras la perdia sin enterarse. Le paso con «Repetir»: puso la fecha, pulso el
  /// «Guardar» del dialogo, vio la ruta y salio, y la ruta no estaba por ningun
  /// lado.
  ///
  /// Mientras se esta guardando no se sale: que acabe.
  Future<void> _confirmExit() async {
    if (_saving) return;

    if (_saved) {
      _leave();
      return;
    }

    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('route_result.leave_title'.tr(),
            style: const TextStyle(color: AppColors.white, fontSize: 18)),
        content: Text('route_result.leave_body'.tr(),
            style: const TextStyle(color: AppColors.grey, fontSize: 14, height: 1.4)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('route_result.leave_stay'.tr(),
                style: const TextStyle(color: AppColors.cyan)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('route_result.leave_exit'.tr(),
                style: const TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );

    if (leave == true && mounted) _leave();
  }

  void _leave() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/rider/home');
    }
  }

  /// La fecha de salida en el idioma de la app («vie 5 dic 2026»), no el «2026-12-05» del servidor.
  String _dateLabel(dynamic date) {
    try {
      return DateFormat('EEE d MMM y', context.locale.languageCode).format(DateTime.parse('$date'));
    } catch (_) {
      return '$date';
    }
  }

  @override
  Widget build(BuildContext context) {
    // `canPop` solo vale cuando la ruta ya esta guardada: antes, el gesto de atras
    // y el boton del sistema pasan por el aviso. `Navigator.pop` directo no se
    // intercepta, y por eso `_leave` puede salir sin volver a preguntar.
    return PopScope(
      canPop: _saved,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmExit();
      },
      child: _buildScaffold(context),
    );
  }

  Widget _buildScaffold(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: AppColors.white),
          onPressed: _confirmExit,
        ),
        title: Text('route_result.title'.tr(),
            style: const TextStyle(color: AppColors.white, fontWeight: FontWeight.w700)),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_outlined, color: AppColors.orange),
            onPressed: _showShareDialog,
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Header
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft, end: Alignment.bottomRight,
                colors: [AppColors.orange.withValues(alpha: 0.3), AppColors.surface],
              ),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(
                  _isImported
                      ? Icons.download_outlined
                      : (_isFromCatalog ? Icons.landscape_outlined : Icons.auto_awesome),
                  color: AppColors.orange, size: 16),
                const SizedBox(width: 6),
                Text(
                  _isImported
                      ? 'route_result.imported_from_maps'.tr()
                      : (_isFromCatalog
                          // Una ruta de las «Rutas moteras» no la ha generado la IA: es de
                          // GastroRouteAI o de un motero.
                          ? 'route_result.from_catalog'.tr(namedArgs: {
                              'source': '${_route['catalog_source_label'] ?? 'GastroRouteAI'}'
                            })
                          : 'route_result.generated_by_ai'.tr()),
                  style: const TextStyle(color: AppColors.orange, fontSize: 12, fontWeight: FontWeight.w600)),
                const Spacer(),
                if (_routesRemaining != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: AppColors.greyDark, borderRadius: BorderRadius.circular(10)),
                    child: Text((_routesRemaining == 1 ? 'route_result.routes_remaining_one' : 'route_result.routes_remaining').tr(args: ['$_routesRemaining']),
                        style: const TextStyle(color: AppColors.grey, fontSize: 11)),
                  ),
              ]),
              // Fecha de salida si existe
              if (_route['departure_date'] != null) ...[  
                const SizedBox(height: 6),
                Row(children: [
                  const Icon(Icons.event, color: AppColors.cyan, size: 14),
                  const SizedBox(width: 6),
                  Text(_dateLabel(_route['departure_date']),
                      style: const TextStyle(color: AppColors.cyan, fontWeight: FontWeight.w700, fontSize: 13)),
                  if (_route['departure_time'] != null) ...[  
                    const SizedBox(width: 10),
                    const Icon(Icons.schedule, color: AppColors.cyan, size: 13),
                    const SizedBox(width: 4),
                    Text('route_detail.departure_at'.tr(namedArgs: {'time': '${_route['departure_time']}'}),
                        style: const TextStyle(color: AppColors.cyan, fontSize: 13, fontWeight: FontWeight.w600)),
                  ],
                ]),
              ],
              const SizedBox(height: 12),

              // Título editable
              GestureDetector(
                onTap: () {
                  setState(() { _editingTitle = true; _editingDescription = false; });
                  Future.microtask(() => _titleFocus.requestFocus());
                },
                child: _editingTitle
                    ? TextField(
                        controller: _titleCtrl,
                        focusNode: _titleFocus,
                        style: const TextStyle(color: AppColors.white, fontSize: 22, fontWeight: FontWeight.w800),
                        maxLines: 2,
                        decoration: const InputDecoration(
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                          border: UnderlineInputBorder(borderSide: BorderSide(color: AppColors.orange)),
                          focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: AppColors.orange, width: 2)),
                        ),
                        onSubmitted: (_) => _commitTitle(),
                        onTapOutside: (_) => _commitTitle(),
                      )
                    : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(
                          child: Text(_route['title'] ?? '',
                              style: const TextStyle(color: AppColors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                        ),
                        const SizedBox(width: 6),
                        const Icon(Icons.edit, color: AppColors.greyDark, size: 14),
                      ]),
              ),

              const SizedBox(height: 8),

              // Descripción editable
              GestureDetector(
                onTap: () {
                  setState(() { _editingDescription = true; _editingTitle = false; });
                  Future.microtask(() => _descFocus.requestFocus());
                },
                child: _editingDescription
                    ? TextField(
                        controller: _descCtrl,
                        focusNode: _descFocus,
                        style: const TextStyle(color: AppColors.grey, fontSize: 13, height: 1.5),
                        maxLines: 5,
                        decoration: const InputDecoration(
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                          border: UnderlineInputBorder(borderSide: BorderSide(color: AppColors.greyDark)),
                          focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: AppColors.orange)),
                        ),
                        onTapOutside: (_) => _commitDescription(),
                      )
                    : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(
                          child: Text(_route['description'] ?? '',
                              style: const TextStyle(color: AppColors.grey, fontSize: 13, height: 1.5)),
                        ),
                        const SizedBox(width: 6),
                        const Icon(Icons.edit, color: AppColors.greyDark, size: 14),
                      ]),
              ),
            ]),
          ),

          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // Stats
              Row(children: [
                _StatBadge(icon: Icons.route, label: '${_route['distance_km']} km', color: AppColors.orange),
                const SizedBox(width: 8),
                _StatBadge(icon: Icons.access_time,
                    label: '${dec1(context, (_route['duration_minutes'] ?? 0) / 60)} h',
                    color: AppColors.cyan),
                const SizedBox(width: 8),
                _StatBadge(icon: Icons.terrain, label: paceLabel(_route['difficulty']), color: AppColors.gold),
              ]),

              _buildDayWarning(),

              const SizedBox(height: 16),

              // Clima: aviso si no hay previsión, o datos si los hay
              _buildWeatherCard(),
              if (_weather != null) ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.greyDark),
                  ),
                  child: Row(children: [
                    _WeatherIcon(weather: _weather, size: 28),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${_weather!['temp']?.toStringAsFixed(0)}°C · ${_weather!['description']}',
                          style: const TextStyle(color: AppColors.white, fontWeight: FontWeight.w600)),
                      if (_weather!['humidity'] != null)
                        Text('route_result.wind_humidity'.tr(namedArgs: {'wind': dec1(context, _weather!['wind_speed']), 'hum': '${_weather!['humidity']}'}),
                            style: const TextStyle(color: AppColors.grey, fontSize: 12))
                      else
                        Text(_weather!['temp_min'] == null || _weather!['temp_max'] == null
                            ? 'route_result.wind_only'.tr(namedArgs: {'wind': dec1(context, _weather!['wind_speed'])})
                            : 'route_result.wind_range'.tr(namedArgs: {'wind': dec1(context, _weather!['wind_speed']), 'min': '${(_weather!['temp_min'] as num).round()}', 'max': '${(_weather!['temp_max'] as num).round()}'}),
                            style: const TextStyle(color: AppColors.grey, fontSize: 12)),
                    ])),
                    // Botón actualizar solo si la fecha está dentro de los próximos 5 días o no hay fecha
                    if (_canRefreshWeather()) GestureDetector(
                      onTap: _refreshingWeather ? null : _refreshWeather,
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.cyan.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.cyan.withValues(alpha: 0.3)),
                        ),
                        child: _refreshingWeather
                            ? const SizedBox(width: 16, height: 16,
                                child: CircularProgressIndicator(color: AppColors.cyan, strokeWidth: 2))
                            : const Icon(Icons.refresh, color: AppColors.cyan, size: 18),
                      ),
                    ),
                    if (_aiSummary?['best_departure_time'] != null) ...[
                      const SizedBox(width: 8),
                      Column(children: [
                        Text('route_result.departure'.tr(),
                            style: const TextStyle(color: AppColors.grey, fontSize: 11)),
                        Text(_aiSummary!['best_departure_time'],
                            style: const TextStyle(color: AppColors.cyan, fontWeight: FontWeight.w700, fontSize: 16)),
                      ]),
                    ],
                  ]),
                ),
                const SizedBox(height: 16),
              ],

              // Autonomía
              if (_fuelRangeKm != null) ...[
                Builder(builder: (context) {
                  final fuelStops = List<num>.from(_aiSummary?['fuel_stops'] ?? []);
                  final distKm = (_route['distance_km'] ?? 0) as num;
                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: distKm > _fuelRangeKm!
                            ? AppColors.error.withValues(alpha: 0.5) : AppColors.greyDark),
                    ),
                    child: Row(children: [
                      Icon(Icons.local_gas_station,
                          color: distKm > _fuelRangeKm! ? AppColors.error : AppColors.grey, size: 24),
                      const SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('route_result.autonomy'.tr(args: ['$_fuelRangeKm']),
                            style: const TextStyle(color: AppColors.white, fontWeight: FontWeight.w600)),
                        if (fuelStops.isNotEmpty)
                          Text(
                            fuelStops.length == 1
                                ? 'Necesitas 1 parada (aprox. ${fuelStops[0]} km)'
                                : 'Necesitas ${fuelStops.length} paradas: ${fuelStops.map((k) => '${k}km').join(', ')}',
                            style: const TextStyle(color: AppColors.error, fontSize: 12),
                          ),
                      ])),
                    ]),
                  );
                }),
                const SizedBox(height: 16),
              ],

              // Mapa del recorrido. La ruta aún no está guardada, así que se
              // pide por vista previa mandando la polilínea que devolvió la
              // generación, no por id.
              if (_route['polyline'] != null) ...[
                RouteMapImage(
                  title: 'route_detail.route_map'.tr(),
                  loader: () => RouteService.mapPreview(
                    _route['polyline'].toString(),
                    List<Map<String, dynamic>>.from(_waypoints),
                  ),
                ),
                const SizedBox(height: 24),
              ],

              // Waypoints
              Text('route_result.waypoints'.tr(),
                  style: const TextStyle(color: AppColors.white, fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              // Se usa el widget compartido, el mismo que el detalle de ruta.
              // Antes esta pantalla tenía su propia copia del listado, y por
              // eso el arreglo de la salida y la llegada solo surtió efecto en
              // una de las dos: aquí seguía anunciando que la ruta empezaba en
              // el primer punto intermedio.
              RouteWaypointsView(
                route: _route,
                weather: _weather,
                aiSummary: _aiSummary,
                // Si el servidor devolvió la parada, es que se pidió. Antes
                // esto dependía de `form_data`, un bloque que solo rellena el
                // formulario antiguo: generando desde el asistente la parada
                // venía en la ruta y no se enseñaba en ninguna parte.
                showLunch: _route['lunch_stop'] != null,
                showDinner: _route['dinner_stop'] != null,
              ),

              const SizedBox(height: 24),

              // Almuerzo - solo si se pidió
              if (_route['lunch_stop'] != null) ...[
                _SectionHeader(icon: Icons.restaurant_outlined,
                    label: 'route_result.lunch_stop'.tr(), color: AppColors.orange),
                const SizedBox(height: 8),
                _SuggestionCard(icon: Icons.restaurant_outlined,
                    title: _route['lunch_stop']['location'] ?? '',
                    subtitle: _route['lunch_stop']['suggestion'] ?? '',
                    badge: _route['lunch_stop']['estimated_time'], color: AppColors.orange),
                const SizedBox(height: 16),
                ..._detourNotice('lunch_stop', Icons.alt_route, AppColors.orange),
              ],

              // Y si pidió parada y no hay, por qué no hay.
              //
              // Casi siempre es que la ruta vuelve antes de la hora de comer:
              // cuatro horas saliendo a las nueve son las trece en casa. Sin
              // decirlo, el motero marca "parar a almorzar" y no ve nada, que
              // desde la ficha no se distingue de un olvido nuestro.
              ..._mealNotice(_aiSummary?['lunch_skipped'],
                  'route_result.no_lunch', Icons.no_meals_outlined, AppColors.orange),

              // Comer - solo si se pidió
              if (_route['dinner_stop'] != null) ...[
                _SectionHeader(icon: Icons.dinner_dining,
                    label: 'route_result.dinner_stop'.tr(), color: AppColors.cyan),
                const SizedBox(height: 8),
                _SuggestionCard(icon: Icons.dinner_dining,
                    title: _route['dinner_stop']['location'] ?? '',
                    subtitle: _route['dinner_stop']['suggestion'] ?? '',
                    badge: _route['dinner_stop']['estimated_time'], color: AppColors.cyan),
                const SizedBox(height: 16),
                ..._detourNotice('dinner_stop', Icons.alt_route, AppColors.cyan),
              ],

              ..._mealNotice(_aiSummary?['dinner_skipped'],
                  'route_result.no_dinner', Icons.no_meals_outlined, AppColors.cyan),

              // Y si la ruta pisa camino sin asfaltar, que lo sepa antes de
              // salir y no a 200 km de casa (norma 20).
              ..._unpavedNotice(),

              // Y si repite carretera de verdad (no un globo), tambien.
              ..._cardMissingNotice(),
              ..._repeatedRoadNotice(),

              // Tags
              if ((_route['tags'] as List? ?? []).map(tagLabel).whereType<String>().isNotEmpty) ...[
                Wrap(
                  spacing: 8, runSpacing: 8,
                  children: (_route['tags'] as List).map(tagLabel).whereType<String>().map((tag) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppColors.cyan.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.cyan.withValues(alpha: 0.3)),
                    ),
                    child: Text(tag, style: const TextStyle(color: AppColors.cyan, fontSize: 12)),
                  )).toList(),
                ),
                const SizedBox(height: 24),
              ],

              // Botones
              ElevatedButton(
                onPressed: _openInGoogleMaps,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.cyan,
                  minimumSize: const Size(double.infinity, 52),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Icon(Icons.map, color: Colors.white, size: 20),
                  const SizedBox(width: 8),
                  Text('route_result.open_maps'.tr(),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                ]),
              ),

              const SizedBox(height: 12),

              OutlinedButton(
                onPressed: (_publishing || _saving) ? null : _showShareDialog,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 52),
                  side: const BorderSide(color: AppColors.orange),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: (_publishing || _saving)
                    ? const SizedBox(width: 20, height: 20,
                        child: CircularProgressIndicator(color: AppColors.orange, strokeWidth: 2))
                    : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(_saved ? Icons.share_outlined : Icons.save_outlined,
                            color: AppColors.orange, size: 20),
                        const SizedBox(width: 8),
                        Text(_saved ? 'route_result.share_action'.tr() : 'route_result.save_or_share'.tr(),
                            style: const TextStyle(color: AppColors.orange, fontWeight: FontWeight.w700)),
                      ]),
              ),

              const SizedBox(height: 32),
            ]),
          ),
        ]),
      ),
    );
  }

}

// Bottom sheet compartir con selección de amigos
class _ShareBottomSheet extends StatefulWidget {
  final Function(List<int>) onShareFriends;
  final VoidCallback onSharePublic;
  final VoidCallback onSaveOnly;
  const _ShareBottomSheet({
    required this.onShareFriends,
    required this.onSharePublic,
    required this.onSaveOnly,
  });

  @override
  State<_ShareBottomSheet> createState() => _ShareBottomSheetState();
}

class _ShareBottomSheetState extends State<_ShareBottomSheet> {
// 0 = menu principal, 1 = seleccionar amigos
int _step = 0;
List<Map<String, dynamic>> _friends = [];
Set<int> _selected = {};
  bool _loading = false;
bool _shareAll = false;

Future<void> _loadFriends() async {
setState(() { _loading = true; });
  final result = await FriendshipService.getFriends();
    if (!mounted) return;
  setState(() {
  _friends = List<Map<String, dynamic>>.from(result['friends'] ?? []);
  _loading = false;
  _step = 1;
});
}

@override
  Widget build(BuildContext context) {
  return SafeArea(
    child: SingleChildScrollView(
    padding: EdgeInsets.only(
    left: 24, right: 24, top: 24,
    bottom: MediaQuery.of(context).viewInsets.bottom + 24,
),
child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
    // Handle
    Center(child: Container(width: 40, height: 4,
      decoration: BoxDecoration(color: AppColors.greyDark, borderRadius: BorderRadius.circular(2)))),
const SizedBox(height: 20),

if (_step == 0) ..._buildMainMenu(),
if (_step == 1) ..._buildFriendSelector(),
        ]),
),
);
}

List<Widget> _buildMainMenu() => [
Text('route_result.what_to_do'.tr(),
style: const TextStyle(color: AppColors.white, fontSize: 18, fontWeight: FontWeight.w700)),
const SizedBox(height: 20),

// Opción 1 — Guardar para mí
_OptionCard(
icon: Icons.lock_outline,
color: AppColors.grey,
title: 'route_detail.save_for_me'.tr(),
desc: 'route_detail.save_for_me_desc'.tr(),
onTap: () {
Navigator.pop(context);
widget.onSaveOnly();
},
),
const SizedBox(height: 12),

// Opción 2 — Compartir con amigos
_OptionCard(
icon: Icons.people_outlined,
color: AppColors.cyan,
title: 'route_result.share_friends'.tr(),
desc: 'route_result.share_friends_desc'.tr(),
onTap: _loadFriends,
trailing: _loading
          ? const SizedBox(width: 18, height: 18,
    child: CircularProgressIndicator(color: AppColors.cyan, strokeWidth: 2))
          : const Icon(Icons.arrow_forward_ios, color: AppColors.cyan, size: 14),
),
const SizedBox(height: 12),

// Opción 3 — Publicar para todos
_OptionCard(
icon: Icons.public,
color: AppColors.orange,
title: 'route_result.share_public'.tr(),
desc: 'route_result.share_public_desc'.tr(),
onTap: () {
Navigator.pop(context);
widget.onSharePublic();
},
),
const SizedBox(height: 8),
];

List<Widget> _buildFriendSelector() => [
Row(children: [
GestureDetector(
onTap: () => setState(() => _step = 0),
child: const Icon(Icons.arrow_back_ios, color: AppColors.grey, size: 18),
      ),
const SizedBox(width: 8),
Text('route_detail.select_friends'.tr(),
style: TextStyle(color: AppColors.white, fontSize: 17, fontWeight: FontWeight.w700)),
const Spacer(),
if (_friends.isNotEmpty)
GestureDetector(
onTap: () => setState(() {
if (_shareAll) { _selected.clear(); _shareAll = false; }
else { _selected = _friends.map((f) => f['user_id'] as int).toSet(); _shareAll = true; }
}),
child: Text(_shareAll ? 'route_detail.deselect_all'.tr() : 'route_detail.select_all'.tr(),
style: const TextStyle(color: AppColors.grey, fontSize: 12)),
),
]),
const SizedBox(height: 16),

if (_friends.isEmpty)
Padding(
padding: const EdgeInsets.all(16),
child: Column(mainAxisSize: MainAxisSize.min, children: [
Text('route_result.no_friends'.tr(),
style: const TextStyle(color: AppColors.grey)),
const SizedBox(height: 8),
// Sin amigos no hay a quién mandarla: que pueda ir a buscarlos desde aquí.
TextButton.icon(
onPressed: () {
final r = GoRouter.of(context);
Navigator.pop(context);
r.push('/rider/friends/search');
},
icon: const Icon(Icons.person_search_outlined, size: 18, color: AppColors.cyan),
label: Text('friends_screen.search_riders'.tr(), style: const TextStyle(color: AppColors.cyan)),
),
]),
)
else
SizedBox(
height: 300,
child: ListView.builder(
itemCount: _friends.length,
itemBuilder: (ctx, i) {
final f   = _friends[i];
final uid = f['user_id'] as int;
final chk = _selected.contains(uid);
final name = '${f['first_name'] ?? ''} ${f['last_name'] ?? ''}'.trim();
return ListTile(
contentPadding: EdgeInsets.zero,
leading: RiderAvatar(avatarUrl: f['avatar_url'],
level: f['experience_level'] ?? 'novato', size: 44),
title: Text(name.isNotEmpty ? name : f['nickname'] ?? '',
style: const TextStyle(color: AppColors.white, fontWeight: FontWeight.w600)),
subtitle: f['nickname'] != null
? Text('@${f['nickname']}',
style: const TextStyle(color: AppColors.orange, fontSize: 12))
: null,
trailing: Checkbox(
value: chk,
activeColor: AppColors.cyan,
side: const BorderSide(color: AppColors.grey),
onChanged: (_) => setState(() {
if (chk) {
  _selected.remove(uid);
} else {
  _selected.add(uid);
}
}),
),
              onTap: () => setState(() {
      if (chk) {
        _selected.remove(uid);
      } else {
        _selected.add(uid);
      }
              }),
          );
        },
      ),
  ),

const SizedBox(height: 12),
  ElevatedButton(
    onPressed: _selected.isEmpty ? null : () {
      final ids = _selected.toList();
      Navigator.pop(context);
      widget.onShareFriends(ids);
    },
    style: ElevatedButton.styleFrom(
    backgroundColor: AppColors.cyan,
minimumSize: const Size(double.infinity, 48),
shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
  ),
    child: Text(
      _selected.isEmpty
            ? 'route_result.pick_one_friend'.tr()
          : (_selected.length == 1
              ? 'route_result.share_with_one'.tr()
              : 'route_result.share_with_many'.tr(namedArgs: {'n': '${_selected.length}'})),
style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
),
),
const SizedBox(height: 8),
];
}

// Widgets auxiliares
class _OptionCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String desc;
  final VoidCallback onTap;
  final Widget? trailing;

  const _OptionCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.desc,
    required this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(children: [
          Container(
            width: 42, height: 42,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(
                color: color, fontWeight: FontWeight.w700, fontSize: 14)),
            const SizedBox(height: 3),
            Text(desc, style: const TextStyle(
                color: AppColors.grey, fontSize: 12, height: 1.3)),
          ])),
          const SizedBox(width: 8),
          trailing ?? Icon(Icons.arrow_forward_ios, color: color, size: 14),
        ]),
      ),
    );
  }
}

class _ActionBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  const _ActionBtn({required this.label, required this.icon, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, color: color, size: 13),
          const SizedBox(width: 5),
          Flexible(child: Text(label, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600))),
        ]),
      ),
    );
  }
}

class _WeatherIcon extends StatelessWidget {
  final Map<String, dynamic>? weather;
  final double size;
  const _WeatherIcon({this.weather, this.size = 14});

  IconData get _icon {
    if (weather == null) return Icons.wb_sunny_outlined;
    final d = (weather!['description'] ?? '').toLowerCase();
    if (d.contains('tormenta') || d.contains('storm'))  return Icons.thunderstorm_outlined;
    if (d.contains('lluvia') || d.contains('rain') || d.contains('drizzle')) return Icons.umbrella_outlined;
    if (d.contains('nieve') || d.contains('snow'))      return Icons.ac_unit;
    if (d.contains('niebla') || d.contains('fog') || d.contains('mist')) return Icons.foggy;
    if (d.contains('muy nuboso') || d.contains('overcast') || d.contains('broken')) return Icons.cloud;
    if (d.contains('nubes') || d.contains('nublado') || d.contains('clouds') ||
        d.contains('parcial') || d.contains('scattered') || d.contains('few')) {
      return Icons.wb_cloudy_outlined;
    }
    return Icons.wb_sunny_outlined;
  }

  Color get _color {
    if (weather == null) return AppColors.gold;
    final d = (weather!['description'] ?? '').toLowerCase();
    if (d.contains('tormenta') || d.contains('storm'))  return AppColors.error;
    if (d.contains('lluvia') || d.contains('rain'))     return AppColors.cyan;
    if (d.contains('nieve') || d.contains('snow'))      return Colors.lightBlue;
    if (d.contains('muy nuboso') || d.contains('overcast')) return AppColors.grey;
    if (d.contains('nubes') || d.contains('clouds'))    return const Color(0xFFAAAAAA);
    return AppColors.gold;
  }

  @override
  Widget build(BuildContext context) {
    if (weather == null) return const SizedBox.shrink();
    final temp = weather!['temp'];
    final tempStr = temp != null ? '${temp.toStringAsFixed(0)}°' : '';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: _color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8),
          border: Border.all(color: _color.withValues(alpha: 0.3))),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(_icon, color: _color, size: size),
        if (tempStr.isNotEmpty) ...[
          const SizedBox(width: 3),
          Text(tempStr, style: TextStyle(color: _color, fontSize: size - 3, fontWeight: FontWeight.w600)),
        ],
      ]),
    );
  }
}

class _StatBadge extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  const _StatBadge({required this.icon, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color.withValues(alpha: 0.3))),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, color: color, size: 16),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
        ]),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  const _SectionHeader({required this.icon, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Icon(icon, color: color, size: 18),
      const SizedBox(width: 8),
      Text(label, style: TextStyle(color: color, fontSize: 15, fontWeight: FontWeight.w700)),
    ]);
  }
}

class _SuggestionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String? badge;
  final Color color;
  const _SuggestionCard({required this.icon, required this.title, required this.subtitle,
      required this.color, this.badge});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.25))),
      child: Row(children: [
        Icon(icon, color: color, size: 22),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 14)),
          if (subtitle.isNotEmpty) Text(subtitle, style: const TextStyle(color: AppColors.grey, fontSize: 12)),
        ])),
        if (badge != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(10)),
            child: Text(badge!, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
          ),
      ]),
    );
  }
}
