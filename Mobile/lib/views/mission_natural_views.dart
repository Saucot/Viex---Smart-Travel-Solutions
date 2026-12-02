import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../controllers/auth_controller.dart';
import '../controllers/commercial_rewards_controller.dart';
import '../controllers/mission_controller.dart';
import '../models/tourist_mission.dart';
import 'widgets/mission_ui.dart';
import 'widgets/natural_ui.dart';
import 'widgets/viex_ui.dart';

class MissionDetailView extends StatelessWidget {
  const MissionDetailView({super.key, required this.controller});
  final MissionController controller;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Detalle de misión')),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final mission = controller.selectedMission;
          if (mission == null) {
            return const Center(
              child: Text('Selecciona una misión del catálogo.'),
            );
          }
          final next = missionNextPath(
            controller,
            expectedMissionId: mission.id,
          );
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              NaturalCard(
                color: ViexPalette.sand,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.flag_outlined,
                      color: ViexPalette.blueDeep,
                      size: 32,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      mission.title,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(missionStatusLabel(controller.stage)),
                    if (mission.isDemo)
                      const Text('Demostración · progreso local'),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              NaturalSection(
                title: 'Objetivo',
                child: Text(mission.description),
              ),
              NaturalSection(
                title: 'Ubicación',
                child: NaturalCard(
                  child: Text(
                    mission.locationRequirement == null
                        ? 'Ubicación geográfica sin configurar.'
                        : 'Comprueba tu llegada al punto de esta misión para desbloquear el acertijo.',
                  ),
                ),
              ),
              FilledButton(
                onPressed: next == null
                    ? null
                    : () {
                        if (missionViewIsActive(context)) {
                          replaceMissionStage(context, next);
                        }
                      },
                child: const Text('Continuar misión'),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class MissionProgressView extends StatelessWidget {
  const MissionProgressView({
    super.key,
    this.controller,
    this.auth,
    this.rewards,
  });
  final MissionController? controller;
  final AuthController? auth;
  final CommercialRewardsController? rewards;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Progreso detallado')),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: Listenable.merge([controller, auth, rewards]),
        builder: (context, _) {
          final isDemo =
              auth == null ||
              (!auth!.isLoading && auth!.status == AuthStatus.unauthenticated);
          final missions = controller?.missions ?? const <TouristMission>[];
          final onlyDemoMissions =
              missions.isNotEmpty && missions.every((item) => item.isDemo);
          final noRealMissions =
              !isDemo && missions.every((item) => item.isDemo);
          final stages = noRealMissions
              ? const <MissionStage>[]
              : !isDemo
              ? [
                  for (final mission in missions)
                    if (!mission.isDemo)
                      ?controller?.progress[mission.id],
                ]
              : controller?.progress.values ?? const <MissionStage>[];
          final completed = stages
              .where((stage) => stage == MissionStage.completed)
              .length;
          final fraction = stages.isEmpty ? 0.0 : completed / stages.length;
          final hasRewards = rewards != null && rewards!.available;
          final coupons = hasRewards
              ? rewards!.effectiveMyCoupons
              : const [];
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              NaturalSection(
                title: 'Misiones de esta sesión',
                child: NaturalCard(
                  color: ViexPalette.sand,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        noRealMissions
                            ? 'Aún no hay misiones reales para esta cuenta.'
                            : stages.isEmpty
                            ? 'Sin misiones disponibles'
                            : onlyDemoMissions
                            ? '$completed de ${stages.length} misiones completadas · Demostración'
                            : '$completed de ${stages.length} misiones completadas',
                      ),
                      const SizedBox(height: 12),
                      Semantics(
                        label: 'Progreso local de misiones',
                        value: stages.isEmpty
                            ? 'No disponible'
                            : '${(fraction * 100).round()} %',
                        child: LinearProgressIndicator(value: fraction),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        noRealMissions
                            ? 'Las misiones de demostración no se contabilizan como progreso real de tu cuenta.'
                            : 'El progreso local se conserva durante esta sesión.',
                      ),
                    ],
                  ),
                ),
              ),
              NaturalSection(
                title: 'Logros y recompensas',
                child: NaturalCard(
                  child: Column(
                    children: [
                      for (final (icon, color, title, message) in const [
                        (
                          Icons.stars_outlined,
                          ViexPalette.blueDeep,
                          'Puntos y nivel',
                          'No disponibles',
                        ),
                        (
                          Icons.military_tech_outlined,
                          ViexPalette.medal,
                          'Medallas',
                          'Sin medallas disponibles',
                        ),
                        (
                          Icons.local_fire_department_outlined,
                          ViexPalette.warning,
                          'Racha',
                          'No disponible',
                        ),
                      ])
                        ListTile(
                          leading: Icon(icon, color: color),
                          title: Text(title),
                          subtitle: Text(message),
                        ),
                      Material(
                        type: MaterialType.transparency,
                        child: ListTile(
                          leading: const Icon(
                            Icons.redeem_outlined,
                            color: ViexPalette.terracotta,
                          ),
                          title: const Text('Recompensas'),
                          subtitle: Text(
                            hasRewards
                                ? coupons.isEmpty
                                      ? 'Aún no has obtenido cupones comerciales'
                                      : '${coupons.length} ${coupons.length == 1 ? 'cupón' : 'cupones'} en Mis cupones'
                                : 'Aún no disponibles',
                          ),
                          trailing: hasRewards
                              ? const Icon(Icons.chevron_right)
                              : null,
                          onTap: hasRewards
                              ? () => context.push('/mis-cupones')
                              : null,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class DailyRiddleView extends StatefulWidget {
  const DailyRiddleView({super.key, required this.isDemo});
  final bool isDemo;
  @override
  State<DailyRiddleView> createState() => _DailyRiddleViewState();
}

class _DailyRiddleViewState extends State<DailyRiddleView> {
  final _answer = TextEditingController();
  String? _feedback;

  @override
  void dispose() {
    _answer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Acertijo del día')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          NaturalCard(
            color: ViexPalette.sand,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.question_mark,
                  color: ViexPalette.terracotta,
                  size: 32,
                ),
                const SizedBox(height: 8),
                Text(
                  widget.isDemo ? 'Acertijo de demostración' : 'Próximamente',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text(
                  widget.isDemo
                      ? '¿Qué instrumento te ayuda a orientarte señalando el norte?'
                      : 'Aún no hay una programación de acertijos para tu cuenta.',
                ),
              ],
            ),
          ),
          if (widget.isDemo) ...[
            const SizedBox(height: 16),
            TextField(
              controller: _answer,
              decoration: const InputDecoration(labelText: 'Tu respuesta'),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () {
                final answer = _answer.text.trim().toLowerCase();
                setState(
                  () => _feedback = answer == 'brújula' || answer == 'brujula'
                      ? 'Respuesta correcta en la demostración.'
                      : 'Inténtalo de nuevo.',
                );
              },
              child: const Text('Comprobar respuesta'),
            ),
            if (_feedback case final feedback?)
              Semantics(liveRegion: true, child: Text(feedback)),
          ],
        ],
      ),
    ),
  );
}
