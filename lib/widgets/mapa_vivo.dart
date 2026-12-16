import 'package:flutter/widgets.dart';

/// Vuelve a crear el mapa si la app se cerró (desde recientes) con él en pantalla.
///
/// Mientras se graba una ruta el motor sobrevive a la pantalla (ver MainActivity), pero la vista
/// nativa del mapa se queda en la pantalla antigua y reaparece en negro.
class MapaVivo extends StatefulWidget {
  const MapaVivo({super.key, required this.child});

  final Widget child;

  @override
  State<MapaVivo> createState() => _MapaVivoState();
}

class _MapaVivoState extends State<MapaVivo> {
  late final AppLifecycleListener _lifecycle;
  int _vez = 0;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onDetach: () => setState(() => _vez++));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      KeyedSubtree(key: ValueKey(_vez), child: widget.child);
}
