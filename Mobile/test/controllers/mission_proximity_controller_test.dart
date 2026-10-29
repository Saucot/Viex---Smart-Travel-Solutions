import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:viex/controllers/gps_controller.dart';
import 'package:viex/controllers/mission_controller.dart';
import 'package:viex/models/device_location.dart';
import 'package:viex/models/tourist_mission.dart';
import 'package:viex/services/device_location_service.dart';
import 'package:viex/services/gps_mission_location_verifier.dart';
import 'package:viex/services/mission_location_verifier.dart';

import '../fixtures/device_location_fixture.dart';
import '../fixtures/mission_proximity_fixture.dart';

/// Espía exclusivo de pruebas; conserva el resultado original y su vigencia.
class _ObservedMissionVerifier implements CancellableMissionLocationVerifier {
  _ObservedMissionVerifier(this.delegate);
  final GpsMissionLocationVerifier delegate;
  int calls = 0;
  void Function()? beforeDelivery;
  MissionLocationVerification? delivered;

  @override
  Future<MissionLocationVerification> verify(TouristMission mission) async {
    calls++;
    final result = await delegate.verify(mission);
    delivered = result;
    beforeDelivery?.call();
    return result;
  }

  @override
  void cancel() => delegate.cancel();
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late FakeDeviceLocationService service;
  late GpsController gps;
  late GpsMissionLocationVerifier verifier;
  late MissionController missions;
  setUp(() {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    service = FakeDeviceLocationService()..result = syntheticReading();
    gps = GpsController(service);
    verifier = GpsMissionLocationVerifier(
      gpsController: gps,
      now: () => proximityTestNow,
    );
    missions = MissionController(
      missions: [
        syntheticMission(id: 'first'),
        syntheticMission(id: 'second'),
      ],
      locationVerifier: verifier,
    );
  });
  tearDown(() {
    missions.dispose();
    verifier.dispose();
    gps.dispose();
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  test(
    'validación real del flujo local desbloquea, pero exige responder',
    () async {
      missions.selectMission('first');
      expect(service.reads, 0);
      expect(missions.submitAnswer('mapa'), MissionAnswerResult.notReady);
      await missions.verifyLocation();
      expect(missions.stage, MissionStage.riddleUnlocked);
      expect(missions.verification!.distanceMeters, 0);
      expect(missions.submitAnswer('otra'), MissionAnswerResult.incorrect);
      expect(missions.submitAnswer('mapa'), MissionAnswerResult.completed);
      expect(
        missions.submitAnswer('mapa'),
        MissionAnswerResult.alreadyCompleted,
      );
    },
  );
  test('fuera del radio no permite desbloquear ni completar', () async {
    missions.selectMission('first');
    service.result = syntheticReading(longitude: 1);
    await missions.verifyLocation();
    expect(missions.verificationStatus, MissionLocationStatus.rejected);
    expect(missions.unlockedRiddle, isNull);
    expect(missions.submitAnswer('mapa'), MissionAnswerResult.notReady);
  });
  test('incertidumbre no permite desbloquear ni completar', () async {
    missions.selectMission('first');
    service.result = syntheticReading(accuracy: null);
    await missions.verifyLocation();
    expect(missions.verificationStatus, MissionLocationStatus.uncertain);
    expect(missions.submitAnswer('mapa'), MissionAnswerResult.notReady);
  });
  test('error de ubicación no permite desbloquear ni completar', () async {
    missions.selectMission('first');
    service.error = const DeviceLocationException(DeviceLocationFailure.denied);
    await missions.verifyLocation();
    expect(missions.verificationStatus, MissionLocationStatus.locationError);
    expect(
      missions.verification!.locationFailure,
      DeviceLocationFailure.denied,
    );
    expect(missions.submitAnswer('mapa'), MissionAnswerResult.notReady);
  });
  test('cambiar misión cancela GPS y descarta la respuesta anterior', () async {
    service.pending = Completer<DeviceLocation>();
    missions.selectMission('first');
    final pending = missions.verifyLocation();
    missions.selectMission('second');
    expect(service.cancellations, greaterThan(0));
    service.pending!.complete(syntheticReading());
    await pending;
    expect(missions.stage, MissionStage.awaitingLocation);
    expect(missions.verification, isNull);
    expect(missions.progress['first'], MissionStage.awaitingLocation);
    service.pending = null;
    await missions.verifyLocation();
    expect(missions.stage, MissionStage.riddleUnlocked);
  });
  test('volver a la misma misión no revive una respuesta antigua', () async {
    service.pending = Completer<DeviceLocation>();
    missions.selectMission('first');
    final pending = missions.verifyLocation();
    missions.selectMission('second');
    missions.selectMission('first');
    service.pending!.complete(syntheticReading());
    await pending;
    expect(missions.stage, MissionStage.awaitingLocation);
    expect(missions.verification, isNull);
  });
  test('reinicio durante consulta cancela GPS y mantiene el bloqueo', () async {
    service.pending = Completer<DeviceLocation>();
    missions.selectMission('first');
    final pending = missions.verifyLocation();
    missions.reset();
    missions.selectMission('first');
    service.pending!.complete(syntheticReading());
    await pending;
    expect(missions.stage, MissionStage.awaitingLocation);
    expect(missions.verification, isNull);
  });
  test(
    'liberar controlador cancela y no acepta una respuesta posterior',
    () async {
      final local = MissionController(
        missions: [syntheticMission()],
        locationVerifier: verifier,
      );
      service.pending = Completer<DeviceLocation>();
      local.selectMission('synthetic-mission');
      final pending = local.verifyLocation();
      local.dispose();
      expect(service.cancellations, greaterThan(0));
      service.pending!.complete(syntheticReading());
      await pending;
      expect(local.progress, isEmpty);
      expect(local.verification, isNull);
    },
  );
  test('segundo plano descarta lectura y no desbloquea al volver', () async {
    service.pending = Completer<DeviceLocation>();
    missions.selectMission('first');
    final pending = missions.verifyLocation();
    binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    service.pending!.complete(syntheticReading());
    await pending;
    expect(missions.stage, MissionStage.awaitingLocation);
    expect(missions.submitAnswer('mapa'), MissionAnswerResult.notReady);
  });
  test('regresion: pausa durante limpieza no desbloquea', () async {
    missions.selectMission('first');
    var sawSuccess = false;
    var paused = false;
    gps.addListener(() {
      if (gps.status == GpsStatus.success) sawSuccess = true;
      if (sawSuccess && gps.status == GpsStatus.initial && !paused) {
        paused = true;
        binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      }
    });
    await missions.verifyLocation();
    expect(paused, isTrue);
    expect(missions.stage, MissionStage.awaitingLocation);
    expect(missions.unlockedRiddle, isNull);
    expect(missions.verificationStatus, MissionLocationStatus.locationError);
    expect(
      missions.verification!.locationFailure,
      DeviceLocationFailure.cancelled,
    );
    expect(missions.submitAnswer('mapa'), MissionAnswerResult.notReady);
    expect(gps.location, isNull);
    expect(gps.isBusy, isFalse);
    expect(missions.isVerifying, isFalse);
  });

  test('regresion: cancelar al recibir loading no inicia GPS', () async {
    var cancelled = false;
    gps.addListener(() {
      if (gps.status == GpsStatus.loading && !cancelled) {
        cancelled = true;
        gps.deactivate();
      }
    });
    await gps.obtainLocation();
    expect(service.reads, 0);
    expect(gps.location, isNull);
    expect(gps.isBusy, isFalse);
    gps.activate();
    await gps.obtainLocation();
    expect(service.reads, 1);
    expect(gps.status, GpsStatus.success);
  });

  test('regresion: reiniciar al notificar no invoca verificador', () async {
    final observed = _ObservedMissionVerifier(verifier);
    final local = MissionController(
      missions: [syntheticMission(id: 'first')],
      locationVerifier: observed,
    );
    addTearDown(local.dispose);
    local.selectMission('first');
    var reset = false;
    local.addListener(() {
      if (local.isVerifying && !reset) {
        reset = true;
        local.reset();
      }
    });
    await local.verifyLocation();
    expect(observed.calls, 0);
    expect(service.reads, 0);
    expect(local.selectedMission, isNull);
    expect(local.isVerifying, isFalse);
    local.selectMission('first');
    await local.verifyLocation();
    expect(observed.calls, 1);
    expect(service.reads, 1);
    expect(local.stage, MissionStage.riddleUnlocked);
  });

  for (final action in ['cancelar', 'pausar y reanudar', 'liberar']) {
    test('invalidar al limpiar: $action no entrega éxito', () async {
      missions.selectMission('first');
      var sawSuccess = false;
      var invalidated = false;
      gps.addListener(() {
        if (gps.status == GpsStatus.success) sawSuccess = true;
        if (sawSuccess && gps.status == GpsStatus.initial && !invalidated) {
          invalidated = true;
          switch (action) {
            case 'cancelar':
              verifier.cancel();
            case 'pausar y reanudar':
              binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
              binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
            case 'liberar':
              verifier.dispose();
          }
        }
      });
      await missions.verifyLocation();
      expect(invalidated, isTrue);
      expect(missions.stage, MissionStage.awaitingLocation);
      expect(
        missions.verification!.locationFailure,
        DeviceLocationFailure.cancelled,
      );
      expect(missions.isVerifying, isFalse);
      expect(gps.isBusy, isFalse);
      if (action != 'liberar') {
        await missions.verifyLocation();
        expect(missions.stage, MissionStage.riddleUnlocked);
      }
    });
  }

  for (final pause in [false, true]) {
    test(
      'consumidor rechaza resultado invalidado después de entregarlo: pausa=$pause',
      () async {
        final observed = _ObservedMissionVerifier(verifier);
        observed.beforeDelivery = () {
          if (pause) {
            binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
            binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
          } else {
            verifier.cancel();
          }
        };
        final local = MissionController(
          missions: [syntheticMission(id: 'first')],
          locationVerifier: observed,
        );
        addTearDown(local.dispose);
        local.selectMission('first');
        await local.verifyLocation();
        expect(observed.delivered!.status, MissionLocationStatus.verified);
        expect(observed.delivered!.isCurrent, isFalse);
        expect(local.stage, MissionStage.awaitingLocation);
        expect(local.verificationStatus, MissionLocationStatus.locationError);
        expect(local.submitAnswer('mapa'), MissionAnswerResult.notReady);
        observed.beforeDelivery = null;
        await local.verifyLocation();
        expect(local.stage, MissionStage.riddleUnlocked);
      },
    );
  }

  for (final action in ['cancelar', 'cancelar y reactivar', 'liberar']) {
    test('GPS en loading: $action no inicia adquisición invalidada', () async {
      var invalidated = false;
      gps.addListener(() {
        if (gps.status == GpsStatus.loading && !invalidated) {
          invalidated = true;
          switch (action) {
            case 'cancelar':
              gps.cancelReading();
            case 'cancelar y reactivar':
              gps.deactivate();
              gps.activate();
            case 'liberar':
              gps.dispose();
          }
        }
      });
      await gps.obtainLocation();
      expect(service.reads, 0);
      expect(gps.isBusy, isFalse);
      expect(gps.location, isNull);
      if (action != 'liberar') {
        await gps.obtainLocation();
        expect(service.reads, 1);
        expect(gps.status, GpsStatus.success);
      }
    });
  }

  for (final dispose in [false, true]) {
    test(
      'misión al notificar: cambiar/liberar dispose=$dispose no inicia operación vieja',
      () async {
        final observed = _ObservedMissionVerifier(verifier);
        final local = MissionController(
          missions: [
            syntheticMission(id: 'first'),
            syntheticMission(id: 'second'),
          ],
          locationVerifier: observed,
        );
        addTearDown(local.dispose);
        local.selectMission('first');
        var invalidated = false;
        local.addListener(() {
          if (local.isVerifying && !invalidated) {
            invalidated = true;
            if (dispose) {
              local.dispose();
            } else {
              local.selectMission('second');
            }
          }
        });
        await local.verifyLocation();
        expect(observed.calls, 0);
        expect(service.reads, 0);
        expect(local.isVerifying, isFalse);
        if (!dispose) {
          expect(local.selectedMission!.id, 'second');
          await local.verifyLocation();
          expect(local.stage, MissionStage.riddleUnlocked);
          expect(local.progress['first'], MissionStage.awaitingLocation);
        } else {
          expect(local.selectedMission, isNull);
          expect(local.progress, isEmpty);
        }
      },
    );
  }

  test(
    'una nueva verificación desde el callback no revive la anterior',
    () async {
      final observed = _ObservedMissionVerifier(verifier);
      final local = MissionController(
        missions: [
          syntheticMission(id: 'first'),
          syntheticMission(id: 'second'),
        ],
        locationVerifier: observed,
      );
      addTearDown(local.dispose);
      local.selectMission('first');
      var changed = false;
      Future<void>? replacement;
      local.addListener(() {
        if (local.isVerifying && !changed) {
          changed = true;
          local.selectMission('second');
          replacement = local.verifyLocation();
        }
      });
      await local.verifyLocation();
      await replacement;
      expect(observed.calls, 1);
      expect(service.reads, 1);
      expect(local.selectedMission!.id, 'second');
      expect(local.stage, MissionStage.riddleUnlocked);
      expect(local.progress['first'], MissionStage.awaitingLocation);
    },
  );
}
