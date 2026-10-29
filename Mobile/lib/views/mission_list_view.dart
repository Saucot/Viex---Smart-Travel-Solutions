import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../controllers/mission_controller.dart';
import '../models/tourist_mission.dart';
import 'widgets/mission_ui.dart';
import 'widgets/viex_ui.dart';

/// Figma 127:8990. Catálogo local; no dibuja objetivos sin coordenadas aprobadas.
class MissionListView extends StatelessWidget {
  const MissionListView({super.key, required this.controller});
  final MissionController controller;
  void _open(BuildContext context, String id) {
    if (!missionViewIsActive(context) || !controller.selectMission(id)) return;
    // selectMission notifica síncronamente: la vista o la selección pueden cambiar.
    if (!missionViewIsActive(context)) return;
    final path = missionNextPath(controller, expectedMissionId: id);
    if (path != null) context.push(path);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFEAF5FC),
    bottomNavigationBar: SafeArea(
      top: false,
      child: Container(
        color: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            _nav('map', 'Mapa', () => context.push('/mapa')),
            _nav('help', 'Acertijos', () {
              if (!missionViewIsActive(context)) return;
              final path = missionNextPath(controller);
              if (path == null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Selecciona una misión primero.'),
                  ),
                );
              } else {
                context.push(path);
              }
            }),
            _nav(
              'profile',
              'Perfil',
              () => showPendingFeature(context, 'Perfil'),
            ),
          ],
        ),
      ),
    ),
    body: SafeArea(
      child: Column(
        children: [
          Container(
            height: 80,
            color: missionBlue,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                missionAsset('compass', 27),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'VIEX',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 30,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => context.go('/inicio'),
                  child: const Text(
                    'Inicio',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: controller,
              builder: (_, _) => SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Misiones Disponibles',
                      style: TextStyle(
                        fontSize: 23,
                        color: missionMuted,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFFDDF2FC).withValues(alpha: 0.6),
                        border: Border.all(
                          color: const Color(0xFFB9DEF5),
                          width: 2.5,
                        ),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Stack(
                          children: [
                            const Positioned.fill(child: _MissionDots()),
                            Padding(
                              padding: const EdgeInsets.all(18),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const Text(
                                    'Misiones de demostración',
                                    style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                      color: missionBlue,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  const Text(
                                    'Los objetivos pendientes no se representan con marcadores.',
                                    style: TextStyle(color: missionMuted),
                                  ),
                                  TextButton.icon(
                                    onPressed: () => context.push('/mapa'),
                                    icon: missionAsset('map', 26),
                                    label: const Text('Abrir Mapa VIEX'),
                                  ),
                                  for (final mission
                                      in controller.missions) ...[
                                    const SizedBox(height: 12),
                                    Card(
                                      color: Colors.white,
                                      elevation: 0,
                                      child: ListTile(
                                        key: ValueKey('mission-${mission.id}'),
                                        contentPadding: const EdgeInsets.all(
                                          16,
                                        ),
                                        title: Text(
                                          mission.title,
                                          style: const TextStyle(
                                            color: missionInk,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        subtitle: Padding(
                                          padding: const EdgeInsets.only(
                                            top: 8,
                                          ),
                                          child: Text(
                                            [
                                              if (mission.isDemo)
                                                'Demostración · progreso local',
                                              mission.description,
                                              if (mission.locationRequirement ==
                                                  null)
                                                'Ubicación geográfica sin configurar.',
                                              if (controller.progress[mission
                                                      .id] ==
                                                  MissionStage.completed)
                                                'Misión completada en esta sesión.',
                                            ].join('\n'),
                                          ),
                                        ),
                                        trailing: const Icon(
                                          Icons.chevron_right,
                                          color: missionBlue,
                                        ),
                                        onTap: () => _open(context, mission.id),
                                      ),
                                    ),
                                  ],
                                  if (controller.missions.isEmpty)
                                    const Text('No hay misiones disponibles.'),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
  Widget _nav(String asset, String label, VoidCallback action) => Expanded(
    child: TextButton(
      onPressed: action,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          missionAsset(asset, 26),
          const SizedBox(height: 9),
          Text(
            label,
            style: const TextStyle(
              color: missionMuted,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    ),
  );
}

class _MissionDots extends StatelessWidget {
  const _MissionDots();
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, s) => Stack(
      children: [
        for (var x = 3.0; x < s.maxWidth; x += 29)
          for (var y = 5.0; y < s.maxHeight; y += 29)
            Positioned(left: x, top: y, child: missionAsset('dot', 2)),
      ],
    ),
  );
}
