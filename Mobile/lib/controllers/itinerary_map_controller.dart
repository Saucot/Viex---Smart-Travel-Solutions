import 'package:flutter/foundation.dart';

import '../models/itinerary_activity.dart';
import '../models/user_itinerary.dart';
import 'budget_controller.dart';
import 'itinerary_controller.dart';

enum MapActivityState { original, kept, removed, inconsistent }

enum MapCameraKind { verifiedActivities, destination, regionalFallback }

/// Referencia de cámara; nunca es una actividad ni acredita un establecimiento.
class MapCameraTarget {
  const MapCameraTarget(this.latitude, this.longitude, this.zoom, this.kind);
  final double latitude;
  final double longitude;
  final double zoom;
  final MapCameraKind kind;

  // GeoNames, ciudad de Torreón (3981254), consultado el 2026-10-23.
  // https://www.geonames.org/3981254/torreon.html
  // Punto urbano de referencia, no centro geométrico ni coordenada de actividad.
  static const torreon = MapCameraTarget(
    25.54389,
    -103.41898,
    11,
    MapCameraKind.destination,
  );
  static const regional = MapCameraTarget(
    25.54389,
    -103.41898,
    8,
    MapCameraKind.regionalFallback,
  );

  static MapCameraTarget resolve(
    String? destination,
    Iterable<MappedActivity> activities,
  ) {
    for (final item in activities) {
      if (item.hasMarker) {
        return MapCameraTarget(
          item.activity.latitude!,
          item.activity.longitude!,
          11,
          MapCameraKind.verifiedActivities,
        );
      }
    }
    final normalized = (destination ?? '')
        .toLowerCase()
        .replaceAll('ó', 'o')
        .replaceAll('é', 'e')
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'\s*,\s*'), ', ');
    // Exige el estado para no confundir otras localidades llamadas Torreón.
    return RegExp(
          r'^torreon(?:, | )coahuila(?: de zaragoza)?(?:(?:, | )mexico)?$',
        ).hasMatch(normalized)
        ? torreon
        : regional;
  }

  String get label => switch (kind) {
    MapCameraKind.verifiedActivities =>
      'Vista de actividades con coordenadas aceptadas.',
    MapCameraKind.destination =>
      'Vista de referencia de Torreón, Coahuila; no ubica actividades.',
    MapCameraKind.regionalFallback =>
      'Vista regional de referencia alrededor de Torreón. '
          'No representa la ubicación del destino seleccionado.',
  };
}

/// La aprobación es evidencia externa, no un campo inventado del contrato JSON.
/// Producción no proporciona aprobaciones: el contrato actual no acredita origen.
typedef CoordinateApproval = bool Function(UserItinerary, ItineraryActivity);

class MappedActivity {
  const MappedActivity(this.activity, this.state, this.coordinateApproved);
  final ItineraryActivity activity;
  final MapActivityState state;
  final bool coordinateApproved;
  bool get hasMarker => activity.hasValidCoordinates && coordinateApproved;
  String get stateLabel => switch (state) {
    MapActivityState.original => 'Original',
    MapActivityState.kept => 'Conservada · simulación no guardada',
    MapActivityState.removed => 'Retirada · simulación no guardada',
    MapActivityState.inconsistent => 'Estado de simulación no verificable',
  };
  String get locationLabel => hasMarker
      ? 'Coordenadas con procedencia aceptada'
      : activity.hasValidCoordinates
      ? 'Ubicación no disponible: procedencia de coordenadas sin verificar'
      : 'Ubicación no disponible';
}

/// Une por ID, nunca por nombre/costo. Estos últimos solo detectan inconsistencias.
class ItineraryMapController extends ChangeNotifier {
  ItineraryMapController({
    required this._itineraries,
    required this._budget,
    this._approveCoordinates,
  }) {
    _itineraries.addListener(_changed);
    _budget.addListener(_changed);
  }
  final ItineraryController _itineraries;
  final BudgetController _budget;
  final CoordinateApproval? _approveCoordinates;

  UserItinerary? get itinerary =>
      _itineraries.canSimulate ? _itineraries.selected : null;

  UserItinerary? get originalItinerary {
    final selection = _itineraries.selected;
    return selection != null &&
            selection.canViewOriginal &&
            selection.agendaActivityCount > 0
        ? selection
        : null;
  }

  List<MappedActivity> get originalActivities {
    final source = originalItinerary;
    if (source == null) return const [];
    final items = source.agendaDays.expand((day) => day.activities).toList();
    final ids = <String>{};
    final repeated = <String>{};
    for (final item in items) {
      if (!ids.add(item.id)) repeated.add(item.id);
    }
    return [
      for (final item in items)
        MappedActivity(
          item,
          MapActivityState.original,
          !repeated.contains(item.id) &&
              item.hasValidCoordinates &&
              (_approveCoordinates?.call(source, item) ?? false),
        ),
    ];
  }

  /// Un nuevo contexto recrea la capa nativa; no hereda anotaciones anteriores.
  Object get renderContext =>
      (itinerary?.contentRevision, itinerary?.destination, _budget.simulation);

  MapCameraTarget get cameraTarget =>
      MapCameraTarget.resolve(itinerary?.destination, markers);

  bool get hasInconsistency {
    final source = itinerary;
    final simulation = _budget.simulation;
    if (source == null || simulation == null) return false;
    if (simulation.itineraryId != source.id ||
        source.contentRevision == null ||
        !identical(_budget.simulationContentRevision, source.contentRevision)) {
      return true;
    }
    final originals = source.originalActivities;
    final byId = {for (final activity in originals) activity.id: activity};
    if (byId.length != originals.length ||
        originals.isEmpty ||
        simulation.suggestedActivities.isNotEmpty) {
      return true;
    }
    final seen = <String>{};
    for (final returned in [
      ...simulation.keptActivities,
      ...simulation.removedActivities,
    ]) {
      final original = byId[returned.activityId];
      if (!seen.add(returned.activityId) ||
          original == null ||
          returned.name.trim() != original.name ||
          returned.estimatedCost != original.cost ||
          returned.protected != original.protected) {
        return true;
      }
      // Dos actividades posicionales indistinguibles en el contrato podrían
      // intercambiar ubicaciones sin que la respuesta permita detectarlo.
      if (original.positionalId &&
          originals.any(
            (other) =>
                other.id != original.id &&
                other.name == original.name &&
                other.cost == original.cost &&
                other.protected == original.protected,
          )) {
        return true;
      }
    }
    if (simulation.removedActivities.any((item) => item.protected)) return true;
    return seen.length != originals.length;
  }

  List<MappedActivity> get activities {
    final source = itinerary;
    if (source == null) return const [];
    final inconsistent = hasInconsistency;
    final simulation = _budget.simulation;
    final removedIds =
        simulation?.removedActivities
            .map((activity) => activity.activityId)
            .toSet() ??
        <String>{};
    return List.unmodifiable(
      source.originalActivities.map(
        (activity) => MappedActivity(
          activity,
          inconsistent
              ? MapActivityState.inconsistent
              : simulation == null
              ? MapActivityState.original
              : removedIds.contains(activity.id)
              ? MapActivityState.removed
              : MapActivityState.kept,
          activity.hasValidCoordinates &&
              (_approveCoordinates?.call(source, activity) ?? false),
        ),
      ),
    );
  }

  List<MappedActivity> get markers => activities
      .where((activity) => activity.hasMarker)
      .toList(growable: false);

  void _changed() => notifyListeners();

  @override
  void dispose() {
    _itineraries.removeListener(_changed);
    _budget.removeListener(_changed);
    super.dispose();
  }
}
