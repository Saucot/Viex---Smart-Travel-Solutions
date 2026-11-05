import 'package:flutter/foundation.dart';

import '../models/tourist_mission.dart';
import '../services/device_location_service.dart';
import '../services/mission_location_verifier.dart';
import 'auth_controller.dart';

enum MissionAnswerResult { notReady, incorrect, completed, alreadyCompleted }

/// Progreso local en memoria. No consulta GPS, Backend ni almacenamiento.
class MissionController extends ChangeNotifier {
  MissionController({
    Iterable<TouristMission>? missions,
    this.locationVerifier,
    AuthController? authController,
  }) : _auth = authController,
       missions = List.unmodifiable(missions ?? demoTouristMissions) {
    for (final mission in this.missions) {
      if (_progress.containsKey(mission.id)) {
        throw ArgumentError(
          'Los identificadores de misión no deben repetirse.',
        );
      }
      _progress[mission.id] = MissionStage.awaitingLocation;
    }
    _authUserId = _authenticatedId;
    _auth?.addListener(_onAuthChanged);
  }

  final AuthController? _auth;
  String? _authUserId;
  bool _resetting = false;

  String? get _authenticatedId =>
      _auth?.status == AuthStatus.authenticated ? _auth?.user?.id : null;

  // AuthUser.id identifica al usuario; el ID del perfil y el JWT no son la clave.
  bool get _canUseContext =>
      !_disposed &&
      !_resetting &&
      (_auth == null || _authUserId == _authenticatedId);

  void _onAuthChanged() {
    if (_disposed) return;
    final next = _authenticatedId;
    if (next == _authUserId) return;
    // Publicar la identidad antes de callbacks de cancelación o notificación.
    // Incluye anónimo -> autenticado: la demostración no se transfiere.
    _authUserId = next;
    reset();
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

  TouristMission? get selectedMission => _canUseContext ? _selected : null;
  MissionStage? get stage =>
      !_canUseContext || _selected == null ? null : _progress[_selected!.id];
  MissionLocationStatus? get verificationStatus => verification?.status;
  MissionLocationVerification? get verification =>
      _canUseContext ? _verification : null;
  bool get isVerifying => _canUseContext && _isVerifying;
  bool get canAnswer => _canUseContext && stage == MissionStage.riddleUnlocked;
  MissionRiddle? get unlockedRiddle =>
      !_canUseContext || stage == null || stage == MissionStage.awaitingLocation
      ? null
      : _selected!.riddle;

  /// Una copia inmutable evita que las vistas alteren o salten etapas.
  Map<String, MissionStage> get progress => Map.unmodifiable(
    _canUseContext
        ? _progress
        : {for (final id in _progress.keys) id: MissionStage.awaitingLocation},
  );

  bool selectMission(String id) {
    if (!_canUseContext) return false;
    final matches = missions.where((mission) => mission.id == id);
    if (matches.isEmpty) return false;
    if (_selected?.id == id) return true;
    final version = _requestVersion + 1;
    _invalidateVerification();
    // Cancelar puede ejecutar listeners que cambien la identidad o la selección.
    if (!_canUseContext || version != _requestVersion) return false;
    _selected = matches.first;
    notifyListeners();
    return true;
  }

  Future<void> verifyLocation() async {
    final mission = _selected;
    if (!_canUseContext ||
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
    if (!_canUseContext || _selected == null) {
      return MissionAnswerResult.notReady;
    }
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
      _canUseContext &&
      _requestVersion == version &&
      _selected?.id == missionId;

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
    if (_disposed || _resetting) return;
    _resetting = true;
    try {
      // Vaciar antes de cancelar: los callbacks no deben observar ni usar A
      // mientras se publica una sesión anónima o una cuenta diferente.
      _selected = null;
      _progress.updateAll((_, _) => MissionStage.awaitingLocation);
      _invalidateVerification();
    } finally {
      _resetting = false;
    }
    if (!_disposed) notifyListeners();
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
    _auth?.removeListener(_onAuthChanged);
    _invalidateVerification();
    _selected = null;
    _progress.clear();
    if (_notificationDepth == 0) super.dispose();
  }
}
