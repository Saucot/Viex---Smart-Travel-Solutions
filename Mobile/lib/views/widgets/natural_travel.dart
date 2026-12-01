import 'package:flutter/material.dart';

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

String tripStatus(UserItinerary trip) => switch (trip.state) {
  'planeado' => 'Borrador',
  'generando' => 'Confirmación pendiente',
  'generado' => 'Generado',
  _ => 'Estado sin confirmar',
};

String tripName(UserItinerary trip) =>
    trip.name.trim().isEmpty ? 'Itinerario sin nombre' : trip.name.trim();

String? tripDates(UserItinerary trip) {
  final start = trip.startDate;
  final end = trip.endDate;
  if (start == null) return end == null ? null : 'Fin: ${travelDate(end)}';
  if (end == null) return 'Inicio: ${travelDate(start)}';
  if (end.isBefore(start)) return 'Fechas inconsistentes';
  return start == end
      ? travelDate(start)
      : '${travelDate(start)} – ${travelDate(end)}';
}

class TravelPicker extends StatelessWidget {
  const TravelPicker({
    super.key,
    required this.controller,
    required this.profileId,
  });

  final ItineraryController controller;
  final String profileId;

  @override
  Widget build(BuildContext context) {
    final rows = controller.itineraries;
    if (rows.isEmpty) return const SizedBox.shrink();
    final preview = rows.length <= 2
        ? rows
        : [controller.selected ?? rows.first];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final trip in preview)
          _row(trip, () => controller.selectItinerary(trip.id)),
        if (rows.length > 2)
          TextButton(
            onPressed: () => _showTrips(context),
            child: Text('Ver todos los viajes (${rows.length})'),
          ),
      ],
    );
  }

  Widget _row(UserItinerary trip, VoidCallback select) {
    final selected = controller.selected?.id == trip.id;
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      color: selected ? ViexPalette.sand : Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? ViexPalette.blue : ViexPalette.lightGrey,
        ),
      ),
      child: ListTile(
        key: ValueKey('select-itinerary-${trip.id}'),
        minTileHeight: 52,
        selected: selected,
        selectedColor: ViexPalette.blueDeep,
        onTap: select,
        title: Text(
          tripName(trip),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          [
            if (trip.destination.trim().isNotEmpty) trip.destination.trim(),
            ?tripDates(trip),
            tripStatus(trip),
          ].join(' · '),
        ),
        trailing: Icon(
          selected ? Icons.check_circle_outline : Icons.chevron_right,
        ),
      ),
    );
  }

  void _showTrips(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => FractionallySizedBox(
        heightFactor: .8,
        child: SafeArea(
          top: false,
          child: ListenableBuilder(
            listenable: controller,
            builder: (_, _) {
              final rows = controller.itineraries;
              final currentProfile = controller.profileId;
              if (currentProfile != profileId) {
                return const Center(child: Text('La sesión cambió.'));
              }
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Todos los viajes',
                            style: Theme.of(sheetContext).textTheme.titleLarge,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Cerrar',
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(sheetContext),
                        ),
                      ],
                    ),
                  ),
                  if (rows.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('No tienes itinerarios disponibles.'),
                    )
                  else
                    Expanded(
                      child: ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: rows.length,
                        itemBuilder: (_, index) {
                          final trip = rows[index];
                          return _row(trip, () {
                            if (controller.selectItinerary(trip.id)) {
                              Navigator.pop(sheetContext);
                            }
                          });
                        },
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class TripAgenda extends StatefulWidget {
  const TripAgenda({
    super.key,
    required this.trip,
    required this.locationIds,
    this.canOpenCommerce,
    this.onOpenCommerce,
  });

  final UserItinerary trip;
  final Set<String> locationIds;
  final bool Function(String commerceId)? canOpenCommerce;
  final void Function(String commerceId)? onOpenCommerce;

  @override
  State<TripAgenda> createState() => _TripAgendaState();
}

class _TripAgendaState extends State<TripAgenda>
    with AutomaticKeepAliveClientMixin {
  int _activeDay = 0;
  late final List<ItineraryDay> _days = _ordered(widget.trip.agendaDays);

  @override
  bool get wantKeepAlive => true;

  List<ItineraryDay> _ordered(List<ItineraryDay> days) {
    final numbers = days.map((day) => day.number).toSet();
    if (numbers.contains(null) || numbers.length != days.length) return days;
    return [...days]..sort((a, b) => a.number!.compareTo(b.number!));
  }

  String _label(ItineraryDay day, int index) {
    final number = day.number;
    if (number == null) return 'Bloque ${index + 1} · día sin indicar';
    final date = widget.trip.dateForDay(day);
    if (date != null) return 'Día $number · ${travelDate(date)}';
    return _days.where((item) => item.number == number).length > 1
        ? 'Día $number · bloque ${index + 1}'
        : 'Día $number';
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final trip = widget.trip;
    final count = trip.agendaActivityCount;
    if (!trip.hasReadableAgenda || (count == 0 && trip.hasIncompleteAgenda)) {
      return Text(
        trip.generatedContentStatus == GeneratedContentStatus.missing
            ? 'Este viaje todavía no tiene una agenda guardada.'
            : 'No se pudo interpretar la agenda guardada.',
      );
    }
    if (_days.isEmpty) {
      return const Text('La agenda guardada no contiene actividades.');
    }
    final day = _days[_activeDay];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_days.length == 1)
          Text(_label(day, 0), style: Theme.of(context).textTheme.titleSmall)
        else ...[
          Text('${_days.length} días en la agenda'),
          DropdownButton<int>(
            key: const Key('itinerary-day'),
            value: _activeDay,
            isExpanded: true,
            menuMaxHeight: 360,
            items: [
              for (final (index, entry) in _days.indexed)
                DropdownMenuItem(
                  value: index,
                  child: Text(
                    _label(entry, index),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (value) {
              if (value != null && value != _activeDay) {
                setState(() => _activeDay = value);
              }
            },
          ),
        ],
        if (trip.hasIrregularDays || trip.hasIncompleteAgenda)
          const Text(
            'La agenda tiene días o datos incompletos. Se muestran las actividades legibles.',
          ),
        const SizedBox(height: 6),
        if (day.activities.isEmpty)
          Text(
            day.hasUnreadableActivities
                ? 'Las actividades de este día no se pudieron leer.'
                : 'Este día no tiene actividades registradas.',
          )
        else
          for (final (index, activity) in day.activities.indexed)
            _ActivityCard(
              key: ValueKey((_activeDay, index)),
              activity: activity,
              hasLocation: widget.locationIds.contains(activity.id),
              canOpenCommerce:
                  activity.commerceId != null &&
                  (widget.canOpenCommerce?.call(activity.commerceId!) ?? false),
              onOpenCommerce: activity.commerceId != null &&
                      widget.onOpenCommerce != null
                  ? () => widget.onOpenCommerce!(activity.commerceId!)
                  : null,
            ),
      ],
    );
  }
}

class _ActivityCard extends StatelessWidget {
  const _ActivityCard({
    super.key,
    required this.activity,
    required this.hasLocation,
    this.canOpenCommerce = false,
    this.onOpenCommerce,
  });
  final ItineraryActivity activity;
  final bool hasLocation;
  final bool canOpenCommerce;
  final VoidCallback? onOpenCommerce;

  @override
  Widget build(BuildContext context) {
    final place = activity.placeName;
    final estimate = activity.cost;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      color: ViexPalette.ivory,
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 12),
        childrenPadding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        expandedAlignment: AlignmentDirectional.centerStart,
        title: Text(
          activity.name,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        subtitle: Text(
          [
            ?activity.category,
            if (place != null &&
                place.toLowerCase() != activity.name.toLowerCase())
              place,
            if (estimate == null)
              'Costo estimado no disponible'
            else
              'Estimado: ${estimate.toStringAsFixed(2)} MXN',
          ].join(' · '),
        ),
        children: [
          if (activity.description case final text?)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(text),
            ),
          Text(
            activity.address == null
                ? 'Dirección sin indicar'
                : 'Dirección sugerida: ${activity.address}',
          ),
          Text(
            hasLocation
                ? 'Ubicación disponible en el mapa'
                : activity.hasValidCoordinates
                ? 'Ubicación pendiente de verificación'
                : 'Ubicación no disponible',
          ),
          if (canOpenCommerce && onOpenCommerce != null) ...[
            const SizedBox(height: 6),
            TextButton.icon(
              onPressed: onOpenCommerce,
              icon: const Icon(Icons.storefront_outlined),
              label: const Text('Ver comercio y recompensas'),
            ),
          ],
        ],
      ),
    );
  }
}
