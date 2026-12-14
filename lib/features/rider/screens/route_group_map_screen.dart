import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../core/theme/app_theme.dart';
import '../providers/route_tracking_service.dart';

/// Mapa en directo con los apuntados que ruedan la misma ruta y comparten su posición.
///
/// Se consulta cada 30 s. Solo ves a los demás si tú también compartes (reciprocidad), y cada uno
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

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _map?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final data = await RouteTrackingService.getLive(widget.routeId);
    if (!mounted) return;

    setState(() {
      _loading = false;
      _failed = data == null;
      if (data != null) {
        _sharing = data['sharing'] == true;
        _riders = List<Map<String, dynamic>>.from(
            (data['riders'] as List? ?? []).map((r) => Map<String, dynamic>.from(r as Map)));
      }
    });

    if (!_framed && _riders.isNotEmpty) {
      _framed = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _frame());
    }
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
            position: LatLng((r['lat'] as num).toDouble(), (r['lng'] as num).toDouble()),
            infoWindow: InfoWindow(
              title: (r['nickname'] as String?) ?? '—',
              snippet: _ago((r['seconds_ago'] as num?)?.toInt() ?? 0),
            ),
            icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange),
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
        GoogleMap(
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
        ),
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
