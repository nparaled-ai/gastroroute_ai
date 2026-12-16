import 'dart:async';
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../core/theme/app_theme.dart';
import '../providers/route_tracking_service.dart';
import '../../../widgets/mapa_vivo.dart';

/// Mapa en directo con los apuntados que ruedan la misma ruta y comparten su posición.
///
/// Se consulta cada 10 s y cada punto se desliza hasta su nueva posición. Solo ves a los demás si tú también compartes (reciprocidad), y cada uno
/// desaparece al pasar 20 minutos sin posición nueva (lo decide el servidor).
class RouteGroupMapScreen extends StatefulWidget {
  final int routeId;
  final String title;

  const RouteGroupMapScreen({super.key, required this.routeId, required this.title});

  @override
  State<RouteGroupMapScreen> createState() => _RouteGroupMapScreenState();
}

class _RouteGroupMapScreenState extends State<RouteGroupMapScreen> {
  GoogleMapController? _map;
  Timer? _timer;

  bool _loading = true;
  bool _failed = false;
  bool _sharing = true;
  bool _framed = false;
  List<Map<String, dynamic>> _riders = [];

  static const _every = Duration(seconds: 10);
  static const _frameEvery = Duration(milliseconds: 200);

  /// Dónde se pinta cada motero ahora, y entre qué dos puntos se está deslizando.
  final Map<int, LatLng> _shown = {};
  final Map<int, LatLng> _from = {};
  final Map<int, LatLng> _to = {};
  final Map<String, BitmapDescriptor> _icons = {};
  DateTime _moveStarted = DateTime.now();
  Timer? _mover;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(_every, (_) => _load());
    _mover = Timer.periodic(_frameEvery, (_) => _step());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _mover?.cancel();
    _map?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final data = await RouteTrackingService.getLive(widget.routeId);
    if (!mounted) return;
    for (final r in (data?['riders'] as List? ?? [])) {
      await _buildIcon(_nameOf(r as Map));
    }
    if (!mounted) return;

    setState(() {
      _loading = false;
      _failed = data == null;
      if (data != null) {
        _sharing = data['sharing'] == true;
        _riders = List<Map<String, dynamic>>.from(
            (data['riders'] as List? ?? []).map((r) => Map<String, dynamic>.from(r as Map)));
        _retarget();
      }
    });

    if (!_framed && _riders.isNotEmpty) {
      _framed = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _frame());
    } else {
      await _followIfOut();
    }
  }

  String _nameOf(Map r) => (r['nickname'] as String?) ?? '—';

  LatLng _posOf(Map r) => LatLng((r['lat'] as num).toDouble(), (r['lng'] as num).toDouble());

  void _retarget() {
    final ids = <int>{};
    for (final r in _riders) {
      final id = (r['user_id'] as num).toInt();
      ids.add(id);
      final target = _posOf(r);
      _from[id] = _shown[id] ?? target;
      _shown[id] ??= target;
      _to[id] = target;
    }
    for (final m in [_shown, _from, _to]) {
      m.removeWhere((id, _) => !ids.contains(id));
    }
    _moveStarted = DateTime.now();
  }

  void _step() {
    if (!mounted) return;
    final t = (DateTime.now().difference(_moveStarted).inMilliseconds / _every.inMilliseconds)
        .clamp(0.0, 1.0);
    var moved = false;
    for (final id in _to.keys) {
      final a = _from[id]!, b = _to[id]!;
      final p = LatLng(a.latitude + (b.latitude - a.latitude) * t,
          a.longitude + (b.longitude - a.longitude) * t);
      if (p != _shown[id]) {
        _shown[id] = p;
        moved = true;
      }
    }
    if (moved) setState(() {});
  }

  /// Si alguien se ha salido de lo que se ve, se vuelve a encuadrar a todos.
  Future<void> _followIfOut() async {
    final map = _map;
    if (map == null || _riders.isEmpty) return;
    final visible = await map.getVisibleRegion();
    if (mounted && _riders.any((r) => !visible.contains(_posOf(r)))) _frame();
  }

  /// Marcador con el nombre siempre a la vista: los de Google solo lo enseñan al tocarlos.
  Future<void> _buildIcon(String name) async {
    if (_icons.containsKey(name)) return;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final text = TextPainter(
      text: TextSpan(
          text: name,
          style: const TextStyle(color: AppColors.white, fontSize: 13, fontWeight: FontWeight.w700)),
      textDirection: ui.TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: 160);

    final width = text.width + 20;
    final labelH = text.height + 8;
    const dot = 9.0;
    final height = labelH + 4 + dot * 2;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(dpr);
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, width, labelH), const Radius.circular(8)),
        Paint()..color = AppColors.surface);
    text.paint(canvas, const Offset(10, 4));
    final center = Offset(width / 2, labelH + 4 + dot);
    canvas.drawCircle(center, dot, Paint()..color = AppColors.white);
    canvas.drawCircle(center, dot - 2.5, Paint()..color = AppColors.orange);

    final image = await recorder.endRecording().toImage((width * dpr).ceil(), (height * dpr).ceil());
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    _icons[name] = BitmapDescriptor.bytes(bytes!.buffer.asUint8List(), imagePixelRatio: dpr);
  }

  void _frame() {
    if (_map == null || _riders.isEmpty) return;
    final pts = _riders.map((r) => LatLng((r['lat'] as num).toDouble(), (r['lng'] as num).toDouble())).toList();
    if (pts.length == 1) {
      _map!.animateCamera(CameraUpdate.newLatLngZoom(pts.first, 13));
      return;
    }
    var minLat = pts.first.latitude, maxLat = minLat, minLng = pts.first.longitude, maxLng = minLng;
    for (final p in pts) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLng) minLng = p.longitude;
      if (p.longitude > maxLng) maxLng = p.longitude;
    }
    _map!.animateCamera(CameraUpdate.newLatLngBounds(
      LatLngBounds(southwest: LatLng(minLat, minLng), northeast: LatLng(maxLat, maxLng)),
      70,
    ));
  }

  String _ago(int seconds) {
    if (seconds < 90) return 'tracking.live_now'.tr();
    return 'tracking.live_ago'.tr(args: [(seconds / 60).round().toString()]);
  }

  Set<Marker> get _markers => {
        for (final r in _riders)
          Marker(
            markerId: MarkerId('r${r['user_id']}'),
            position: _shown[(r['user_id'] as num).toInt()] ?? _posOf(r),
            // El círculo marca el sitio; la etiqueta queda encima.
            anchor: const Offset(0.5, 0.82),
            infoWindow: InfoWindow(
              title: _nameOf(r),
              snippet: _ago((r['seconds_ago'] as num?)?.toInt() ?? 0),
            ),
            icon: _icons[_nameOf(r)] ??
                BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange),
          ),
      };

  @override
  Widget build(BuildContext context) {
    final message = _failed
        ? 'tracking.live_error'.tr()
        : !_sharing
            ? 'tracking.live_not_sharing'.tr()
            : _riders.isEmpty
                ? 'tracking.live_nobody'.tr()
                : null;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.white),
        title: Text('tracking.live_title'.tr(),
            style: const TextStyle(color: AppColors.white, fontWeight: FontWeight.w700)),
      ),
      body: Stack(children: [
        MapaVivo(child: GoogleMap(
          initialCameraPosition: const CameraPosition(target: LatLng(40.4, -3.7), zoom: 5),
          onMapCreated: (c) {
            _map = c;
            if (_riders.isNotEmpty) _frame();
          },
          markers: _markers,
          myLocationEnabled: true,
          myLocationButtonEnabled: true,
          zoomControlsEnabled: false,
          mapToolbarEnabled: false,
        )),
        if (_loading) const Center(child: CircularProgressIndicator(color: AppColors.orange)),
        if (!_loading && message != null)
          Positioned(
            left: 16,
            right: 16,
            top: 16,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.greyDark),
              ),
              child: Text(message,
                  style: const TextStyle(color: AppColors.white, fontSize: 13, height: 1.4)),
            ),
          ),
      ]),
    );
  }
}
