import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../controllers/mission_controller.dart';
import '../models/tourist_mission.dart';
import '../services/device_location_service.dart';
import '../services/mission_location_verifier.dart';
import 'widgets/mission_ui.dart';
import 'widgets/viex_ui.dart';

/// Figma 127:9415. Solo una acción manual invoca el verificador real.
class MissionLocationView extends StatefulWidget {
  const MissionLocationView({super.key, required this.controller});
  final MissionController controller;
  @override
  State<MissionLocationView> createState() => _MissionLocationViewState();
}

class _MissionLocationViewState extends State<MissionLocationView>
    with RouteAware, WidgetsBindingObserver {
  late final String? _missionId;

  @override
  void initState() {
    super.initState();
    _missionId = widget.controller.selectedMission?.id;
    WidgetsBinding.instance.addObserver(this);
  }

  void _cancel({bool notify = true}) {
    if (widget.controller.selectedMission?.id == _missionId) {
      widget.controller.cancelVerification(notify: notify);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _cancel();
    }
  }

  ModalRoute<dynamic>? _route;
  GoRouter? _router;
  ValueKey<String>? _pageKey;

  void _onRouterChanged() {
    final state = _router?.state;
    if (state == null ||
        state.uri.path != missionLocationPath(_missionId ?? '') ||
        state.pageKey != _pageKey) {
      // El delegado ya cambió de ruta, aunque el Navigator aún no dibuje el frame.
      // No notificar al router recursivamente durante su propia actualización.
      _cancel(notify: false);
    }
  }

  void _back() {
    // Evita que el router vuelva a cargar esta ruta antes de cerrar la vista.
    _cancel(notify: false);
    if (missionViewIsActive(context)) returnFromMission(context);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final router = GoRouter.of(context);
    if (_router != router) {
      _router?.routerDelegate.removeListener(_onRouterChanged);
      _router = router;
      _pageKey = GoRouterState.of(context).pageKey;
      router.routerDelegate.addListener(_onRouterChanged);
    }
    final route = ModalRoute.of(context);
    if (_route != route) {
      missionRouteObserver.unsubscribe(this);
      _route = route;
      if (route != null) missionRouteObserver.subscribe(this, route);
    }
  }

  @override
  // Los observers de rutas se ejecutan durante la reconstrucción del Navigator.
  // Invalidamos inmediatamente sin notificar al router durante ese build.
  void didPushNext() => _cancel(notify: false);
  @override
  void didPop() => _cancel(notify: false);
  @override
  void didPopNext() => setState(() {});
  @override
  void dispose() {
    missionRouteObserver.unsubscribe(this);
    _router?.routerDelegate.removeListener(_onRouterChanged);
    WidgetsBinding.instance.removeObserver(this);
    _cancel(notify: false);
    super.dispose();
  }

  String _message() {
    final c = widget.controller;
    if (c.selectedMission?.locationRequirement == null) {
      return 'Esta misión todavía no tiene ubicación geográfica configurada. '
          'El acertijo permanece bloqueado.';
    }
    if (c.isVerifying) {
      return 'Obteniendo una lectura actual. Espera al dispositivo.';
    }
    if (c.stage == MissionStage.riddleUnlocked) {
      return 'Ubicación validada según la política de esta misión.';
    }
    final result = c.verification;
    if (result == null) {
      return 'Solicita la comprobación cuando estés cerca del objetivo.';
    }
    if (result.status == MissionLocationStatus.locationError) {
      return DeviceLocationException(
        result.locationFailure ?? DeviceLocationFailure.unexpected,
      ).message;
    }
    return switch (result.issue) {
      MissionLocationIssue.precisePermissionRequired =>
        'Se requiere permiso de ubicación precisa.',
      MissionLocationIssue.missingAccuracy =>
        'Medición incierta: precisión horizontal no disponible.',
      MissionLocationIssue.insufficientAccuracy =>
        'Medición incierta: la precisión es insuficiente.',
      MissionLocationIssue.staleReading =>
        'La lectura es antigua. Solicita una medición nueva.',
      MissionLocationIssue.futureReading =>
        'La fecha de la lectura no es válida.',
      MissionLocationIssue.outsideRange =>
        'Estás fuera del rango permitido según esta medición.',
      MissionLocationIssue.boundaryOverlap =>
        'Medición incierta: la incertidumbre cruza el límite permitido.',
      _ => 'No se pudo validar la ubicación. Inténtalo nuevamente.',
    };
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    body: SafeArea(
      child: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final c = widget.controller;
          final mission = c.selectedMission;
          final verified = c.stage == MissionStage.riddleUnlocked;
          final result = c.verification;
          return SingleChildScrollView(
            child: Column(
              children: [
                MissionBack(onPressed: _back),
                LayoutBuilder(
                  builder: (_, s) {
                    final scale = s.maxWidth / 430;
                    return SizedBox(
                      height: 500 * scale,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          missionAsset('radar_outer', 430 * scale, 500 * scale),
                          missionAsset('radar_inner', 340 * scale),
                          Container(
                            width: 136 * scale,
                            height: 136 * scale,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: ViexPalette.ivory,
                            ),
                            child: Center(
                              child: missionAsset('crosshair', 72 * scale),
                            ),
                          ),
                          if (c.isVerifying)
                            SizedBox(
                              width: 155 * scale,
                              height: 155 * scale,
                              child: const CircularProgressIndicator(),
                            ),
                        ],
                      ),
                    );
                  },
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        c.isVerifying
                            ? 'Verificando Ubicación'
                            : verified
                            ? 'Ubicación validada'
                            : 'Verificar ubicación',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 29,
                          fontWeight: FontWeight.w800,
                          color: missionInk,
                        ),
                      ),
                      const SizedBox(height: 17),
                      Text(
                        mission?.title ?? 'Selecciona una misión',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 18,
                          color: missionBlue,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        mission?.description ?? '',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 16,
                          color: missionMuted,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        _message(),
                        key: const Key('mission-location-status'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 16,
                          color: missionMuted,
                        ),
                      ),
                      if (result?.distanceMeters != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          'Distancia estimada: ${result!.distanceMeters!.toStringAsFixed(1)} m',
                          textAlign: TextAlign.center,
                        ),
                      ],
                      if (result?.horizontalAccuracyMeters != null)
                        Text(
                          'Precisión horizontal: ±${result!.horizontalAccuracyMeters!.toStringAsFixed(1)} m',
                          textAlign: TextAlign.center,
                        ),
                      const SizedBox(height: 32),
                      MissionAction(
                        label: verified
                            ? 'Continuar al acertijo'
                            : 'Verificar ubicación',
                        icon: mission?.locationRequirement == null
                            ? null
                            : missionAsset('chevron', 20),
                        onPressed:
                            c.isVerifying ||
                                mission?.locationRequirement == null
                            ? null
                            : () {
                                if (verified) {
                                  if (missionViewIsActive(context)) {
                                    replaceMissionStage(
                                      context,
                                      missionRiddlePath(mission!.id),
                                    );
                                  }
                                } else {
                                  c.verifyLocation();
                                }
                              },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}
