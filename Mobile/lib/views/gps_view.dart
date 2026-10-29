import 'package:flutter/material.dart';

import '../controllers/gps_controller.dart';
import '../models/device_location.dart';
import '../services/device_location_service.dart';
import 'widgets/viex_ui.dart';

final gpsRouteObserver = RouteObserver<ModalRoute<dynamic>>();

class GpsView extends StatefulWidget {
  const GpsView({super.key, this.service});
  final DeviceLocationService? service;

  @override
  State<GpsView> createState() => _GpsViewState();
}

class _GpsViewState extends State<GpsView>
    with WidgetsBindingObserver, RouteAware {
  late final _controller = GpsController(
    widget.service ?? GeolocatorDeviceLocationService(),
  );
  ModalRoute<dynamic>? _route;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != _route) {
      gpsRouteObserver.unsubscribe(this);
      _route = route;
      if (route != null) gpsRouteObserver.subscribe(this, route);
    }
  }

  @override
  void didPushNext() => _controller.deactivate();
  @override
  void didPop() => _controller.deactivate();
  @override
  void didPopNext() => _controller.activate();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_route?.isCurrent ?? true) _controller.activate();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _controller.deactivate();
    }
    // inactive también ocurre con el diálogo de permisos, sin ocultar la app.
  }

  @override
  void dispose() {
    gpsRouteObserver.unsubscribe(this);
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('GPS puntual · S6-01')),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) => SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.my_location, color: ViexPalette.blue, size: 48),
              const SizedBox(height: 16),
              const Text(
                'Ubicación del dispositivo',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              const Text(
                'Pantalla técnica temporal. Solo obtenemos una lectura '
                'cuando la solicitas. No se guarda ni se envía al Backend de VIEX.',
              ),
              const SizedBox(height: 24),
              Semantics(
                enabled: !_controller.isBusy,
                child: AbsorbPointer(
                  absorbing: _controller.isBusy,
                  child: Opacity(
                    opacity: _controller.isBusy ? 0.5 : 1,
                    child: ViexPillButton(
                      label: 'Obtener ubicación actual',
                      onPressed: _controller.obtainLocation,
                    ),
                  ),
                ),
              ),
              if (_controller.isBusy) ...[
                const SizedBox(height: 20),
                const Center(child: CircularProgressIndicator()),
                const Text(
                  'Esperando al dispositivo o al diálogo de permisos…',
                ),
              ],
              if (_controller.message != null) ...[
                const SizedBox(height: 20),
                if (_controller.accuracyStatus ==
                    DeviceLocationAccuracy.approximate)
                  const Text('Solo se concedió acceso a ubicación aproximada.'),
                Text(_controller.message!, key: const Key('gps-error')),
              ],
              if (_controller.failure == DeviceLocationFailure.deniedForever ||
                  _controller.failure == DeviceLocationFailure.serviceDisabled)
                TextButton(
                  onPressed: () async {
                    final opened = await _controller.openSettings();
                    if (!opened && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('No se pudieron abrir los ajustes.'),
                        ),
                      );
                    }
                  },
                  child: Text(
                    _controller.failure == DeviceLocationFailure.deniedForever
                        ? 'Abrir ajustes de la app'
                        : 'Abrir ajustes de ubicación',
                  ),
                ),
              if (_controller.location case final location?) ...[
                const SizedBox(height: 24),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          location.accuracyStatus ==
                                  DeviceLocationAccuracy.approximate
                              ? 'Acceso aproximado: esta lectura no es precisa.'
                              : 'Permiso de ubicación precisa concedido. '
                                    'La medida puede tener incertidumbre.',
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Latitud: ${location.latitude.toStringAsFixed(6)}',
                          key: const Key('gps-latitude'),
                        ),
                        Text(
                          'Longitud: ${location.longitude.toStringAsFixed(6)}',
                        ),
                        Text(
                          location.horizontalAccuracy == null
                              ? 'Precisión horizontal: no disponible.'
                              : 'Precisión horizontal estimada: '
                                    '${location.horizontalAccuracy!.toStringAsFixed(1)} m',
                        ),
                        Text(
                          'Fecha de medición (UTC): ${location.timestamp.toIso8601String()}',
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
