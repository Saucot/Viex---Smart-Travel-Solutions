import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../controllers/mission_controller.dart';
import '../../models/tourist_mission.dart';
import 'viex_ui.dart';

const missionBlue = ViexPalette.blue;
const missionInk = ViexPalette.ink;
const missionMuted = ViexPalette.muted;
String missionStatusLabel(MissionStage? stage) => switch (stage) {
  MissionStage.completed => 'Completada',
  MissionStage.riddleUnlocked => 'Acertijo disponible',
  MissionStage.awaitingLocation || null => 'Ubicación pendiente',
};
final missionRouteObserver = RouteObserver<ModalRoute<dynamic>>();
String missionLocationPath(String id) => '/misiones/$id/ubicacion';
String missionRiddlePath(String id) => '/misiones/$id/acertijo';
String missionCompletedPath(String id) => '/misiones/$id/completada';

void returnFromMission(BuildContext context) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go('/misiones');
  }
}

/// Sustituye la etapa actual y conserva la sección desde la que se abrió.
void replaceMissionStage(BuildContext context, String path) {
  if (context.canPop()) {
    context.pushReplacement(path);
  } else {
    context.go(path);
  }
}

/// ModalRoute se actualiza al reconstruir el Navigator. El delegado del router
/// permite detectar también una navegación solicitada dentro de un listener.
bool missionViewIsActive(BuildContext context) {
  if (!context.mounted || ModalRoute.of(context)?.isCurrent != true) {
    return false;
  }
  final router = GoRouter.maybeOf(context);
  return router != null &&
      router.state.pageKey == GoRouterState.of(context).pageKey;
}

String? missionNextPath(MissionController c, {String? expectedMissionId}) {
  final mission = c.selectedMission;
  final stage = c.stage;
  if (mission == null ||
      stage == null ||
      (expectedMissionId != null && mission.id != expectedMissionId)) {
    return null;
  }
  return switch (stage) {
    MissionStage.completed => missionCompletedPath(mission.id),
    MissionStage.riddleUnlocked => missionRiddlePath(mission.id),
    MissionStage.awaitingLocation => missionLocationPath(mission.id),
  };
}

Widget missionAsset(String name, double width, [double? height]) => Image.asset(
  'assets/figma/mission_$name.png',
  width: width,
  height: height ?? width,
  excludeFromSemantics: true,
  fit: BoxFit.contain,
);

class MissionAction extends StatelessWidget {
  const MissionAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.white = false,
    this.icon,
    this.rounded = true,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool white, rounded;
  final Widget? icon;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 70),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        backgroundColor: white ? Colors.white : missionBlue,
        foregroundColor: white ? missionBlue : Colors.white,
        disabledBackgroundColor: const Color(0xFFE5E7EB),
        disabledForegroundColor: missionMuted,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(rounded ? 100 : 15),
        ),
        textStyle: const TextStyle(
          fontFamily: 'Roboto',
          fontSize: 21,
          fontWeight: FontWeight.w700,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[icon!, const SizedBox(width: 14)],
          Flexible(child: Text(label, textAlign: TextAlign.center)),
        ],
      ),
    ),
  );
}

class MissionGradient extends StatelessWidget {
  const MissionGradient({
    super.key,
    required this.child,
    this.confetti = false,
  });
  final Widget child;
  final bool confetti;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [missionBlue, ViexPalette.blueDeep],
      ),
    ),
    child: LayoutBuilder(
      builder: (_, s) => Stack(
        fit: StackFit.expand,
        children: [
          if (confetti) ...[
            Positioned(
              left: s.maxWidth * 293 / 430,
              top: s.maxHeight * 31 / 932,
              child: missionAsset('confetti_11', 11),
            ),
            Positioned(
              left: s.maxWidth * 278 / 430,
              top: s.maxHeight * 46 / 932,
              child: missionAsset('confetti_10', 10),
            ),
            Positioned(
              left: s.maxWidth * 354 / 430,
              top: s.maxHeight * 127 / 932,
              child: missionAsset('confetti_14', 14),
            ),
            Positioned(
              left: s.maxWidth * 129 / 430,
              top: s.maxHeight * 268 / 932,
              child: missionAsset('confetti_10', 10),
            ),
            Positioned(
              left: s.maxWidth * 59 / 430,
              bottom: 6,
              child: missionAsset('confetti_11', 11),
            ),
          ],
          child,
        ],
      ),
    ),
  );
}

class MissionBack extends StatelessWidget {
  const MissionBack({super.key, required this.onPressed, this.white = false});
  final VoidCallback onPressed;
  final bool white;
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: IconButton(
      tooltip: 'Volver',
      onPressed: onPressed,
      color: white ? Colors.white : missionBlue,
      icon: const Icon(Icons.arrow_back),
    ),
  );
}
