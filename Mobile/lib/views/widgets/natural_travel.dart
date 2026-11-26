import 'package:flutter/material.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/itinerary_controller.dart';
import '../../models/itinerary_activity.dart';
import '../../models/user_itinerary.dart';
import 'viex_ui.dart';

String travelDate(DateTime date) => '${date.day}/${date.month}/${date.year}';

String? tripCountdown(UserItinerary trip, DateTime now) {
  final start = trip.startDate;
  if (start == null) return null;
  final today = DateTime.utc(now.year, now.month, now.day);
  final days = DateTime.utc(
    start.year,
    start.month,
    start.day,
  ).difference(today).inDays;
  return switch (days) {
    < 0 => null,
    0 => 'Comienza hoy',
    1 => 'En 1 día',
    _ => 'En $days días',
  };
}

class TravelStrip extends StatelessWidget {
  const TravelStrip({super.key, required this.controller, this.onOpenDraft});
  final ItineraryController controller;
  final ValueChanged<UserItinerary>? onOpenDraft;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = (constraints.maxWidth * .82).clamp(222.0, 340.0).toDouble();
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final trip in controller.itineraries)
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: SizedBox(
                  width: width,
                  child: _TravelCard(
                    trip: trip,
                    selected: controller.selected?.id == trip.id,
                    onSelect: trip.canRequestSimulation
                        ? () => controller.selectItinerary(trip.id)
                        : null,
                    onOpenDraft:
                        onOpenDraft != null && controller.canOpenDraft(trip)
                        ? () => onOpenDraft!(trip)
                        : null,
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

class _TravelCard extends StatelessWidget {
  const _TravelCard({
    required this.trip,
    required this.selected,
    required this.onSelect,
    required this.onOpenDraft,
  });

  final UserItinerary trip;
  final bool selected;
  final VoidCallback? onSelect;
  final VoidCallback? onOpenDraft;

  @override
  Widget build(BuildContext context) {
    final title = trip.name.trim();
    final destination = trip.destination.trim();
    final countdown = tripCountdown(trip, DateTime.now());
    final dates = [
      if (trip.startDate case final start?) travelDate(start),
      if (trip.endDate case final end?) travelDate(end),
    ];
    return Card(
      margin: EdgeInsets.zero,
      color: selected ? ViexPalette.sand : ViexPalette.ivory,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Portada neutra hasta disponer de una fotografía autorizada del destino.
          ExcludeSemantics(
            child: AspectRatio(
              aspectRatio: 3,
              child: ColoredBox(
                color: selected ? ViexPalette.blueDeep : ViexPalette.blue,
                child: const Center(
                  child: Icon(
                    Icons.landscape_outlined,
                    color: Colors.white,
                    size: 32,
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title.isEmpty ? 'Itinerario sin nombre' : title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(destination.isEmpty ? 'Destino sin indicar' : destination),
                const SizedBox(height: 4),
                Text(dates.isEmpty ? 'Fechas sin indicar' : dates.join(' – ')),
                if (countdown != null)
                  Text(
                    countdown,
                    style: const TextStyle(
                      color: ViexPalette.blueDeep,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                if (trip.state case final status?) Text('Estado: $status'),
                if (!trip.canRequestSimulation)
                  const Text('Actividades aún no disponibles.'),
                if (onOpenDraft != null)
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      key: Key('resume-itinerary-${trip.id}'),
                      onPressed: onOpenDraft,
                      child: Text(
                        trip.state == 'generando'
                            ? 'Consultar estado'
                            : 'Abrir borrador',
                      ),
                    ),
                  )
                else
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      key: Key('select-itinerary-${trip.id}'),
                      onPressed: onSelect,
                      child: Text(selected ? 'Elegido' : 'Elegir'),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class TripAgenda extends StatelessWidget {
  const TripAgenda({super.key, required this.activities, required this.auth});
  final List<ItineraryActivity> activities;
  final AuthController auth;

  @override
  Widget build(BuildContext context) {
    final days = <int, List<ItineraryActivity>>{};
    for (final activity in activities) {
      days.putIfAbsent(activity.day, () => []).add(activity);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final day in days.entries) ...[
          Text('Día ${day.key}', style: Theme.of(context).textTheme.titleSmall),
          for (final activity in day.value)
            Card(
              child: ListTile(
                leading: Icon(
                  _categoryIcon(activity.category),
                  color: ViexPalette.blueDeep,
                ),
                title: Text(activity.name),
                subtitle: Text(
                  [
                    ?activity.placeName,
                    'Estimado: ${activity.cost.toStringAsFixed(2)} MXN',
                  ].join(' · '),
                ),
                trailing: const Icon(Icons.arrow_outward),
                onTap: () => _detail(context, activity),
              ),
            ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  IconData _categoryIcon(String? category) {
    final label = category?.toLowerCase() ?? '';
    if (label.contains('comida') || label.contains('gastro')) {
      return Icons.restaurant_outlined;
    }
    if (label.contains('cultura') || label.contains('museo')) {
      return Icons.museum_outlined;
    }
    if (label.contains('naturaleza')) return Icons.park_outlined;
    return Icons.place_outlined;
  }

  void _detail(BuildContext context, ItineraryActivity activity) {
    final account = auth.confirmedProfile?.id;
    if (account == null) return;
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) => ListenableBuilder(
        listenable: auth,
        builder: (context, _) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (auth.confirmedProfile?.id == account) ...[
                  Text(
                    activity.name,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 10),
                  if (activity.category case final category?) Text(category),
                  if (activity.description case final description?)
                    Text(description),
                  if (activity.placeName case final place?) Text(place),
                  Text(activity.address ?? 'Dirección sin indicar'),
                  Text(
                    'Costo estimado: ${activity.cost.toStringAsFixed(2)} MXN',
                  ),
                ] else
                  const Text('La sesión cambió.'),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cerrar'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
