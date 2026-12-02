import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../controllers/auth_controller.dart';
import '../controllers/commercial_catalog_controller.dart';
import '../controllers/commercial_rewards_controller.dart';
import '../controllers/mission_controller.dart';
import '../models/commercial_reward.dart';
import '../models/tourist_mission.dart';
import 'widgets/mission_ui.dart';
import 'widgets/natural_ui.dart';
import 'widgets/viex_ui.dart';

class MissionListView extends StatelessWidget {
  const MissionListView({
    super.key,
    required this.controller,
    required this.auth,
    this.catalog,
    this.rewards,
  });
  final MissionController controller;
  final AuthController auth;
  final CommercialCatalogController? catalog;
  final CommercialRewardsController? rewards;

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
      listenable: Listenable.merge([controller, auth, catalog, rewards]),
      builder: (context, _) {
        final isDemo =
            !auth.isLoading &&
            auth.status == AuthStatus.unauthenticated &&
            auth.user == null;
        final hideDemoCatalog = !isDemo;
        final visibleMissions = hideDemoCatalog
            ? controller.missions
                  .where((item) => !item.isDemo)
                  .toList(growable: false)
            : controller.missions;
        final rawMission = controller.selectedMission;
        final mission =
            rawMission != null && (!hideDemoCatalog || !rawMission.isDemo)
            ? rawMission
            : null;
        final stage = mission == null ? null : controller.stage;
        final active = mission != null && stage != MissionStage.completed;
        final hasLocation = mission?.locationRequirement != null;
        final route = mission == null ? null : missionNextPath(controller);
        final myCoupons = rewards?.effectiveMyCoupons ?? const <UserCoupon>[];
        final nowUtc = DateTime.now().toUtc();
        final availableCoupons = myCoupons
            .where((c) => c.statusAt(nowUtc) == UserCouponStatus.available)
            .length;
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
                      active
                          ? mission.title
                          : hideDemoCatalog && visibleMissions.isEmpty
                          ? 'Retos y recompensas comerciales'
                          : 'Tu siguiente reto',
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
                          : hideDemoCatalog && visibleMissions.isEmpty
                          ? 'Explora establecimientos afiliados para resolver acertijos y obtener cupones reales.'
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
            if (!hideDemoCatalog || visibleMissions.isNotEmpty)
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
                  if (!hideDemoCatalog &&
                      visibleMissions.any((item) => item.isDemo))
                    const Padding(
                      padding: EdgeInsets.only(bottom: 10),
                      child: Text('Misiones de demostración · progreso local'),
                    ),
                  if (visibleMissions.isEmpty)
                    NaturalCard(
                      child: Text(
                        hideDemoCatalog
                            ? 'Aún no hay misiones reales disponibles para esta cuenta.'
                            : 'No hay misiones disponibles.',
                      ),
                    ),
                  if (visibleMissions.isNotEmpty)
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final columns = constraints.maxWidth >= 300 ? 2 : 1;
                        final width =
                            (constraints.maxWidth - (columns - 1) * 10) /
                            columns;
                        return Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            for (final item in visibleMissions)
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
            if (hideDemoCatalog) ...[
              NaturalSection(
                title: 'Recompensas comerciales',
                child: NaturalCard(
                  color: ViexPalette.ivory,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        catalog == null && rewards == null
                            ? 'Los servicios comerciales no están disponibles en este momento.'
                            : rewards == null
                            ? 'Explora establecimientos afiliados para conocer promociones disponibles.'
                            : myCoupons.isEmpty
                            ? 'Aún no has obtenido cupones comerciales. Visita establecimientos afiliados para desbloquear recompensas.'
                            : availableCoupons > 0
                            ? 'Tienes $availableCoupons ${availableCoupons == 1 ? 'cupón disponible' : 'cupones disponibles'} en Mis cupones.'
                            : 'Tienes ${myCoupons.length} ${myCoupons.length == 1 ? 'cupón registrado' : 'cupones registrados'} en Mis cupones.',
                      ),
                      if (catalog != null || rewards != null) ...[
                        const SizedBox(height: 12),
                        if (rewards != null)
                          FilledButton.icon(
                            onPressed: () => context.push('/mis-cupones'),
                            icon: const Icon(
                              Icons.confirmation_number_outlined,
                            ),
                            label: const Text('Ver Mis cupones'),
                          ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: () => context.go('/explorar'),
                          icon: const Icon(Icons.explore_outlined),
                          label: const Text(
                            'Explorar establecimientos y recompensas',
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ] else ...[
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
            ],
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
