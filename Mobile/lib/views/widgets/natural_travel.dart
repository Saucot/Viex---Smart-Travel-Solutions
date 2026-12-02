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
    this.trailingAction,
  });

  final ItineraryController controller;
  final String profileId;
  final Widget? trailingAction;

  @override
  Widget build(BuildContext context) {
    final rows = controller.itineraries;
    if (rows.isEmpty) return const SizedBox.shrink();
    final preview = rows.length <= 2
        ? rows
        : [controller.selected ?? rows.first];
    final allTripsButton = TextButton(
      key: const Key('open-all-trips'),
      onPressed: () => _showTrips(context),
      child: Text(
        'Ver todos los viajes (${rows.length})',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final trip in preview)
          _buildTripCard(
            trip: trip,
            active: controller.selected?.id == trip.id,
            onTap: () => controller.selectItinerary(trip.id),
          ),
        if (trailingAction != null)
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: allTripsButton,
                ),
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: trailingAction!,
                ),
              ),
            ],
          )
        else
          allTripsButton,
      ],
    );
  }

  void _showTrips(BuildContext context) {
    controller.clearDeleteError();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: .8,
        child: SafeArea(
          top: false,
          child: _AllTripsSheet(controller: controller, profileId: profileId),
        ),
      ),
    );
  }
}

Widget _buildTripCard({
  required UserItinerary trip,
  required bool active,
  required VoidCallback? onTap,
  VoidCallback? onLongPress,
  bool selectionMode = false,
  bool picked = false,
}) {
  final card = Card(
    margin: const EdgeInsets.only(bottom: 6),
    color: selectionMode
        ? (picked ? ViexPalette.sky : Colors.white)
        : (active ? ViexPalette.sand : Colors.white),
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: BorderSide(
        color: selectionMode
            ? (picked ? ViexPalette.blueDeep : ViexPalette.lightGrey)
            : (active ? ViexPalette.blue : ViexPalette.lightGrey),
        width: selectionMode && picked ? 2 : 1,
      ),
    ),
    child: ListTile(
      key: ValueKey('select-itinerary-${trip.id}'),
      minTileHeight: 52,
      selected: selectionMode ? picked : active,
      selectedColor: ViexPalette.blueDeep,
      onTap: onTap,
      onLongPress: onLongPress,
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
      trailing: selectionMode
          ? Icon(
              picked ? Icons.check_box : Icons.check_box_outline_blank,
              color: picked ? ViexPalette.blueDeep : ViexPalette.muted,
            )
          : Icon(
              active ? Icons.check_circle_outline : Icons.chevron_right,
            ),
    ),
  );
  if (!selectionMode) return card;
  return Semantics(selected: picked, child: card);
}

class _AllTripsSheet extends StatefulWidget {
  const _AllTripsSheet({
    required this.controller,
    required this.profileId,
  });

  final ItineraryController controller;
  final String profileId;

  @override
  State<_AllTripsSheet> createState() => _AllTripsSheetState();
}

class _AllTripsSheetState extends State<_AllTripsSheet> {
  bool _selectionMode = false;
  final Set<String> _selectedIds = <String>{};
  bool _confirming = false;

  void _enterSelectionMode(String tripId) {
    if (widget.controller.isDeleting) return;
    widget.controller.clearDeleteError();
    setState(() {
      _selectionMode = true;
      _selectedIds
        ..clear()
        ..add(tripId);
    });
  }

  void _toggleSelection(String tripId) {
    if (widget.controller.isDeleting) return;
    widget.controller.clearDeleteError();
    setState(() {
      if (!_selectedIds.remove(tripId)) {
        _selectedIds.add(tripId);
      }
    });
  }

  void _cancelSelection() {
    if (widget.controller.isDeleting) return;
    widget.controller.clearDeleteError();
    setState(() {
      _selectionMode = false;
      _selectedIds.clear();
    });
  }

  Future<void> _confirmAndDelete(List<String> ids) async {
    if (ids.isEmpty ||
        _confirming ||
        !widget.controller.canDelete ||
        widget.controller.profileId != widget.profileId) {
      return;
    }
    setState(() => _confirming = true);
    bool? confirmed;
    try {
      confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(
            ids.length == 1
                ? '¿Eliminar 1 itinerario?'
                : '¿Eliminar ${ids.length} itinerarios?',
          ),
          content: Text(
            ids.length == 1
                ? 'Se eliminará este itinerario de tu cuenta en Supabase. '
                    'Esta acción no se puede deshacer.'
                : 'Se eliminarán ${ids.length} itinerarios de tu cuenta en '
                    'Supabase. Esta acción no se puede deshacer.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              key: const Key('confirm-delete-itineraries'),
              style: FilledButton.styleFrom(
                backgroundColor: ViexPalette.error,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Eliminar'),
            ),
          ],
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _confirming = false);
      }
    }
    if (confirmed != true ||
        !mounted ||
        widget.controller.profileId != widget.profileId) {
      return;
    }
    final result = await widget.controller.deleteItineraries(ids);
    if (!mounted) return;
    setState(() {
      if (result.allDeleted) {
        _selectedIds.clear();
        _selectionMode = false;
      } else {
        _selectedIds.removeAll(result.deletedIds);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (sheetContext, _) {
        if (widget.controller.profileId != widget.profileId) {
          return const Center(child: Text('La sesión cambió.'));
        }
        final rows = widget.controller.itineraries;
        final rowIds = rows.map((row) => row.id).toSet();
        final selectedIds = _selectedIds.intersection(rowIds);
        final selectedCount = selectedIds.length;
        final deleting = widget.controller.isDeleting;
        final deleteError = widget.controller.deleteError;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
              child: _selectionMode
                  ? Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              selectedCount == 1
                                  ? '1 seleccionado'
                                  : '$selectedCount seleccionados',
                              key: const Key('selected-itineraries-count'),
                              style: theme.titleMedium,
                            ),
                          ),
                        ),
                        TextButton(
                          key: const Key('cancel-itinerary-selection'),
                          onPressed: deleting ? null : _cancelSelection,
                          child: const Text('Cancelar'),
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Todos los viajes', style: theme.titleLarge),
                              if (rows.isNotEmpty)
                                Text(
                                  '${rows.length == 1 ? '1 viaje' : '${rows.length} viajes'} · Mantén presionado para seleccionar',
                                  style: theme.bodySmall?.copyWith(
                                    color: ViexPalette.muted,
                                  ),
                                ),
                            ],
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
            if (deleting)
              const LinearProgressIndicator(
                semanticsLabel: 'Eliminando itinerarios',
              ),
            if (deleteError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    deleteError,
                    key: const Key('itinerary-delete-error'),
                    style: TextStyle(color: ViexPalette.error),
                  ),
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
                    final active = widget.controller.selected?.id == trip.id;
                    if (_selectionMode) {
                      return _buildTripCard(
                        trip: trip,
                        active: active,
                        selectionMode: true,
                        picked: selectedIds.contains(trip.id),
                        onTap: deleting
                            ? null
                            : () => _toggleSelection(trip.id),
                        onLongPress: deleting
                            ? null
                            : () => _toggleSelection(trip.id),
                      );
                    }
                    return _buildTripCard(
                      trip: trip,
                      active: active,
                      onTap: deleting
                          ? null
                          : () {
                              if (widget.controller.selectItinerary(trip.id)) {
                                Navigator.pop(sheetContext);
                              }
                            },
                      onLongPress: deleting
                          ? null
                          : () => _enterSelectionMode(trip.id),
                    );
                  },
                ),
              ),
            if (_selectionMode && rows.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: const Key('delete-selected-itineraries'),
                    style: FilledButton.styleFrom(
                      backgroundColor: ViexPalette.error,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: selectedCount > 0 &&
                            widget.controller.canDelete &&
                            !_confirming
                        ? () => _confirmAndDelete(
                            selectedIds.toList(growable: false),
                          )
                        : null,
                    icon: const Icon(Icons.delete_outline),
                    label: Text(deleting ? 'Eliminando…' : 'Eliminar'),
                  ),
                ),
              ),
          ],
        );
      },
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
