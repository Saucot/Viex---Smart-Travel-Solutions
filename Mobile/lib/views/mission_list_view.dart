import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../controllers/auth_controller.dart';
import '../controllers/mission_controller.dart';
import '../models/tourist_mission.dart';
import 'widgets/mission_ui.dart';
import 'widgets/natural_ui.dart';
import 'widgets/viex_ui.dart';

class MissionListView extends StatelessWidget {
  const MissionListView({
    super.key,
    required this.controller,
    required this.auth,
  });
  final MissionController controller;
  final AuthController auth;

  void _open(BuildContext context, TouristMission mission) {
    if (!missionViewIsActive(context) ||
        !controller.selectMission(mission.id)) {
      return;
    }
    if (!missionViewIsActive(context) ||
        controller.selectedMission?.id != mission.id) {
      return;
    }
    context.push('/misiones/${mission.id}/detalle');
  }

  @override
  Widget build(BuildContext context) => NaturalScaffold(
    title: 'Misiones y retos',
    active: 3,
    auth: auth,
    headerAction: _progressAction(context),
    body: ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final mission = controller.selectedMission;
        final stage = controller.stage;
        final active = mission != null && stage != MissionStage.completed;
        final hasLocation = mission?.locationRequirement != null;
        final route = missionNextPath(controller);
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          children: [
            NaturalSection(
              title: 'Misiones activas',
              child: NaturalCard(
                color: ViexPalette.sand,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      active ? mission.title : 'Tu siguiente reto',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      active
                          ? stage == MissionStage.riddleUnlocked
                                ? 'Acertijo desbloqueado'
                                : hasLocation
                                ? 'Verificación de ubicación pendiente'
                                : 'Ubicación sin configurar'
                          : 'Elige una misión del catálogo para comenzar.',
                    ),
                    if (active && route != null) ...[
                      const SizedBox(height: 10),
                      Semantics(
                        label: 'Etapas de la misión local',
                        child: LinearProgressIndicator(
                          value: stage == MissionStage.riddleUnlocked ? .5 : 0,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: FilledButton(
                          onPressed: hasLocation
                              ? () => context.push(route)
                              : () => _open(context, mission),
                          child: Text(
                            hasLocation ? 'Continuar' : 'Ver detalle',
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            NaturalCard(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.my_location,
                    color: ViexPalette.blue,
                    size: 33,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Verificación de ubicación',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          !active
                              ? 'Selecciona una misión para comprobar tu llegada.'
                              : !hasLocation
                              ? 'Esta misión aún no tiene ubicación configurada.'
                              : stage == MissionStage.riddleUnlocked
                              ? 'Verificación completada para esta misión.'
                              : 'La ubicación se solicita al verificar esta misión.',
                        ),
                        if (active &&
                            hasLocation &&
                            stage == MissionStage.awaitingLocation &&
                            route != null)
                          TextButton(
                            onPressed: () => context.push(route),
                            child: const Text('Verificar ubicación'),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            NaturalSection(
              title: 'Catálogo de misiones',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (controller.missions.any((item) => item.isDemo))
                    const Padding(
                      padding: EdgeInsets.only(bottom: 10),
                      child: Text('Misiones de demostración · progreso local'),
                    ),
                  if (controller.missions.isEmpty)
                    const NaturalCard(
                      child: Text('No hay misiones disponibles.'),
                    ),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 300 ? 2 : 1;
                      final width =
                          (constraints.maxWidth - (columns - 1) * 10) / columns;
                      return Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final item in controller.missions)
                            SizedBox(
                              width: width,
                              child: Card(
                                margin: EdgeInsets.zero,
                                child: InkWell(
                                  key: ValueKey('mission-${item.id}'),
                                  borderRadius: BorderRadius.circular(18),
                                  onTap: () => _open(context, item),
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        switch (controller.progress[item.id]) {
                                          MissionStage.completed => const Icon(
                                            Icons.check_circle_outline,
                                            color: ViexPalette.success,
                                          ),
                                          MissionStage.riddleUnlocked =>
                                            const Icon(
                                              Icons.lock_open_outlined,
                                              color: ViexPalette.blueDeep,
                                            ),
                                          _ => const Icon(
                                            Icons.lock_outline,
                                            color: ViexPalette.muted,
                                          ),
                                        },
                                        const SizedBox(height: 8),
                                        Text(
                                          item.title,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium,
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          missionStatusLabel(
                                            controller.progress[item.id],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
            Card(
              margin: EdgeInsets.zero,
              color: ViexPalette.terracotta,
              child: ListTile(
                textColor: Colors.white,
                iconColor: Colors.white,
                leading: const Icon(Icons.question_mark),
                title: const Text('Acertijo del día'),
                subtitle: const Text('Reto cultural'),
                trailing: const Icon(Icons.arrow_outward),
                onTap: () => context.push('/misiones/acertijo-del-dia'),
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: () => context.push('/misiones/progreso'),
              icon: const Icon(Icons.emoji_events_outlined),
              label: const Text('Progreso detallado'),
            ),
          ],
        );
      },
    ),
  );

  Widget _progressAction(BuildContext context) {
    const tooltip = 'Puntos aún no disponibles. Abrir progreso de misiones';
    const icon = Icon(Icons.emoji_events_outlined, color: ViexPalette.medal);
    void openProgress() => context.push('/misiones/progreso');

    final narrow = MediaQuery.sizeOf(context).width < 360;
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 17;
    if (narrow || largeText) {
      return IconButton(tooltip: tooltip, icon: icon, onPressed: openProgress);
    }
    return Tooltip(
      message: tooltip,
      child: TextButton.icon(
        style: TextButton.styleFrom(backgroundColor: ViexPalette.ivory),
        icon: icon,
        label: const Text('Puntos —'),
        onPressed: openProgress,
      ),
    );
  }
}
