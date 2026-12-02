import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../controllers/auth_controller.dart';
import '../controllers/commercial_catalog_controller.dart';
import '../controllers/commercial_rewards_controller.dart';
import '../controllers/itinerary_controller.dart';
import '../controllers/mission_controller.dart';
import '../models/commercial_place.dart';
import '../models/tourist_mission.dart';
import '../models/user_itinerary.dart';
import 'commercial_catalog_view.dart';
import 'widgets/demo_experience.dart';
import 'widgets/mission_ui.dart';
import 'widgets/natural_experiences.dart';
import 'widgets/natural_ui.dart';
import 'widgets/viex_ui.dart';

final homeRouteObserver = RouteObserver<ModalRoute<dynamic>>();

class HomeView extends StatefulWidget {
  const HomeView({
    super.key,
    required this.authController,
    this.itineraries,
    this.missions,
    this.catalog,
    this.rewards,
  });
  final AuthController authController;
  final ItineraryController? itineraries;
  final MissionController? missions;
  final CommercialCatalogController? catalog;
  final CommercialRewardsController? rewards;

  @override
  State<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<HomeView> with RouteAware {
  bool _loadScheduled = false;
  bool _catalogRevalidateScheduled = false;
  ModalRoute<dynamic>? _route;

  @override
  void initState() {
    super.initState();
    widget.itineraries?.addListener(_scheduleItineraryLoad);
    _scheduleItineraryLoad();
    _scheduleCatalogRevalidate();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route == _route) return;
    homeRouteObserver.unsubscribe(this);
    _route = route;
    if (route != null) homeRouteObserver.subscribe(this, route);
  }

  @override
  void didPopNext() {
    _scheduleCatalogRevalidate();
  }

  @override
  void didUpdateWidget(covariant HomeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.itineraries != widget.itineraries) {
      oldWidget.itineraries?.removeListener(_scheduleItineraryLoad);
      widget.itineraries?.addListener(_scheduleItineraryLoad);
      _scheduleItineraryLoad();
    }
    if (oldWidget.catalog != widget.catalog) {
      _scheduleCatalogRevalidate();
    }
  }

  void _scheduleCatalogRevalidate() {
    final catalog = widget.catalog;
    if (_catalogRevalidateScheduled || catalog == null || !catalog.available) {
      return;
    }
    _catalogRevalidateScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _catalogRevalidateScheduled = false;
      if (!mounted || !(_route?.isCurrent ?? true)) return;
      final currentCatalog = widget.catalog;
      if (currentCatalog != null && currentCatalog.available) {
        unawaited(currentCatalog.revalidate());
      }
    });
  }

  bool get _canAutoLoadItineraries {
    final controller = widget.itineraries;
    return controller != null &&
        controller.status == ItineraryStatus.initial &&
        controller.canLoad;
  }

  void _scheduleItineraryLoad() {
    if (_loadScheduled || !_canAutoLoadItineraries) return;
    _loadScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadScheduled = false;
      if (!mounted ||
          !(ModalRoute.of(context)?.isCurrent ?? true) ||
          !_canAutoLoadItineraries) {
        return;
      }
      unawaited(widget.itineraries!.load(selectSingle: true));
    });
  }

  @override
  void dispose() {
    homeRouteObserver.unsubscribe(this);
    widget.itineraries?.removeListener(_scheduleItineraryLoad);
    super.dispose();
  }

  void _openCreateItinerary(BuildContext context) {
    final controller = widget.itineraries;
    if (controller != null &&
        controller.hasFlow &&
        !controller.requiresCreationRecovery) {
      controller.startAnotherDraft();
    }
    context.push('/itinerarios/crear');
  }

  @override
  Widget build(BuildContext context) => NaturalScaffold(
    title: 'Inicio',
    active: 0,
    auth: widget.authController,
    body: ListenableBuilder(
      listenable: Listenable.merge([
        widget.authController,
        widget.itineraries,
        widget.missions,
        widget.catalog,
      ]),
      builder: (context, _) {
        final auth = widget.authController;
        final itineraries = widget.itineraries;
        final missions = widget.missions;
        final commercial = widget.catalog;
        final theme = Theme.of(context).textTheme;
        final name = auth.confirmedProfile?.firstName ?? '';
        final demo =
            !auth.isLoading &&
            auth.status == AuthStatus.unauthenticated &&
            auth.user == null;
        final owner = auth.confirmedProfile?.id;
        final selectedTrip = itineraries?.selected;
        final trip = owner != null && selectedTrip?.ownerProfileId == owner
            ? selectedTrip
            : null;
        final savedTrips = owner == null
            ? const <UserItinerary>[]
            : (itineraries?.itineraries ?? const <UserItinerary>[])
                  .where((item) => item.ownerProfileId == owner)
                  .toList(growable: false);
        final requiresRecovery =
            owner != null && (itineraries?.requiresCreationRecovery ?? false);
        final loadingTrips =
            owner != null &&
            (itineraries?.status == ItineraryStatus.initial ||
                itineraries?.status == ItineraryStatus.loading);
        final canPlan = (itineraries?.canCreate ?? false) || demo;
        final missionController = missions;
        final missionStage = missionController?.stage;
        final rawMission = missionStage == MissionStage.completed
            ? null
            : missionController?.selectedMission;
        final hasRealMissions =
            missionController != null &&
            missionController.missions.any((item) => !item.isDemo);
        final mission = rawMission != null && (demo || !rawMission.isDemo)
            ? rawMission
            : null;
        final missionPath = missionController == null || mission == null
            ? null
            : missionNextPath(missionController);
        final total = demo
            ? missionController?.missions.length ?? 0
            : hasRealMissions
            ? missionController.missions.where((item) => !item.isDemo).length
            : 0;
        final completed = total == 0
            ? 0
            : missionController!.missions
                  .where(
                    (item) =>
                        (demo || !item.isDemo) &&
                        missionController.progress[item.id] ==
                            MissionStage.completed,
                  )
                  .length;
        final fraction = total == 0 ? 0.0 : completed / total;
        final featured = commercial != null && commercial.available
            ? selectFeaturedCommercialPlaces(
                commercial.places,
                limit: 3,
                categoryGroupOf: commercialCategoryGroupKey,
              )
            : const <CommercialPlace>[];
        final duplicateNames = commercial != null && commercial.available
            ? duplicateCommercialNames(commercial.places)
            : const <String>{};
        final locatedCount = commercial != null && commercial.available
            ? commercial.places.where((place) => place.point != null).length
            : 0;

        final continueCards = <Widget>[
          if (trip != null)
            _ContinueCard(
              icon: Icons.map_outlined,
              title: trip.name,
              subtitle: trip.originalActivities.isEmpty
                  ? trip.destination
                  : 'Actividades de ${trip.destination}',
              onTap: () {
                if (itineraries?.selectItinerary(trip.id) != true) return;
                context.go(
                  Uri(
                    path: '/itinerarios',
                    queryParameters: {'ver': trip.id},
                  ).toString(),
                );
              },
            )
          else if (savedTrips.isNotEmpty)
            _ContinueCard(
              icon: Icons.luggage_outlined,
              title: savedTrips.length == 1
                  ? savedTrips.single.name
                  : 'Tienes ${savedTrips.length} viajes guardados',
              subtitle: savedTrips.length == 1
                  ? savedTrips.single.destination
                  : 'Elige un viaje en Mis itinerarios para retomarlo.',
              onTap: () => context.go('/itinerarios'),
            ),
          if (mission != null && missionPath != null)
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
        ];

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          children: [
            // 1. Saludo e identificación del usuario.
            Text(
              name.isEmpty ? '¡Hola!' : 'Hola, $name',
              style: theme.headlineMedium,
            ),
            const SizedBox(height: 4),
            Text(
              auth.isLoading
                  ? 'Comprobando sesión…'
                  : trip == null
                  ? 'Tu próxima aventura te espera'
                  : 'Tu plan para ${trip.destination}',
              style: theme.bodyLarge,
            ),
            const SizedBox(height: 18),

            // 2. Acción principal de planificación inteligente.
            NaturalCard(
              color: ViexPalette.sky,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    requiresRecovery
                        ? 'Retoma tu solicitud de viaje'
                        : 'Planifica tu itinerario',
                    style: theme.titleLarge,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    requiresRecovery
                        ? 'Tienes una solicitud en curso o pendiente de confirmación.'
                        : demo
                        ? 'Prueba la planificación inteligente en modo demostración.'
                        : 'Organiza fechas, intereses y presupuesto para tu viaje.',
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: canPlan
                        ? () => _openCreateItinerary(context)
                        : null,
                    icon: Icon(
                      requiresRecovery
                          ? Icons.pending_actions_outlined
                          : Icons.auto_awesome_outlined,
                    ),
                    label: Text(
                      requiresRecovery
                          ? 'Continuar solicitud'
                          : 'Crear itinerario',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // 3. Recuperación de viajes pendientes.
            NaturalSection(
              title: 'Continuar actividades',
              action: TextButton(
                onPressed: () => context.go('/itinerarios'),
                child: const Text('Ver mis viajes'),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (loadingTrips && continueCards.isEmpty) ...[
                    const LinearProgressIndicator(
                      semanticsLabel: 'Consultando tus viajes',
                    ),
                    const SizedBox(height: 8),
                    const Text('Consultando tus viajes guardados…'),
                  ],
                  for (var i = 0; i < continueCards.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    continueCards[i],
                  ],
                  if (!loadingTrips &&
                      continueCards.isEmpty &&
                      itineraries?.status != ItineraryStatus.error)
                    const NaturalCard(
                      child: Text(
                        'Elige un itinerario o una misión para retomar aquí.',
                      ),
                    ),
                  if (itineraries?.status == ItineraryStatus.error) ...[
                    const SizedBox(height: 8),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        itineraries?.message ??
                            'No se pudieron consultar tus viajes.',
                      ),
                    ),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton(
                        onPressed: itineraries!.canLoad
                            ? () => itineraries.load(selectSingle: true)
                            : null,
                        child: const Text('Reintentar consulta de itinerarios'),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // 4. Descubre lugares.
            if (commercial != null && commercial.available)
              NaturalSection(
                title: 'Descubre lugares',
                action: TextButton(
                  onPressed: () => context.go('/explorar'),
                  child: Text(
                    commercial.places.isEmpty
                        ? 'Ver catálogo'
                        : 'Ver todos (${commercial.places.length})',
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CommercialCatalogFeedback(catalog: commercial),
                    if (featured.isNotEmpty)
                      NaturalCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              commercial.places.length == 1
                                  ? '1 establecimiento registrado'
                                  : '${commercial.places.length} establecimientos registrados',
                              style: theme.bodySmall?.copyWith(
                                color: ViexPalette.muted,
                              ),
                            ),
                            const SizedBox(height: 4),
                            for (final place in featured)
                              CommercialRow(
                                place: place,
                                showLocationHint: duplicateNames.contains(
                                  commercialSearchKey(place.name),
                                ),
                              ),
                            if (locatedCount > 0)
                              TextButton.icon(
                                icon: const Icon(Icons.map_outlined),
                                label: Text(
                                  locatedCount == 1
                                      ? 'Ver 1 ubicación en el mapa'
                                      : 'Ver $locatedCount ubicaciones en el mapa',
                                ),
                                onPressed: () =>
                                    context.push('/mapa?vista=general'),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              )
            else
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

            // 5. Misiones y progreso (compacto cuando no existen misiones reales).
            NaturalCard(
              color: ViexPalette.ivory,
              child: total == 0
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Progreso de misiones', style: theme.titleMedium),
                        const SizedBox(height: 4),
                        Text(
                          commercial != null && commercial.available
                              ? 'Aún no hay misiones reales para esta cuenta. Descubre acertijos y cupones reales en establecimientos afiliados.'
                              : demo
                              ? 'Aún no hay misiones reales para esta cuenta. Las misiones disponibles son de demostración local.'
                              : 'Aún no hay misiones reales para esta cuenta.',
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 8,
                          children: [
                            TextButton(
                              onPressed: () =>
                                  context.push('/misiones/progreso'),
                              child: const Text('Ver progreso'),
                            ),
                            if (commercial != null && commercial.available) ...[
                              TextButton(
                                onPressed: () => context.go('/explorar'),
                                child: const Text('Explorar recompensas'),
                              ),
                              if (widget.rewards != null)
                                TextButton(
                                  onPressed: () => context.push('/mis-cupones'),
                                  child: const Text('Mis cupones'),
                                ),
                            ] else if (demo)
                              TextButton(
                                onPressed: () => context.go('/misiones'),
                                child: const Text('Explorar demostración'),
                              ),
                          ],
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        Semantics(
                          label: 'Progreso de misiones',
                          value: '${(fraction * 100).round()} por ciento',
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
                                      '${(fraction * 100).round()} %',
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
                              Text(
                                'Progreso de misiones',
                                style: theme.titleMedium,
                              ),
                              Text(
                                demo
                                    ? '$completed de $total misiones completadas · Demo'
                                    : '$completed de $total misiones completadas',
                              ),
                              TextButton(
                                onPressed: () =>
                                    context.push('/misiones/progreso'),
                                child: const Text('Ver progreso'),
                              ),
                            ],
                          ),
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
      leading: ExcludeSemantics(child: Icon(icon, color: ViexPalette.blueDeep)),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const ExcludeSemantics(child: Icon(Icons.arrow_outward)),
      onTap: onTap,
    ),
  );
}
