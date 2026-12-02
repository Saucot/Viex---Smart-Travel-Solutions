import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/itinerary_draft.dart';
import '../models/user_itinerary.dart';
import '../models/user_profile.dart';
import '../services/device_location_service.dart';
import '../services/itinerary_service.dart';
import 'auth_controller.dart';
import 'budget_controller.dart';
import 'gps_controller.dart';

enum ItineraryStatus {
  signedOut,
  profileMissing,
  initial,
  loading,
  empty,
  loaded,
  error,
}

enum ItineraryCreationStatus {
  initial,
  locating,
  saving,
  draftSaved,
  requesting,
  checking,
  ready,
  retryable,
  failed,
  unknown,
  pending,
  sessionInvalid,
}

class ItineraryDeletionResult {
  const ItineraryDeletionResult({
    required this.deletedIds,
    required this.requestedCount,
    this.errorMessage,
    this.blocked = false,
  });

  const ItineraryDeletionResult.blocked()
    : deletedIds = const [],
      requestedCount = 0,
      errorMessage = null,
      blocked = true;

  final List<String> deletedIds;
  final int requestedCount;
  final String? errorMessage;
  final bool blocked;

  bool get allDeleted =>
      !blocked &&
      errorMessage == null &&
      requestedCount > 0 &&
      deletedIds.length == requestedCount;
}

/// Comparte los itinerarios propios entre creación, agenda, presupuesto y mapa.
class ItineraryController extends ChangeNotifier {
  ItineraryController({
    required AuthController authController,
    required BudgetController budgetController,
    required ItineraryService itineraryService,
    GpsController? gpsController,
    DeviceLocationService? locationService,
    DateTime Function()? clock,
  }) : _auth = authController,
       _budget = budgetController,
       _service = itineraryService,
       _gps =
           gpsController ??
           (locationService == null ? null : GpsController(locationService)),
       _ownsGps = gpsController == null && locationService != null,
       _clock = clock ?? DateTime.now {
    _auth.addListener(_onAuthChanged);
    _onAuthChanged();
  }

  final AuthController _auth;
  final BudgetController _budget;
  final ItineraryService _service;
  final GpsController? _gps;
  final bool _ownsGps;
  final DateTime Function() _clock;
  String? _authUserId;
  String? _profileId;
  int _version = 0;
  int _locationVersion = 0;
  int _selectionVersion = 0;
  int _creationSelectionVersion = 0;
  int _deleteVersion = 0;
  bool _isDeleting = false;
  String? _deleteError;
  bool _disposed = false;
  ItineraryStatus _status = ItineraryStatus.signedOut;
  List<UserItinerary> _itineraries = const [];
  UserItinerary? _selected;
  String? _message;
  ItineraryCreationStatus _creation = ItineraryCreationStatus.initial;
  String? _creationMessage;
  ItineraryDraft? _unconfirmedDraft;
  String? _draftId;
  UserItinerary? _generated;
  ItineraryFailure? _generationFailure;
  ItineraryOriginIssue? _locationIssue;
  int _explorationRadiusKm = ItineraryDraft.defaultExplorationRadiusKm;
  List<UserItinerary>? _candidates;
  Set<String> _knownIds = {};
  // El valor indica si se alcanzó a observar el estado remoto generando.
  final Map<String, bool> _unsettled = {};

  GpsController? get gpsController => _gps;
  ItineraryCreationStatus get creation => _creation;
  String? get creationMessage => _creationMessage;
  String? get draftId => _draftId;
  UserItinerary? get generated => _generated;
  ItineraryFailure? get generationFailure => _generationFailure;
  ItineraryOriginIssue? get locationIssue => _locationIssue;
  int get explorationRadiusKm => _explorationRadiusKm;
  List<UserItinerary>? get recoveryCandidates => _candidates;
  bool get canOpenLocationSettings =>
      _gps != null &&
      (_locationIssue == ItineraryOriginIssue.deniedForever ||
          _locationIssue == ItineraryOriginIssue.serviceDisabled);
  bool get canExpandRadius =>
      canCreate &&
      !flowBusy &&
      _draftId != null &&
      _creation == ItineraryCreationStatus.retryable &&
      _generationFailure == ItineraryFailure.emptyCatalog &&
      ItineraryDraft.largerRadiiKm(_explorationRadiusKm).isNotEmpty;
  List<int> get expandableRadiiKm => canExpandRadius
      ? ItineraryDraft.largerRadiiKm(_explorationRadiusKm)
      : const [];
  bool get canCreate =>
      !_disposed &&
      _auth.confirmedProfile != null &&
      _service.supportsGeneration;
  bool get flowBusy => switch (_creation) {
    ItineraryCreationStatus.locating ||
    ItineraryCreationStatus.saving ||
    ItineraryCreationStatus.draftSaved ||
    ItineraryCreationStatus.requesting ||
    ItineraryCreationStatus.checking => true,
    _ => false,
  };
  bool get hasFlow => _creation != ItineraryCreationStatus.initial;
  bool get requiresCreationRecovery => flowBusy || _unconfirmedDraft != null;
  DateTime get localToday => ItineraryDraft.localToday(_clock());
  bool get isDeleting => _isDeleting;
  String? get deleteError => _deleteError;
  bool get canDelete =>
      !_disposed &&
      _auth.confirmedProfile != null &&
      _profileId != null &&
      _auth.confirmedProfile!.id == _profileId &&
      !_isDeleting &&
      _status != ItineraryStatus.loading &&
      !flowBusy;
  bool get canSubmit =>
      canCreate && !hasFlow && _status != ItineraryStatus.loading && !_isDeleting;
  bool get canConsult =>
      canCreate && !flowBusy && (_draftId != null || _unconfirmedDraft != null);
  bool get canStartAnother =>
      canCreate &&
      !flowBusy &&
      (_unconfirmedDraft == null || _candidates != null);
  bool get canEditRequest =>
      !flowBusy && _draftId == null && _unconfirmedDraft == null;
  bool canOpenDraft(UserItinerary itinerary) =>
      canCreate &&
      !flowBusy &&
      _status != ItineraryStatus.loading &&
      !_isDeleting &&
      _unconfirmedDraft == null &&
      itinerary.ownerProfileId == _profileId &&
      (itinerary.state == 'planeado' || itinerary.state == 'generando');

  int get selectionRevision => _selectionVersion;
  String? get profileId => _profileId;
  ItineraryStatus get status => _status;
  List<UserItinerary> get itineraries => _itineraries;
  UserItinerary? get selected => _selected;
  String? get message => _message;
  bool get canSimulate =>
      _auth.status == AuthStatus.authenticated &&
      _auth.user?.id == _authUserId &&
      _auth.profile?.id == _profileId &&
      _auth.profile?.authId == _authUserId &&
      _selected != null &&
      _selected!.ownerProfileId == _profileId &&
      _selected!.canRequestSimulation &&
      _budget.selectedItineraryId == _selected!.id;
  bool get canLoad =>
      _authUserId != null &&
      _profileId != null &&
      _status != ItineraryStatus.loading &&
      !_isDeleting &&
      !flowBusy;

  void clearDeleteError() {
    if (_disposed || _deleteError == null) return;
    _deleteError = null;
    notifyListeners();
  }

  void _clearSelection() {
    _selected = null;
    _budget.selectItinerary(null);
    if (_budget.simulation != null ||
        _budget.isSimulating ||
        _budget.simulationError != null) {
      _budget.discardSimulation();
    }
  }

  void _onAuthChanged() {
    if (_disposed) return;
    final profile = _auth.confirmedProfile;
    final ready = profile != null;
    final nextUser = profile?.authId;
    final nextProfile = profile?.id;
    if (ready && _authUserId == nextUser && _profileId == nextProfile) return;
    ++_version;
    ++_locationVersion;
    ++_deleteVersion;
    _isDeleting = false;
    _deleteError = null;
    _gps?.cancelReading();
    _authUserId = nextUser;
    _profileId = nextProfile;
    _clearCreation();
    _unsettled.clear();
    _itineraries = const [];
    _message = null;
    _clearSelection();
    _status = ready
        ? ItineraryStatus.initial
        : _auth.status == AuthStatus.profileMissing
        ? ItineraryStatus.profileMissing
        : ItineraryStatus.signedOut;
    notifyListeners();
  }

  Future<void> load({bool selectSingle = false}) async {
    if (_disposed || !canLoad) return;
    final version = ++_version;
    final startSelectionVersion = _selectionVersion;
    final profileId = _profileId!;
    _message = null;
    _status = ItineraryStatus.loading;
    notifyListeners();
    try {
      if (await _auth.validAccessToken() == null) {
        throw const ItineraryServiceException(ItineraryFailure.session);
      }
      if (!_isCurrent(version)) return;
      final result = await _service.listOwnItineraries();
      if (!_isCurrent(version)) return;
      if (result.any((item) => item.ownerProfileId != profileId) ||
          result.map((item) => item.id).toSet().length != result.length) {
        throw const ItineraryServiceException(ItineraryFailure.invalidResponse);
      }
      final selectionId =
          _selected?.id ??
          (selectSingle &&
                  _selectionVersion == startSelectionVersion &&
                  result.length == 1
              ? result.single.id
              : null);
      _replaceList(result, selectionId);
      notifyListeners();
    } catch (error) {
      if (!_isCurrent(version)) return;
      _message = safeItineraryException(error).message;
      _status = _itineraries.isEmpty
          ? ItineraryStatus.error
          : ItineraryStatus.loaded;
      notifyListeners();
    }
  }

  void _clearCreation() {
    ++_locationVersion;
    _creation = ItineraryCreationStatus.initial;
    _creationMessage = null;
    _unconfirmedDraft = null;
    _draftId = null;
    _generated = null;
    _generationFailure = null;
    _locationIssue = null;
    _explorationRadiusKm = ItineraryDraft.defaultExplorationRadiusKm;
    _candidates = null;
    _knownIds = {};
    _creationSelectionVersion = _selectionVersion;
  }

  void _stage(ItineraryCreationStatus stage, [String? message]) {
    _creation = stage;
    _creationMessage = message;
    notifyListeners();
  }

  bool _isActiveSession(int revision) =>
      !_disposed &&
      _auth.sessionRevision == revision &&
      _auth.confirmedProfile?.id == _profileId &&
      _auth.confirmedProfile != null;

  void startAnotherDraft() {
    if (!canStartAnother) return;
    _clearCreation();
    notifyListeners();
  }

  void cancelLocationReading({bool notify = true}) {
    if (_disposed) return;
    ++_locationVersion;
    _gps?.cancelReading();
    if (_creation == ItineraryCreationStatus.locating) {
      _locationIssue = ItineraryOriginIssue.cancelled;
      _creation = _draftId == null
          ? ItineraryCreationStatus.failed
          : ItineraryCreationStatus.retryable;
      _creationMessage = itineraryOriginIssueMessage(
        ItineraryOriginIssue.cancelled,
      );
      if (notify) notifyListeners();
    }
  }

  void activateLocation() {
    if (!_disposed) _gps?.activate();
  }

  Future<bool> openLocationSettings() async {
    if (_disposed || !canOpenLocationSettings) return false;
    return _gps!.openSettings();
  }

  Future<ItineraryGenerationOrigin?> _acquireOrigin({
    required int revision,
    required int radiusKm,
  }) async {
    final locationVersion = ++_locationVersion;
    _locationIssue = null;
    _stage(
      ItineraryCreationStatus.locating,
      'Obteniendo tu ubicación actual para el radio de $radiusKm km…',
    );
    if (!_isActiveSession(revision) || locationVersion != _locationVersion) {
      return null;
    }
    final gps = _gps;
    if (gps == null) {
      _locationIssue = ItineraryOriginIssue.unexpected;
      return null;
    }
    if (!gps.isActive) {
      _locationIssue = ItineraryOriginIssue.cancelled;
      return null;
    }
    if (gps.isBusy) {
      _locationIssue = ItineraryOriginIssue.busy;
      return null;
    }
    await gps.obtainLocation();
    if (!_isActiveSession(revision) || locationVersion != _locationVersion) {
      if (!_disposed && gps.location != null) gps.cancelReading();
      return null;
    }
    final reading = gps.location;
    final failure = gps.failure;
    if (reading == null) {
      _locationIssue = _mapLocationFailure(failure);
      return null;
    }
    // Libera la lectura inmediatamente para no conservar coordenadas personales.
    gps.cancelReading();
    final validationIssue = validateItineraryOriginReading(reading, _clock());
    if (validationIssue != null) {
      _locationIssue = validationIssue;
      return null;
    }
    try {
      return ItineraryGenerationOrigin(
        latitude: reading.latitude,
        longitude: reading.longitude,
        radiusKm: radiusKm,
      );
    } on FormatException {
      _locationIssue = ItineraryOriginIssue.invalidReading;
      return null;
    }
  }

  static ItineraryOriginIssue _mapLocationFailure(
    DeviceLocationFailure? failure,
  ) => switch (failure) {
    DeviceLocationFailure.denied => ItineraryOriginIssue.denied,
    DeviceLocationFailure.deniedForever => ItineraryOriginIssue.deniedForever,
    DeviceLocationFailure.serviceDisabled =>
      ItineraryOriginIssue.serviceDisabled,
    DeviceLocationFailure.timeout => ItineraryOriginIssue.timeout,
    DeviceLocationFailure.invalidReading => ItineraryOriginIssue.invalidReading,
    DeviceLocationFailure.cancelled => ItineraryOriginIssue.cancelled,
    DeviceLocationFailure.busy => ItineraryOriginIssue.busy,
    DeviceLocationFailure.unexpected || null => ItineraryOriginIssue.unexpected,
  };

  Future<void> submitDraft(ItineraryDraft draft) async {
    if (!canSubmit) return;
    final profile = _auth.confirmedProfile!;
    final revision = _auth.sessionRevision;
    if (!ItineraryDraft.validDateRange(
      draft.start,
      draft.end,
      minStartDate: localToday,
    )) {
      _stage(
        ItineraryCreationStatus.failed,
        const ItineraryServiceException(ItineraryFailure.invalidDates).message,
      );
      return;
    }
    _creationSelectionVersion = _selectionVersion;
    _knownIds = _itineraries.map((row) => row.id).toSet();
    _explorationRadiusKm = draft.radiusKm;
    _generationFailure = null;
    final origin = await _acquireOrigin(
      revision: revision,
      radiusKm: draft.radiusKm,
    );
    if (!_isActiveSession(revision) ||
        _creation != ItineraryCreationStatus.locating) {
      return;
    }
    if (origin == null) {
      _stage(
        ItineraryCreationStatus.failed,
        itineraryOriginIssueMessage(
          _locationIssue ?? ItineraryOriginIssue.unexpected,
        ),
      );
      return;
    }
    _stage(ItineraryCreationStatus.saving);
    if (!_isActiveSession(revision)) return;
    try {
      final id = await _service.createDraft(profile, draft);
      if (!_isActiveSession(revision)) return;
      _draftId = id;
      _stage(ItineraryCreationStatus.draftSaved);
    } catch (error) {
      if (!_isActiveSession(revision)) return;
      final failure = safeItineraryException(error);
      if (failure.kind == ItineraryFailure.outcomeUnknown) {
        _unconfirmedDraft = draft;
        await _findCandidates(revision);
      } else {
        _stage(
          failure.kind == ItineraryFailure.session
              ? ItineraryCreationStatus.sessionInvalid
              : ItineraryCreationStatus.failed,
          failure.message,
        );
      }
      return;
    }
    await _requestGeneration(profile, revision, origin: origin);
  }

  Future<void> openDraft(UserItinerary itinerary) async {
    if (!canOpenDraft(itinerary)) return;
    _clearCreation();
    _draftId = itinerary.id;
    await _readDraft(_auth.confirmedProfile!, _auth.sessionRevision);
  }

  Future<void> consultCreation() async {
    if (!canConsult) return;
    final revision = _auth.sessionRevision;
    if (_draftId == null) {
      await _findCandidates(revision);
    } else {
      await _readDraft(_auth.confirmedProfile!, revision);
    }
  }

  Future<void> _findCandidates(int revision) async {
    final draft = _unconfirmedDraft!;
    _candidates = null;
    _stage(ItineraryCreationStatus.checking);
    if (!_isActiveSession(revision)) return;
    try {
      final rows = await _service.listOwnItineraries();
      if (!_isActiveSession(revision)) return;
      if (rows.any((row) => row.ownerProfileId != _profileId) ||
          rows.map((row) => row.id).toSet().length != rows.length) {
        throw const ItineraryServiceException(ItineraryFailure.invalidResponse);
      }
      _candidates = List.unmodifiable(
        rows.where(
          (row) =>
              !_knownIds.contains(row.id) &&
              row.name == draft.name &&
              row.destination == draft.destination &&
              row.startDate == draft.start &&
              row.endDate == draft.end &&
              row.budget == draft.budget,
        ),
      );
      ++_version;
      _replaceList(rows, _selected?.id);
      _message = null;
      _stage(
        ItineraryCreationStatus.unknown,
        'Supabase no confirmó el guardado. Revisa los posibles viajes antes '
        'de iniciar otra solicitud.',
      );
    } catch (error) {
      if (!_isActiveSession(revision)) return;
      _stage(
        ItineraryCreationStatus.unknown,
        'Supabase no confirmó el guardado y no pudimos consultar tus viajes. '
        'Consulta de nuevo antes de iniciar otra solicitud.',
      );
    }
  }

  Future<void> useCandidate(String id) async {
    if (!canConsult ||
        _draftId != null ||
        !(_candidates?.any((row) => row.id == id) ?? false)) {
      return;
    }
    _draftId = id;
    _unconfirmedDraft = null;
    _candidates = null;
    await _readDraft(_auth.confirmedProfile!, _auth.sessionRevision);
  }

  Future<void> retryGeneration({int? radiusKm}) async {
    if (!canConsult || _creation != ItineraryCreationStatus.retryable) return;
    final targetRadius = radiusKm ?? _explorationRadiusKm;
    if (!ItineraryDraft.validRadiusKm(targetRadius)) return;
    final profile = _auth.confirmedProfile!;
    final revision = _auth.sessionRevision;
    // Una lectura fresca evita solicitar GPS o reenviar si el viaje ya se generó.
    if (!await _readDraft(profile, revision, forRequest: true) ||
        !_isActiveSession(revision)) {
      return;
    }
    final origin = await _acquireOrigin(
      revision: revision,
      radiusKm: targetRadius,
    );
    if (!_isActiveSession(revision) ||
        _creation != ItineraryCreationStatus.locating) {
      return;
    }
    if (origin == null) {
      _stage(
        ItineraryCreationStatus.retryable,
        itineraryOriginIssueMessage(
          _locationIssue ?? ItineraryOriginIssue.unexpected,
        ),
      );
      return;
    }
    _explorationRadiusKm = targetRadius;
    await _invokeGeneration(profile, revision, origin: origin);
  }

  Future<void> _requestGeneration(
    UserProfile profile,
    int revision, {
    required ItineraryGenerationOrigin origin,
  }) async {
    // Una lectura fresca evita reenviar solicitudes para viajes ya generados.
    if (!await _readDraft(profile, revision, forRequest: true) ||
        !_isActiveSession(revision)) {
      return;
    }
    await _invokeGeneration(profile, revision, origin: origin);
  }

  Future<void> _invokeGeneration(
    UserProfile profile,
    int revision, {
    required ItineraryGenerationOrigin origin,
  }) async {
    final id = _draftId!;
    _stage(ItineraryCreationStatus.requesting);
    if (!_isActiveSession(revision)) return;
    _generationFailure = null;
    _locationIssue = null;
    try {
      await _service.generateItinerary(profile, id, origin: origin);
      if (!_isActiveSession(revision)) return;
      _unsettled[id] = false;
    } catch (error) {
      if (!_isActiveSession(revision)) return;
      _generationFailure = safeItineraryException(error).kind;
      if (_generationFailure == ItineraryFailure.outcomeUnknown ||
          _generationFailure == ItineraryFailure.network) {
        _unsettled[id] = false;
      }
    }
    if (_generationFailure == ItineraryFailure.session) {
      _stage(
        ItineraryCreationStatus.sessionInvalid,
        'El servicio rechazó la sesión. Vuelve a iniciar sesión y recupera '
        'el borrador en Mis itinerarios.',
      );
      return;
    }
    await _readDraft(profile, revision);
  }

  /// Devuelve true solo cuando una lectura fresca permite invocar el generador.
  Future<bool> _readDraft(
    UserProfile profile,
    int revision, {
    bool forRequest = false,
  }) async {
    final id = _draftId!;
    _stage(ItineraryCreationStatus.checking);
    if (!_isActiveSession(revision)) return false;
    try {
      final row = await _service.getOwnItinerary(profile, id);
      if (!_isActiveSession(revision)) return false;
      if (row == null || row.ownerProfileId != profile.id || row.id != id) {
        _stage(
          ItineraryCreationStatus.unknown,
          'El itinerario todavía no está disponible para esta cuenta.',
        );
        return false;
      }
      _storeItinerary(row);
      if (row.state == 'generado' && row.canRequestSimulation) {
        _unsettled.remove(id);
        _generated = row;
        if (_creationSelectionVersion == _selectionVersion) _setSelection(row);
        final listVersion = _version;
        _stage(ItineraryCreationStatus.ready);
        unawaited(_refreshConfirmedList(row, revision, listVersion));
        return false;
      }
      if (row.state == 'generando') {
        if (_unsettled.containsKey(id)) _unsettled[id] = true;
        _stage(
          ItineraryCreationStatus.pending,
          'El resultado aún no está confirmado. Consulta más tarde.',
        );
        return false;
      }
      if (row.state != 'planeado' ||
          row.generatedContentStatus != GeneratedContentStatus.missing) {
        _stage(
          ItineraryCreationStatus.unknown,
          'El contenido guardado no permite confirmar ni repetir la generación.',
        );
        return false;
      }
      if (_unsettled[id] == false) {
        _stage(
          ItineraryCreationStatus.unknown,
          'El borrador existe, pero la solicitud anterior podría seguir activa. '
          'Consulta el estado antes de repetirla.',
        );
        return false;
      }
      _unsettled.remove(id);
      final failure = _generationFailure;
      if (failure == ItineraryFailure.requestRejected ||
          failure == ItineraryFailure.insufficientBudget ||
          failure == ItineraryFailure.forbidden ||
          failure == ItineraryFailure.notFound ||
          failure == ItineraryFailure.session) {
        _stage(
          ItineraryCreationStatus.failed,
          ItineraryServiceException(failure!).message,
        );
        return false;
      }
      if (forRequest) return true;
      final retryMessage = switch (failure) {
        null => 'Tu borrador está guardado.',
        ItineraryFailure.emptyCatalog =>
          ItineraryDraft.largerRadiiKm(_explorationRadiusKm).isNotEmpty
              ? 'No se encontraron experiencias afiliadas en un radio de '
                    '$_explorationRadiusKm km alrededor de tu ubicación actual. '
                    'Puedes ampliar el radio para buscar opciones más lejos.'
              : 'No se encontraron experiencias afiliadas en el radio máximo '
                    'de $_explorationRadiusKm km alrededor de tu ubicación actual.',
        _ => ItineraryServiceException(failure).message,
      };
      _stage(ItineraryCreationStatus.retryable, retryMessage);
      return true;
    } catch (error) {
      if (!_isActiveSession(revision)) return false;
      final failure = safeItineraryException(error);
      _stage(
        failure.kind == ItineraryFailure.session
            ? ItineraryCreationStatus.sessionInvalid
            : ItineraryCreationStatus.unknown,
        'El borrador está identificado, pero no pudimos confirmar su estado. '
        'Consulta nuevamente antes de generar.',
      );
      return false;
    }
  }

  Future<void> _refreshConfirmedList(
    UserItinerary confirmed,
    int revision,
    int listVersion,
  ) async {
    if (!_isActiveSession(revision) ||
        _creationSelectionVersion != _selectionVersion) {
      return;
    }
    try {
      final rows = await _service.listOwnItineraries();
      if (!_isActiveSession(revision) ||
          _creationSelectionVersion != _selectionVersion ||
          !_isCurrent(listVersion) ||
          !identical(_generated, confirmed) ||
          rows.any((row) => row.ownerProfileId != confirmed.ownerProfileId) ||
          rows.map((row) => row.id).toSet().length != rows.length) {
        return;
      }
      // Conserva la instantánea confirmada y la selección asociada.
      _replaceList(_withItinerary(rows, confirmed), _selected?.id);
      notifyListeners();
    } catch (_) {
      // La fila confirmada sigue disponible si falla la actualización de la lista.
    }
  }

  void _storeItinerary(UserItinerary row) {
    // Esta lectura por UUID prevalece sobre listados que empezaron antes.
    ++_version;
    _itineraries = _withItinerary(_itineraries, row);
    if (_selected?.id == row.id) _setSelection(row);
    _status = ItineraryStatus.loaded;
    _message = null;
  }

  List<UserItinerary> _withItinerary(
    List<UserItinerary> rows,
    UserItinerary row,
  ) => List.unmodifiable(
    [...rows.where((item) => item.id != row.id), row]..sort((a, b) {
      final byName = a.name.compareTo(b.name);
      return byName == 0 ? a.id.compareTo(b.id) : byName;
    }),
  );

  void _replaceList(List<UserItinerary> rows, String? selectionId) {
    _itineraries = List.unmodifiable(rows);
    _status = rows.isEmpty ? ItineraryStatus.empty : ItineraryStatus.loaded;
    _setSelection(rows.where((row) => row.id == selectionId).firstOrNull);
  }

  void _setSelection(UserItinerary? row) {
    if (row == null) {
      if (_selected != null) _clearSelection();
      return;
    }
    _selected = row;
    if (row.canRequestSimulation) {
      _budget.selectItinerary(row.id, contentRevision: row.contentRevision);
    } else {
      _budget.selectItinerary(null);
    }
  }

  bool selectItinerary(String? id) {
    if (_disposed ||
        _auth.confirmedProfile?.id != _profileId ||
        _profileId == null) {
      return false;
    }
    final row = _itineraries.where((item) => item.id == id).firstOrNull;
    if (id != null && (row == null || row.ownerProfileId != _profileId)) {
      return false;
    }
    ++_selectionVersion;
    if (_selected?.id != id) _setSelection(row);
    notifyListeners();
    return true;
  }

  Future<ItineraryDeletionResult> deleteItineraries(
    Iterable<String> ids,
  ) async {
    if (_disposed || !canDelete) {
      return const ItineraryDeletionResult.blocked();
    }
    final profile = _auth.confirmedProfile!;
    final revision = _auth.sessionRevision;
    final targetIds = ids
        .map((id) => id.trim())
        .toSet()
        .toList(growable: false);
    final ownedIds = {
      for (final row in _itineraries)
        if (row.ownerProfileId == profile.id) row.id,
    };
    if (targetIds.isEmpty || targetIds.any((id) => !ownedIds.contains(id))) {
      return const ItineraryDeletionResult.blocked();
    }
    final targetSet = targetIds.toSet();
    final deleteVersion = ++_deleteVersion;
    _isDeleting = true;
    _deleteError = null;
    notifyListeners();
    try {
      if (await _auth.validAccessToken() == null) {
        throw const ItineraryServiceException(ItineraryFailure.session);
      }
      if (!_isActiveSession(revision) || deleteVersion != _deleteVersion) {
        return const ItineraryDeletionResult.blocked();
      }
      final confirmedList = await _service.deleteOwnItineraries(
        profile,
        targetIds,
      );
      if (!_isActiveSession(revision) || deleteVersion != _deleteVersion) {
        return const ItineraryDeletionResult.blocked();
      }
      final confirmed = confirmedList.where(targetSet.contains).toSet();
      if (confirmed.isEmpty) {
        throw const ItineraryServiceException(ItineraryFailure.notFound);
      }
      ++_version;
      final remaining = _itineraries
          .where((row) => !confirmed.contains(row.id))
          .toList(growable: false);
      for (final id in confirmed) {
        _unsettled.remove(id);
      }
      if (_candidates != null) {
        _candidates = List.unmodifiable(
          _candidates!.where((row) => !confirmed.contains(row.id)),
        );
      }
      if (_draftId != null && confirmed.contains(_draftId)) {
        _clearCreation();
      } else if (_generated != null && confirmed.contains(_generated!.id)) {
        if (_creation == ItineraryCreationStatus.ready) {
          _clearCreation();
        } else {
          _generated = null;
        }
      }
      final previousSelectedId = _selected?.id;
      final selectedDeleted =
          previousSelectedId != null && confirmed.contains(previousSelectedId);
      final nextSelectionId = selectedDeleted
          ? (remaining.isEmpty ? null : remaining.first.id)
          : previousSelectedId;
      if (selectedDeleted) {
        ++_selectionVersion;
      }
      _replaceList(remaining, nextSelectionId);
      if (confirmed.length < targetSet.length) {
        _deleteError =
            'Solo se eliminaron ${confirmed.length} de ${targetSet.length} itinerarios. Actualiza tus viajes e inténtalo de nuevo.';
      }
      _isDeleting = false;
      notifyListeners();
      return ItineraryDeletionResult(
        deletedIds: List.unmodifiable(confirmed),
        requestedCount: targetSet.length,
        errorMessage: _deleteError,
      );
    } catch (error) {
      if (!_isActiveSession(revision) || deleteVersion != _deleteVersion) {
        return const ItineraryDeletionResult.blocked();
      }
      final failure = safeItineraryException(error);
      _isDeleting = false;
      _deleteError = _deleteErrorMessage(failure.kind);
      notifyListeners();
      return ItineraryDeletionResult(
        deletedIds: const [],
        requestedCount: targetSet.length,
        errorMessage: _deleteError,
      );
    }
  }

  static String _deleteErrorMessage(ItineraryFailure kind) => switch (kind) {
    ItineraryFailure.forbidden =>
      'Tu sesión no tiene autorización para eliminar itinerarios.',
    ItineraryFailure.session =>
      'Tu sesión expiró o cambió. Inicia sesión de nuevo para eliminar itinerarios.',
    ItineraryFailure.network =>
      'No se pudieron eliminar los itinerarios por un error de conexión. Inténtalo de nuevo.',
    ItineraryFailure.notFound =>
      'No se encontraron los itinerarios seleccionados para esta cuenta.',
    ItineraryFailure.unavailable =>
      'La eliminación de itinerarios no está disponible en este momento.',
    _ =>
      'No se pudieron eliminar los itinerarios seleccionados. Inténtalo de nuevo.',
  };

  bool _isCurrent(int version) => !_disposed && version == _version;

  @override
  void dispose() {
    _disposed = true;
    ++_version;
    ++_locationVersion;
    ++_deleteVersion;
    _isDeleting = false;
    _deleteError = null;
    _auth.removeListener(_onAuthChanged);
    if (_ownsGps) {
      _gps?.dispose();
    } else {
      _gps?.cancelReading();
    }
    super.dispose();
  }
}
