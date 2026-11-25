import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../controllers/mission_controller.dart';
import 'widgets/mission_ui.dart';

/// Figma 127:9443. Finalización local; no implementa recompensas.
class MissionCompletedView extends StatelessWidget {
  const MissionCompletedView({super.key, required this.controller});
  final MissionController controller;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: MissionGradient(
      confetti: true,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 60),
          child: Column(
            children: [
              MissionBack(
                onPressed: () => returnFromMission(context),
                white: true,
              ),
              const SizedBox(height: 58),
              Container(
                width: 200,
                height: 200,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.14),
                ),
                child: Center(child: missionAsset('check', 112)),
              ),
              const SizedBox(height: 60),
              const Text(
                '¡Misión\nSuperada!',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 46,
                  height: 1.08,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Completaste: ${controller.selectedMission?.title ?? ''}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 45),
              const Text(
                'El progreso se conserva en esta sesión.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontSize: 18),
              ),
              const SizedBox(height: 131),
              MissionAction(
                label: 'Volver a misiones',
                white: true,
                icon: missionAsset('return_map', 24),
                onPressed: () => context.go('/misiones'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
