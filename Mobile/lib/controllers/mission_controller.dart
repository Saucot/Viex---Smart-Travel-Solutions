import 'package:flutter/foundation.dart';

import '../models/tourist_mission.dart';
import '../services/device_location_service.dart';
import '../services/mission_location_verifier.dart';

enum MissionAnswerResult { notReady, incorrect, completed, alreadyCompleted }

/// Progreso local en memoria. No consulta GPS, Backend ni almacenamiento.
class MissionController extends ChangeNotifier {
  MissionController({Iterable<TouristMission>? missions, this.locationVerifier})
    : missions = List.unmodifiable(missions ?? demoTouristMissions) {
    for (final mission in this.missions) {
      if (_progress.containsKey(mission.id)) {
        throw ArgumentError(
          'Los identificadores de misión no deben repetirse.',
        );
      }
      _progress[mission.id] = MissionStage.awaitingLocation;
    }
  }

  final List<TouristMission> missions;
  final MissionLocationVerifier? locationVerifier;
  final Map<String, MissionStage> _progress = {};
  TouristMission? _selected;
  MissionLocationVerification? _verification;
  bool _isVerifying = false;
  bool _disposed = false;
  int _notificationDepth = 0;
  int _requestVersion = 0;

  TouristMission? get selectedMission => _selected;
  MissionStage? get stage =>
      _selected == null ? null : _progress[_selected!.id];
  MissionLocationStatus? get verificationStatus => _verification?.status;
  MissionLocationVerification? get verification => _verification;
  bool get isVerifying => _isVerifying;
  bool get canAnswer => !_disposed && stage == MissionStage.riddleUnlocked;
  MissionRiddle? get unlockedRiddle =>
      stage == null || stage == MissionStage.awaitingLocation
      ? null
      : _selected!.riddle;

  /// Una copia inmutable evita que las vistas alteren o salten etapas.
  Map<String, MissionStage> get progress => Map.unmodifiable(_progress);

  bool selectMission(String id) {
    if (_disposed) return false;
    final matches = missions.where((mission) => mission.id == id);
    if (matches.isEmpty) return false;
    if (_selected?.id == id) return true;
    _invalidateVerification();
    _selected = matches.first;
    notifyListeners();
    return true;
  }

  Future<void> verifyLocation() async {
    final mission = _selected;
    if (_disposed ||
        mission == null ||
        stage != MissionStage.awaitingLocation ||
        _isVerifying) {
      return;
    }
    final verifier = locationVerifier;
    if (verifier == null) {
      _verification = MissionLocationVerification(
        missionId: mission.id,
        status: MissionLocationStatus.unavailable,
      );
      notifyListeners();
      return;
    }

    final version = ++_requestVersion;
    _isVerifying = true;
    _verification = null;
    notifyListeners();
    try {
      // La notificación anterior puede reiniciar o cambiar la selección.
      if (!_isCurrent(version, mission.id)) return;
      final result = await verifier.verify(mission);
      if (!_isCurrent(version, mission.id)) return;
      if (result.missionId != mission.id) {
        _verification = MissionLocationVerification(
          missionId: mission.id,
          status: MissionLocationStatus.unavailable,
        );
        return;
      }
      if (!result.isCurrent) {
        _verification = MissionLocationVerification(
          missionId: mission.id,
          status: MissionLocationStatus.locationError,
          locationFailure: DeviceLocationFailure.cancelled,
        );
        return;
      }
      _verification = result;
      if (result.status == MissionLocationStatus.verified) {
        _progress[mission.id] = MissionStage.riddleUnlocked;
      }
    } catch (_) {
      if (_isCurrent(version, mission.id)) {
        // No conservar excepciones ni información privada del proveedor.
        _verification = MissionLocationVerification(
          missionId: mission.id,
          status: MissionLocationStatus.unavailable,
        );
      }
    } finally {
      if (_isCurrent(version, mission.id)) {
        _isVerifying = false;
        notifyListeners();
      }
    }
  }

  MissionAnswerResult submitAnswer(String answer) {
    if (_disposed || _selected == null) return MissionAnswerResult.notReady;
    if (stage == MissionStage.completed) {
      return MissionAnswerResult.alreadyCompleted;
    }
    if (!canAnswer) return MissionAnswerResult.notReady;
    if (!_selected!.riddle.accepts(answer)) {
      return MissionAnswerResult.incorrect;
    }
    _progress[_selected!.id] = MissionStage.completed;
    notifyListeners();
    return MissionAnswerResult.completed;
  }

  /// Cancela la comprobación al abandonar su pantalla, sin borrar el progreso.
  void cancelVerification({bool notify = true}) {
    if (_disposed || !_isVerifying) return;
    _invalidateVerification();
    if (notify) notifyListeners();
  }

  bool _isCurrent(int version, String missionId) =>
      !_disposed && _requestVersion == version && _selected?.id == missionId;

  void _invalidateVerification() {
    _requestVersion++;
    final wasVerifying = _isVerifying;
    _isVerifying = false;
    _verification = null;
    final verifier = locationVerifier;
    if (wasVerifying && verifier is CancellableMissionLocationVerifier) {
      verifier.cancel();
    }
  }

  /// Inicia una nueva sesión local de progreso; no se ejecuta al cambiar de misión.
  void reset() {
    if (_disposed) return;
    _invalidateVerification();
    _selected = null;
    _progress.updateAll((_, _) => MissionStage.awaitingLocation);
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (_disposed) return;
    _notificationDepth++;
    try {
      super.notifyListeners();
    } finally {
      _notificationDepth--;
      // Los recursos se invalidan al instante; cerrar ChangeNotifier espera
      // a que salgan todos sus callbacks síncronos, incluso los anidados.
      if (_notificationDepth == 0 && _disposed) super.dispose();
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _invalidateVerification();
    _selected = null;
    _progress.clear();
    if (_notificationDepth == 0) super.dispose();
  }
}
