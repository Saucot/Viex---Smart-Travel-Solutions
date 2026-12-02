import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../controllers/auth_controller.dart';
import '../controllers/commercial_catalog_controller.dart';
import '../controllers/itinerary_controller.dart';
import '../controllers/itinerary_map_controller.dart';
import '../models/user_itinerary.dart';
import 'commercial_catalog_view.dart';
import 'widgets/natural_travel.dart';
import 'widgets/natural_ui.dart';
import 'widgets/viex_ui.dart';

class ItinerariesView extends StatefulWidget {
  const ItinerariesView({
    super.key,
    required this.controller,
    required this.authController,
    this.mapController,
    this.catalog,
    this.focusItineraryId,
  });

  final ItineraryController controller;
  final AuthController authController;
  final ItineraryMapController? mapController;
  final CommercialCatalogController? catalog;
  final String? focusItineraryId;

  @override
  State<ItinerariesView> createState() => _ItinerariesViewState();
}

class _ItinerariesViewState extends State<ItinerariesView> {
  ItineraryController get _controller => widget.controller;
  bool _entryScheduled = false;
  bool _focusResolved = false;
  bool _focusUnavailable = false;
  late int _entrySession;
  late int _entrySelection;

  @override
  void initState() {
    super.initState();
    _captureEntry();
    _controller.addListener(_scheduleEntry);
    _scheduleEntry();
  }

  @override
  void didUpdateWidget(ItinerariesView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != _controller) {
      oldWidget.controller.removeListener(_scheduleEntry);
      _controller.addListener(_scheduleEntry);
    }
    if (oldWidget.controller != _controller ||
        oldWidget.authController != widget.authController ||
        oldWidget.focusItineraryId != widget.focusItineraryId) {
      _captureEntry();
      _scheduleEntry();
    }
  }

  void _captureEntry() {
    _entrySession = widget.authController.sessionRevision;
    _entrySelection = _controller.selectionRevision;
    _focusResolved = false;
    _focusUnavailable = false;
  }

  bool get _canLoadInitially =>
      _controller.status == ItineraryStatus.initial && _controller.canLoad;

  bool get _canResolveFocus =>
      !_focusResolved &&
      widget.focusItineraryId != null &&
      (_controller.status == ItineraryStatus.loaded ||
          _controller.status == ItineraryStatus.empty);

  bool get _isCurrentEntry =>
      widget.authController.sessionRevision == _entrySession &&
      _controller.selectionRevision == _entrySelection;

  void _scheduleEntry() {
    if (_entryScheduled || (!_canLoadInitially && !_canResolveFocus)) return;
    _entryScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _entryScheduled = false;
      if (!mounted) return;
      if (_canLoadInitially) {
        unawaited(
          _controller.load(selectSingle: widget.focusItineraryId == null),
        );
      } else if (_canResolveFocus) {
        _focusResolved = true;
        if (!_isCurrentEntry || ModalRoute.of(context)?.isCurrent != true) {
          return;
        }
        final requested = widget.focusItineraryId!;
        if (_controller.selected?.id != requested &&
            !_controller.selectItinerary(requested)) {
          setState(() => _focusUnavailable = true);
        }
      }
    });
  }

  @override
  void dispose() {
    _controller.removeListener(_scheduleEntry);
    super.dispose();
  }

  void _openForm() {
    if (_controller.hasFlow && !_controller.requiresCreationRecovery) {
      _controller.startAnotherDraft();
    }
    context.push('/itinerarios/crear');
  }

  void _openDraft(UserItinerary trip) {
    if (!_controller.canOpenDraft(trip)) return;
    unawaited(_controller.openDraft(trip));
    context.push('/itinerarios/crear');
  }

  @override
  Widget build(BuildContext context) {
    final auth = widget.authController;
    return NaturalScaffold(
      title: 'Mis itinerarios',
      active: 2,
      auth: auth,
      body: ListenableBuilder(
        listenable: Listenable.merge([
          _controller,
          auth,
          widget.mapController,
          widget.catalog,
        ]),
        builder: (context, _) {
          final owner = auth.confirmedProfile?.id;
          final selection = _controller.selected;
          final trip = owner != null && selection?.ownerProfileId == owner
              ? selection
              : null;
          final guest =
              !auth.isLoading && auth.status == AuthStatus.unauthenticated;
          final generated = _controller.generated;
          return ListView(
            key: ValueKey(auth.sessionRevision),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            children: [
              NaturalSection(
                title: 'Mis viajes',
                action: FilledButton.tonalIcon(
                  onPressed: _controller.canCreate || guest ? _openForm : null,
                  icon: Icon(
                    _controller.requiresCreationRecovery
                        ? Icons.pending_actions_outlined
                        : Icons.add,
                  ),
                  label: Text(
                    _controller.requiresCreationRecovery
                        ? 'Continuar solicitud'
                        : 'Crear itinerario',
                  ),
                ),
                child: _travelList(owner, guest),
              ),
              if (owner != null && _focusUnavailable && _isCurrentEntry)
                const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: Text('El itinerario solicitado no está disponible.'),
                ),
              if (generated != null &&
                  generated.ownerProfileId == owner &&
                  generated.id != trip?.id &&
                  _controller.itineraries.any((row) => row.id == generated.id))
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: NaturalCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Viaje listo: ${tripName(generated)}'),
                        TextButton(
                          onPressed: () =>
                              _controller.selectItinerary(generated.id),
                          child: const Text('Ver mi itinerario'),
                        ),
                      ],
                    ),
                  ),
                ),
              if (trip != null) ...[
                _TripSummary(
                  trip: trip,
                  canSimulate: _controller.canSimulate,
                  onBudget: () => context.push(
                    Uri(
                      path: '/presupuesto',
                      queryParameters: {'viaje': trip.id},
                    ).toString(),
                  ),
                  onOpenMap: () => context.push(
                    Uri(
                      path: '/mapa',
                      queryParameters: {
                        'vista': 'itinerario',
                        'viaje': trip.id,
                      },
                    ).toString(),
                  ),
                  onOpenDraft: _controller.canOpenDraft(trip)
                      ? () => _openDraft(trip)
                      : null,
                ),
                if (trip.canViewOriginal)
                  Padding(
                    padding: const EdgeInsets.only(top: 20),
                    child: NaturalSection(
                      title: 'Agenda original',
                      child: TripAgenda(
                        key: ValueKey((trip.id, trip.contentRevision ?? trip)),
                        trip: trip,
                        locationIds: {
                          for (final item
                              in widget.mapController?.originalActivities ??
                                  const <MappedActivity>[])
                            if (item.hasMarker) item.activity.id,
                        },
                        canOpenCommerce: (commerceId) =>
                            widget.catalog != null &&
                            widget.catalog!.available &&
                            widget.catalog!.find(commerceId) != null,
                        onOpenCommerce: (commerceId) {
                          final place = widget.catalog?.find(commerceId);
                          if (place != null) {
                            openCommercialPlace(context, place);
                          }
                        },
                      ),
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _travelList(String? owner, bool guest) {
    final auth = widget.authController;
    if (auth.isLoading) {
      return const LinearProgressIndicator(
        semanticsLabel: 'Comprobando sesión',
      );
    }
    if (guest) {
      return NaturalCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Inicia sesión para consultar tus itinerarios.'),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () => context.push('/iniciar-sesion'),
              child: const Text('Iniciar sesión'),
            ),
            TextButton(
              onPressed: () => context.push('/presupuesto'),
              child: const Text('Presupuesto de demostración'),
            ),
          ],
        ),
      );
    }
    if (owner == null) {
      return NaturalCard(
        child: Text(
          _controller.status == ItineraryStatus.profileMissing
              ? 'Tu sesión está activa, pero no hay un perfil disponible para consultar itinerarios.'
              : auth.message ?? 'Inicia sesión para consultar tus itinerarios.',
        ),
      );
    }

    final status = _controller.status;
    final hasRows = _controller.itineraries.isNotEmpty;
    final loading =
        status == ItineraryStatus.initial || status == ItineraryStatus.loading;
    final refreshButton = TextButton.icon(
      key: const Key('load-itineraries'),
      onPressed: _controller.canLoad
          ? () => _controller.load(
              selectSingle:
                  widget.focusItineraryId == null || _focusResolved,
            )
          : null,
      icon: const Icon(Icons.refresh, size: 18),
      label: Text(
        _controller.message == null
            ? 'Actualizar viajes'
            : 'Reintentar consulta',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (loading) ...[
          const LinearProgressIndicator(),
          const SizedBox(height: 6),
          Text(
            hasRows
                ? 'Actualizando tus itinerarios…'
                : 'Consultando tus itinerarios…',
          ),
        ],
        if (_controller.message case final message?)
          Semantics(
            liveRegion: true,
            child: Text(
              hasRows
                  ? 'No se pudieron actualizar tus viajes. $message'
                  : message,
              key: const Key('itinerary-error'),
            ),
          ),
        if (status == ItineraryStatus.empty)
          const NaturalCard(
            child: Text(
              'No tienes itinerarios disponibles. Crea tu primer viaje para empezar.',
            ),
          ),
        if (hasRows)
          TravelPicker(
            controller: _controller,
            profileId: owner,
            trailingAction: refreshButton,
          ),
        if (!hasRows && !loading)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: refreshButton,
          ),
      ],
    );
  }
}

class _TripSummary extends StatelessWidget {
  const _TripSummary({
    required this.trip,
    required this.canSimulate,
    required this.onBudget,
    required this.onOpenMap,
    required this.onOpenDraft,
  });

  final UserItinerary trip;
  final bool canSimulate;
  final VoidCallback onBudget;
  final VoidCallback onOpenMap;
  final VoidCallback? onOpenDraft;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final duration = trip.durationDays;
    final count = trip.agendaActivityCount;
    final budget = trip.budget;
    final estimate = trip.estimatedCost;
    final margin = budget == null || estimate == null
        ? null
        : budget - estimate;
    final ratio = budget == null || estimate == null
        ? null
        : budget == 0
        ? (estimate == 0 ? 0.0 : 1.0)
        : (estimate / budget).clamp(0.0, 1.0).toDouble();
    final metadata = [
      tripStatus(trip),
      if (duration != null) duration == 1 ? '1 día' : '$duration días',
      if (trip.canViewOriginal && trip.hasReadableAgenda)
        count == 1 ? '1 actividad' : '$count actividades',
    ];
    return NaturalCard(
      color: ViexPalette.sand,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(tripName(trip), style: theme.titleLarge),
          if (trip.destination.trim().isNotEmpty) Text(trip.destination.trim()),
          if (tripDates(trip) case final dates?) Text(dates),
          const SizedBox(height: 6),
          Text(metadata.join(' · '), style: theme.labelLarge),
          const SizedBox(height: 12),
          Text(
            budget == null
                ? 'Presupuesto sin definir'
                : 'Presupuesto: ${budget.toStringAsFixed(2)} MXN',
          ),
          Text(
            estimate == null
                ? 'Estimación pendiente'
                : 'Costo estimado: ${estimate.toStringAsFixed(2)} MXN',
          ),
          if (ratio != null) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: ratio,
              minHeight: 4,
              semanticsLabel: 'Proporción del presupuesto estimado',
              backgroundColor: Colors.white,
            ),
          ],
          if (margin != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                margin < 0
                    ? 'Excede el presupuesto: ${(-margin).toStringAsFixed(2)} MXN'
                    : 'Margen estimado: ${margin.toStringAsFixed(2)} MXN',
                style: theme.bodyMedium?.copyWith(
                  color: margin < 0 ? ViexPalette.error : ViexPalette.blueDeep,
                ),
              ),
            ),
          if (trip.canViewOriginal && trip.hasEstimateDiscrepancy)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'El total guardado difiere de la suma de actividades. Se muestra el total del itinerario.',
              ),
            ),
          if (trip.canViewOriginal && (count > 0 || estimate != null))
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Propuestas de IA. Comprueba direcciones y tarifas antes de viajar.',
              ),
            ),
          if (!trip.canViewOriginal)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                trip.state == 'planeado'
                    ? 'Las preferencias del viaje están guardadas.'
                    : 'Aún no hay un resultado confirmado. Consulta su estado más tarde.',
              ),
            ),
          if (onOpenDraft != null ||
              (trip.canViewOriginal && count > 0) ||
              canSimulate) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (onOpenDraft != null)
                  FilledButton.tonal(
                    onPressed: onOpenDraft,
                    child: Text(
                      trip.state == 'planeado'
                          ? 'Abrir borrador'
                          : 'Consultar estado',
                    ),
                  ),
                if (trip.canViewOriginal && count > 0)
                  OutlinedButton.icon(
                    onPressed: onOpenMap,
                    icon: const Icon(Icons.map_outlined),
                    label: const Text('Ver mapa'),
                  ),
                if (canSimulate)
                  TextButton(
                    onPressed: onBudget,
                    child: const Text('Simular ajuste'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
