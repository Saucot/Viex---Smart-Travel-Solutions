import 'dart:async';

import 'package:flutter/widgets.dart';

import 'commercial_catalog_controller.dart';
import 'commercial_rewards_controller.dart';

/// Coordina la revalidación del catálogo comercial y de Mis cupones al regresar
/// a primer plano y mediante actualizaciones periódicas moderadas mientras la
/// app esté abierta.
class CommercialCatalogLifecycleBinding with WidgetsBindingObserver {
  CommercialCatalogLifecycleBinding(
    this.controller, {
    this.rewards,
    this.periodicInterval = defaultPeriodicInterval,
    WidgetsBinding? binding,
  }) : _binding = binding ?? WidgetsBinding.instance {
    _binding.addObserver(this);
    controller.addListener(_syncTimer);
    rewards?.addListener(_syncTimer);
    final state = _binding.lifecycleState;
    _inForeground = state == null || state == AppLifecycleState.resumed;
    _wasBackgrounded =
        state == AppLifecycleState.paused || state == AppLifecycleState.hidden;
    _syncTimer();
  }

  static const defaultPeriodicInterval = Duration(minutes: 3);

  final CommercialCatalogController controller;
  final CommercialRewardsController? rewards;
  final Duration periodicInterval;
  final WidgetsBinding _binding;
  Timer? _periodicTimer;
  bool _inForeground = true;
  bool _wasBackgrounded = false;
  bool _disposed = false;

  void _syncTimer() {
    if (_disposed) return;
    final hasActiveSession =
        controller.available || (rewards?.available ?? false);
    final shouldRun =
        _inForeground && hasActiveSession && periodicInterval > Duration.zero;
    if (shouldRun) {
      _periodicTimer ??= Timer.periodic(periodicInterval, (_) {
        if (_disposed || !_inForeground) return;
        if (controller.available) unawaited(controller.revalidate());
        final r = rewards;
        if (r != null && r.available) unawaited(r.revalidateMyCoupons());
      });
    } else {
      _periodicTimer?.cancel();
      _periodicTimer = null;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_disposed) return;
    if (state == AppLifecycleState.resumed) {
      _inForeground = true;
      final returningFromBackground = _wasBackgrounded;
      _wasBackgrounded = false;
      _syncTimer();
      if (returningFromBackground) {
        if (controller.available) unawaited(controller.revalidate());
        final r = rewards;
        if (r != null && r.available) unawaited(r.revalidateMyCoupons());
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _inForeground = false;
      _wasBackgrounded = true;
      _syncTimer();
    } else if (state == AppLifecycleState.detached) {
      _inForeground = false;
      _wasBackgrounded = false;
      _syncTimer();
    }
    // `inactive` también ocurre durante diálogos de permisos del sistema:
    // no se considera salida a segundo plano ni dispara recargas innecesarias.
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _periodicTimer?.cancel();
    _periodicTimer = null;
    rewards?.removeListener(_syncTimer);
    controller.removeListener(_syncTimer);
    _binding.removeObserver(this);
  }
}
