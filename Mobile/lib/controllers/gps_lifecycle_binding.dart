import 'package:flutter/widgets.dart';

import 'gps_controller.dart';

/// Adaptador compartido por GPS y proximidad: no obtiene lecturas por su cuenta.
class GpsLifecycleBinding with WidgetsBindingObserver {
  GpsLifecycleBinding(
    this.controller, {
    bool Function()? isCurrent,
    this._onDeactivate,
  }) : _isCurrent = isCurrent ?? (() => true),
       _binding = WidgetsBinding.instance {
    _binding.addObserver(this);
    final state = _binding.lifecycleState;
    if (state != null) didChangeAppLifecycleState(state);
  }
  final GpsController controller;
  final bool Function() _isCurrent;
  final VoidCallback? _onDeactivate;
  final WidgetsBinding _binding;
  bool get isForeground => _binding.lifecycleState == AppLifecycleState.resumed;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_isCurrent()) controller.activate();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      // Invalidar primero: deactivate notifica listeners de forma síncrona.
      _onDeactivate?.call();
      controller.deactivate();
    }
    // inactive también ocurre durante el diálogo de permisos.
  }

  void dispose() => _binding.removeObserver(this);
}
