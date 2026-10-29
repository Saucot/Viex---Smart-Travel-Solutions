import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:viex/controllers/mission_controller.dart';
import 'package:viex/models/tourist_mission.dart';
import 'package:viex/services/mission_location_verifier.dart';

/// Doble exclusivo de pruebas: nunca representa una validación GPS real.
class FakeMissionLocationVerifier implements MissionLocationVerifier {
  MissionLocationStatus status = MissionLocationStatus.verified;
  String? resultMissionId;
  Object? error;
  int calls = 0;
  final pending = <String, Completer<MissionLocationVerification>>{};

  @override
  Future<MissionLocationVerification> verify(TouristMission mission) async {
    calls++;
    if (pending[mission.id] case final response?) return response.future;
    if (error != null) throw error!;
    return MissionLocationVerification(
      missionId: resultMissionId ?? mission.id,
      status: status,
    );
  }

  void complete(String id, {MissionLocationStatus? result}) {
    pending[id]!.complete(
      MissionLocationVerification(missionId: id, status: result ?? status),
    );
  }
}

void main() {
  const first = 'demo-mission-01';
  const second = 'demo-mission-02';
  late FakeMissionLocationVerifier verifier;
  late MissionController controller;

  setUp(() {
    verifier = FakeMissionLocationVerifier();
    controller = MissionController(locationVerifier: verifier);
  });
  tearDown(() => controller.dispose());

  test('estado inicial sin selección, ubicación ni acertijo desbloqueado', () {
    expect(controller.selectedMission, isNull);
    expect(controller.stage, isNull);
    expect(controller.unlockedRiddle, isNull);
    expect(controller.verificationStatus, isNull);
    expect(controller.isVerifying, isFalse);
    expect(controller.canAnswer, isFalse);
    expect(
      controller.progress.values,
      everyElement(MissionStage.awaitingLocation),
    );
    expect(verifier.calls, 0);
  });

  test('selección espera validación y no consulta GPS automáticamente', () {
    expect(controller.selectMission(first), isTrue);
    expect(controller.selectedMission!.id, first);
    expect(controller.stage, MissionStage.awaitingLocation);
    expect(controller.unlockedRiddle, isNull);
    expect(verifier.calls, 0);
  });

  test('selección inexistente no reemplaza la misión actual', () {
    controller.selectMission(first);
    expect(controller.selectMission('inexistente'), isFalse);
    expect(controller.selectedMission!.id, first);
  });

  test('sin selección no se puede responder ni verificar', () async {
    expect(controller.submitAnswer('mapa'), MissionAnswerResult.notReady);
    await controller.verifyLocation();
    expect(verifier.calls, 0);
    expect(controller.stage, isNull);
  });

  test('respuesta correcta sin validación no salta etapas', () {
    controller.selectMission(first);
    expect(controller.submitAnswer('mapa'), MissionAnswerResult.notReady);
    expect(controller.stage, MissionStage.awaitingLocation);
    expect(controller.unlockedRiddle, isNull);
  });

  test('sin proveedor real disponible permanece bloqueada', () async {
    final unconfigured = MissionController();
    addTearDown(unconfigured.dispose);
    unconfigured.selectMission(first);
    await unconfigured.verifyLocation();
    expect(unconfigured.verificationStatus, MissionLocationStatus.unavailable);
    expect(unconfigured.stage, MissionStage.awaitingLocation);
    expect(unconfigured.submitAnswer('mapa'), MissionAnswerResult.notReady);
  });

  test(
    'verificación positiva desbloquea pero no completa automáticamente',
    () async {
      controller.selectMission(first);
      await controller.verifyLocation();
      expect(controller.stage, MissionStage.riddleUnlocked);
      expect(controller.verificationStatus, MissionLocationStatus.verified);
      expect(
        controller.unlockedRiddle,
        same(controller.selectedMission!.riddle),
      );
      expect(controller.canAnswer, isTrue);
    },
  );

  for (final status in [
    MissionLocationStatus.rejected,
    MissionLocationStatus.unavailable,
  ]) {
    test('resultado $status no desbloquea ni completa', () async {
      controller.selectMission(first);
      verifier.status = status;
      await controller.verifyLocation();
      expect(controller.verificationStatus, status);
      expect(controller.unlockedRiddle, isNull);
      expect(controller.submitAnswer('mapa'), MissionAnswerResult.notReady);
      expect(controller.stage, MissionStage.awaitingLocation);
    });
  }

  test('permite reintentar una verificación rechazada', () async {
    controller.selectMission(first);
    verifier.status = MissionLocationStatus.rejected;
    await controller.verifyLocation();
    verifier.status = MissionLocationStatus.verified;
    await controller.verifyLocation();
    expect(verifier.calls, 2);
    expect(controller.stage, MissionStage.riddleUnlocked);
  });

  test('resultado para otra misión no sirve como validación', () async {
    controller.selectMission(first);
    verifier.resultMissionId = second;
    await controller.verifyLocation();
    expect(controller.verificationStatus, MissionLocationStatus.unavailable);
    expect(controller.stage, MissionStage.awaitingLocation);
  });

  test(
    'error del proveedor no desbloquea ni conserva detalles privados',
    () async {
      controller.selectMission(first);
      verifier.error = StateError('detalle privado de prueba');
      await controller.verifyLocation();
      expect(controller.verificationStatus, MissionLocationStatus.unavailable);
      expect(controller.stage, MissionStage.awaitingLocation);
      expect(controller.isVerifying, isFalse);
    },
  );

  test('respuesta incorrecta o vacía permite corregir sin completar', () async {
    controller.selectMission(first);
    await controller.verifyLocation();
    expect(controller.submitAnswer(''), MissionAnswerResult.incorrect);
    expect(controller.submitAnswer('otra'), MissionAnswerResult.incorrect);
    expect(controller.stage, MissionStage.riddleUnlocked);
    expect(controller.canAnswer, isTrue);
    expect(controller.submitAnswer('mapa'), MissionAnswerResult.completed);
  });

  test(
    'respuesta correcta después de ubicación completa solo esa misión',
    () async {
      controller.selectMission(first);
      await controller.verifyLocation();
      expect(controller.submitAnswer(' MAPA '), MissionAnswerResult.completed);
      expect(controller.stage, MissionStage.completed);
      expect(controller.canAnswer, isFalse);
      expect(controller.progress[second], MissionStage.awaitingLocation);
    },
  );

  test(
    'finalización duplicada no cambia estado ni vuelve a notificar',
    () async {
      controller.selectMission(first);
      await controller.verifyLocation();
      controller.submitAnswer('mapa');
      var notifications = 0;
      controller.addListener(() => notifications++);
      expect(
        controller.submitAnswer('mapa'),
        MissionAnswerResult.alreadyCompleted,
      );
      await controller.verifyLocation();
      expect(notifications, 0);
      expect(verifier.calls, 1);
    },
  );

  test('cambiar y volver conserva finalización y no la duplica', () async {
    controller.selectMission(first);
    await controller.verifyLocation();
    controller.submitAnswer('mapa');
    controller.selectMission(second);
    expect(controller.stage, MissionStage.awaitingLocation);
    controller.selectMission(first);
    expect(controller.stage, MissionStage.completed);
    expect(
      controller.submitAnswer('mapa'),
      MissionAnswerResult.alreadyCompleted,
    );
  });

  test('cada misión conserva su progreso independiente', () async {
    controller.selectMission(first);
    await controller.verifyLocation();
    controller.selectMission(second);
    expect(controller.unlockedRiddle, isNull);
    await controller.verifyLocation();
    expect(controller.submitAnswer('mapa'), MissionAnswerResult.incorrect);
    expect(
      controller.submitAnswer('itinerario'),
      MissionAnswerResult.completed,
    );
    controller.selectMission(first);
    expect(controller.stage, MissionStage.riddleUnlocked);
  });

  test(
    'no permite verificaciones duplicadas ni responder mientras verifica',
    () async {
      verifier.pending[first] = Completer<MissionLocationVerification>();
      controller.selectMission(first);
      final request = controller.verifyLocation();
      expect(controller.isVerifying, isTrue);
      await controller.verifyLocation();
      expect(controller.submitAnswer('mapa'), MissionAnswerResult.notReady);
      expect(verifier.calls, 1);
      verifier.complete(first);
      await request;
      expect(controller.isVerifying, isFalse);
      expect(controller.stage, MissionStage.riddleUnlocked);
    },
  );

  test(
    'seleccionar la misma misión no invalida su verificación pendiente',
    () async {
      verifier.pending[first] = Completer<MissionLocationVerification>();
      controller.selectMission(first);
      final request = controller.verifyLocation();
      controller.selectMission(first);
      expect(controller.isVerifying, isTrue);
      verifier.complete(first);
      await request;
      expect(controller.stage, MissionStage.riddleUnlocked);
    },
  );

  test('respuesta atrasada de otra misión no desbloquea ni termina la nueva solicitud', () async {
    verifier.pending[first] = Completer<MissionLocationVerification>();
    verifier.pending[second] = Completer<MissionLocationVerification>();
    controller.selectMission(first);
    final oldRequest = controller.verifyLocation();
    controller.selectMission(second);
    final newRequest = controller.verifyLocation();
    verifier.complete(first);
    await oldRequest;
    expect(controller.isVerifying, isTrue);
    expect(controller.stage, MissionStage.awaitingLocation);
    expect(controller.progress[first], MissionStage.awaitingLocation);
    verifier.complete(second);
    await newRequest;
    expect(controller.stage, MissionStage.riddleUnlocked);
  });

  test(
    'cambiar y volver no acepta una verificación anterior de la misma misión',
    () async {
      verifier.pending[first] = Completer<MissionLocationVerification>();
      controller.selectMission(first);
      final oldRequest = controller.verifyLocation();
      controller.selectMission(second);
      controller.selectMission(first);
      verifier.complete(first);
      await oldRequest;
      expect(controller.stage, MissionStage.awaitingLocation);
      expect(controller.verificationStatus, isNull);
    },
  );

  test(
    'reinicio elimina selección y todo el progreso de la sesión local',
    () async {
      controller.selectMission(first);
      await controller.verifyLocation();
      controller.submitAnswer('mapa');
      controller.reset();
      expect(controller.selectedMission, isNull);
      expect(controller.stage, isNull);
      expect(controller.unlockedRiddle, isNull);
      expect(controller.verificationStatus, isNull);
      expect(
        controller.progress.values,
        everyElement(MissionStage.awaitingLocation),
      );
      controller.selectMission(first);
      expect(controller.submitAnswer('mapa'), MissionAnswerResult.notReady);
    },
  );

  test('reinicio invalida también respuestas pendientes', () async {
    verifier.pending[first] = Completer<MissionLocationVerification>();
    controller.selectMission(first);
    final request = controller.verifyLocation();
    controller.reset();
    controller.selectMission(first);
    verifier.complete(first);
    await request;
    expect(controller.stage, MissionStage.awaitingLocation);
  });

  test('progreso y catálogo no se pueden modificar desde afuera', () {
    expect(
      () => controller.progress[first] = MissionStage.completed,
      throwsUnsupportedError,
    );
    expect(() => controller.missions.clear(), throwsUnsupportedError);
  });

  test('rechaza identificadores duplicados en el catálogo', () {
    expect(
      () => MissionController(
        missions: [demoTouristMissions.first, demoTouristMissions.first],
      ),
      throwsArgumentError,
    );
  });

  test('catálogo vacío no inventa ni selecciona misiones', () async {
    final empty = MissionController(missions: []);
    addTearDown(empty.dispose);
    expect(empty.selectMission(first), isFalse);
    await empty.verifyLocation();
    expect(empty.progress, isEmpty);
    expect(empty.submitAnswer('mapa'), MissionAnswerResult.notReady);
  });

  test('dispose descarta respuestas y no vuelve a notificar', () async {
    verifier.pending[first] = Completer<MissionLocationVerification>();
    final disposable = MissionController(locationVerifier: verifier);
    disposable.selectMission(first);
    final request = disposable.verifyLocation();
    disposable.dispose();
    verifier.complete(first);
    await request;
    expect(disposable.selectedMission, isNull);
    expect(disposable.progress, isEmpty);
    expect(disposable.selectMission(first), isFalse);
    expect(disposable.submitAnswer('mapa'), MissionAnswerResult.notReady);
    await disposable.verifyLocation();
    disposable.reset();
  });
}
