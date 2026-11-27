import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../controllers/auth_controller.dart';
import '../controllers/itinerary_controller.dart';
import '../controllers/mission_controller.dart';
import '../models/tourist_mission.dart';
import 'widgets/demo_experience.dart';
import 'widgets/mission_ui.dart';
import 'widgets/natural_experiences.dart';
import 'widgets/natural_ui.dart';
import 'widgets/viex_ui.dart';

class HomeView extends StatelessWidget {
  const HomeView({
    super.key,
    required this.authController,
    this.itineraries,
    this.missions,
  });
  final AuthController authController;
  final ItineraryController? itineraries;
  final MissionController? missions;

  @override
  Widget build(BuildContext context) => NaturalScaffold(
    title: 'Inicio',
    active: 0,
    auth: authController,
    body: ListenableBuilder(
      listenable: Listenable.merge([authController, itineraries, missions]),
      builder: (context, _) {
        final theme = Theme.of(context).textTheme;
        final name = authController.confirmedProfile?.firstName ?? '';
        final demo =
            !authController.isLoading &&
            authController.status == AuthStatus.unauthenticated;
        final trip = itineraries?.selected;
        final missionController = missions;
        final missionStage = missionController?.stage;
        final mission = missionStage == MissionStage.completed
            ? null
            : missionController?.selectedMission;
        final missionPath = missionController == null || mission == null
            ? null
            : missionNextPath(missionController);
        final total = demo ? missions?.missions.length ?? 0 : 0;
        final completed = demo
            ? missions?.progress.values
                      .where((stage) => stage == MissionStage.completed)
                      .length ??
                  0
            : 0;
        final fraction = total == 0 ? 0.0 : completed / total;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          children: [
            Text(
              name.isEmpty ? '¡Hola!' : 'Hola, $name',
              style: theme.headlineMedium,
            ),
            const SizedBox(height: 4),
            Text(
              authController.isLoading
                  ? 'Comprobando sesión…'
                  : trip == null
                  ? 'Tu próxima aventura te espera'
                  : 'Tu plan para ${trip.destination}',
              style: theme.bodyLarge,
            ),
            const SizedBox(height: 18),
            NaturalCard(
              color: ViexPalette.ivory,
              child: Row(
                children: [
                  Semantics(
                    label: 'Progreso de misiones',
                    value: total == 0
                        ? 'No disponible'
                        : '${(fraction * 100).round()} por ciento',
                    excludeSemantics: true,
                    child: SizedBox.square(
                      dimension: 74,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          SizedBox.expand(
                            child: CircularProgressIndicator(
                              value: fraction,
                              strokeWidth: 7,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(9),
                            child: FittedBox(
                              child: Text(
                                total == 0
                                    ? '—'
                                    : '${(fraction * 100).round()} %',
                                style: theme.titleMedium,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Progreso de misiones', style: theme.titleMedium),
                        Text(
                          total == 0
                              ? 'Consulta las misiones completadas en esta sesión.'
                              : '$completed de $total misiones completadas · Demo',
                        ),
                        TextButton(
                          onPressed: () => context.push('/misiones/progreso'),
                          child: const Text('Ver progreso'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            NaturalSection(
              title: 'Recomendaciones',
              child: demo
                  ? const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Selección de demostración'),
                        SizedBox(height: 8),
                        ExperienceStrip(experiences: demoExperiences),
                      ],
                    )
                  : const NaturalCard(
                      child: Text('Aún no hay recomendaciones disponibles.'),
                    ),
            ),
            NaturalSection(
              title: 'Continuar actividades',
              action: TextButton(
                onPressed: () => context.go('/itinerarios'),
                child: const Text('Ver mis viajes'),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (trip != null)
                    _ContinueCard(
                      icon: Icons.map_outlined,
                      title: trip.name,
                      subtitle: trip.originalActivities.isEmpty
                          ? trip.destination
                          : 'Actividades de ${trip.destination}',
                      onTap: () {
                        if (itineraries?.selectItinerary(trip.id) != true) {
                          return;
                        }
                        context.go(
                          Uri(
                            path: '/itinerarios',
                            queryParameters: {'ver': trip.id},
                          ).toString(),
                        );
                      },
                    ),
                  if (mission != null && missionPath != null) ...[
                    const SizedBox(height: 8),
                    _ContinueCard(
                      icon: Icons.flag_outlined,
                      title: mission.title,
                      subtitle: missionStage == MissionStage.riddleUnlocked
                          ? 'Acertijo pendiente'
                          : mission.locationRequirement == null
                          ? 'Ubicación sin configurar'
                          : 'Ubicación por verificar',
                      onTap: () => context.push(missionPath),
                    ),
                  ],
                  if (trip == null && missionPath == null)
                    const NaturalCard(
                      child: Text(
                        'Elige un itinerario o una misión para retomar aquí.',
                      ),
                    ),
                  if (itineraries?.status == ItineraryStatus.error)
                    TextButton(
                      onPressed: itineraries!.load,
                      child: const Text('Reintentar consulta de itinerarios'),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _ContinueCard extends StatelessWidget {
  const _ContinueCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: ListTile(
      leading: Icon(icon, color: ViexPalette.blueDeep),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.arrow_outward),
      onTap: onTap,
    ),
  );
}
