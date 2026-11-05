import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:viex/controllers/auth_controller.dart';
import 'package:viex/controllers/mission_controller.dart';
import 'package:viex/models/tourist_mission.dart';
import 'package:viex/models/user_profile.dart';
import 'package:viex/services/mission_location_verifier.dart';
import 'package:viex/services/supabase_auth_service.dart';

import '../fixtures/auth_fixture.dart';

class _ObservedAuth extends AuthController {
  _ObservedAuth(super.service);
  final listeners = <VoidCallback>{};

  @override
  void addListener(VoidCallback listener) {
    listeners.add(listener);
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    listeners.remove(listener);
    super.removeListener(listener);
  }
}

class _Verifier implements CancellableMissionLocationVerifier {
  int calls = 0;
  int cancellations = 0;
  void Function()? onCancel;
  Completer<MissionLocationVerification>? pending;

  @override
  Future<MissionLocationVerification> verify(TouristMission mission) {
    calls++;
    return pending?.future ?? Future.value(verified(mission.id));
  }

  @override
  void cancel() {
    cancellations++;
    onCancel?.call();
    // Ignorar deliberadamente la cancelación reproduce un proveedor tardío.
  }
}

MissionLocationVerification verified(String id) => MissionLocationVerification(
  missionId: id,
  status: MissionLocationStatus.verified,
);

void main() {
  late FakeAuthService service;
  late _ObservedAuth auth;
  late _Verifier verifier;
  late MissionController missions;
  const first = 'demo-mission-01';
  const second = 'demo-mission-02';
  const b = AuthUser(id: otherAuthId, email: 'b@example.invalid');

  Future<void> login() =>
      auth.signIn(email: 'a@example.invalid', password: 'test-only-password');
  Future<void> settle() => Future<void>.delayed(Duration.zero);
  Future<void> unlock() async {
    expect(missions.selectMission(first), isTrue);
    await missions.verifyLocation();
    expect(missions.stage, MissionStage.riddleUnlocked);
  }

  setUp(() {
    service = FakeAuthService()
      ..fetchProfile = (id) async =>
          UserProfile.fromJson(profileFixture(authId: id));
    auth = _ObservedAuth(service);
    verifier = _Verifier();
    missions = MissionController(
      authController: auth,
      locationVerifier: verifier,
    );
  });

  tearDown(() async {
    missions.dispose();
    if (verifier.pending case final pending? when !pending.isCompleted) {
      pending.complete(verified(first));
    }
    await settle();
    auth.dispose();
    await service.close();
  });

  test('logout limpia todos los valores antes de devolver su Future', () async {
    await login();
    await unlock();
    missions.submitAnswer('mapa');
    final closing = auth.signOut();
    expect(missions.selectedMission, isNull);
    expect(missions.verification, isNull);
    expect(missions.unlockedRiddle, isNull);
    expect(missions.isVerifying, isFalse);
    expect(
      missions.progress.values,
      everyElement(MissionStage.awaitingLocation),
    );
    await closing;
  });

  test(
    'la clave es AuthUser.id incluso si el doble repite el ID de perfil',
    () async {
      await login();
      await unlock();
      final previousProfile = auth.profile!.id;
      service.emit(b);
      expect(missions.selectedMission, isNull);
      await settle();
      expect(auth.profile!.id, previousProfile);
      expect(auth.user!.id, otherAuthId);
      expect(
        missions.progress.values,
        everyElement(MissionStage.awaitingLocation),
      );
    },
  );

  test(
    'renovación válida y avisos de red del mismo usuario conservan progreso',
    () async {
      await login();
      await unlock();
      final before = missions.verification;
      service.token = () async =>
          throw const AuthServiceException(AuthFailure.network);
      await expectLater(
        auth.validAccessToken(),
        throwsA(isA<AuthServiceException>()),
      );
      expect(auth.status, AuthStatus.authenticated);
      expect(missions.verification, same(before));
      service.refresh = () async => 'test-only-refreshed-token';
      expect(await auth.validAccessToken(forceRefresh: true), isNotNull);
      service.emit(testAuthUser);
      await settle();
      expect(missions.stage, MissionStage.riddleUnlocked);
      expect(missions.verification, same(before));
      expect(verifier.calls, 1);
    },
  );

  test(
    'anónimo con verificación pendiente no transfiere el resultado al login',
    () async {
      missions.selectMission(first);
      verifier.pending = Completer<MissionLocationVerification>();
      final checking = missions.verifyLocation();
      await login();
      expect(verifier.cancellations, 1);
      verifier.pending!.complete(verified(first));
      await checking;
      expect(missions.selectedMission, isNull);
      expect(missions.progress[first], MissionStage.awaitingLocation);
      expect(missions.verification, isNull);
      expect(missions.canAnswer, isFalse);
    },
  );

  test(
    'después de logout se puede iniciar una demostración anónima nueva',
    () async {
      await login();
      await unlock();
      await auth.signOut();
      expect(missions.selectMission(first), isTrue);
      await missions.verifyLocation();
      expect(missions.stage, MissionStage.riddleUnlocked);
      expect(missions.submitAnswer('mapa'), MissionAnswerResult.completed);
    },
  );

  test(
    'cancelar GPS durante reset no permite reentrar con el contexto anterior',
    () async {
      await login();
      missions.selectMission(first);
      verifier.pending = Completer<MissionLocationVerification>();
      final checking = missions.verifyLocation();
      bool? selectionAccepted;
      MissionAnswerResult? answer;
      verifier.onCancel = () {
        expect(missions.selectedMission, isNull);
        expect(
          missions.progress.values,
          everyElement(MissionStage.awaitingLocation),
        );
        expect(missions.verification, isNull);
        selectionAccepted = missions.selectMission(second);
        answer = missions.submitAnswer('mapa');
        unawaited(missions.verifyLocation());
        missions.reset();
      };
      await auth.signOut();
      expect(selectionAccepted, isFalse);
      expect(answer, MissionAnswerResult.notReady);
      expect(verifier.calls, 1);
      verifier.pending!.complete(verified(first));
      await checking;
      expect(missions.selectedMission, isNull);
      expect(missions.isVerifying, isFalse);
      verifier.onCancel = null;
      verifier.pending = null;
      await unlock();
      expect(verifier.calls, 2);
    },
  );

  test(
    'logout desde listener de verificación impide iniciar el proveedor',
    () async {
      await login();
      missions.selectMission(first);
      var invalidated = false;
      missions.addListener(() {
        if (!missions.isVerifying || invalidated) return;
        invalidated = true;
        unawaited(auth.signOut());
      });
      await missions.verifyLocation();
      expect(invalidated, isTrue);
      expect(verifier.calls, 0);
      expect(missions.selectedMission, isNull);
      expect(missions.isVerifying, isFalse);
    },
  );

  test(
    'cambio directo desde listener impide iniciar una verificación vieja',
    () async {
      await login();
      missions.selectMission(first);
      var changed = false;
      missions.addListener(() {
        if (!missions.isVerifying || changed) return;
        changed = true;
        service.emit(b);
      });
      await missions.verifyLocation();
      await settle();
      expect(auth.user!.id, otherAuthId);
      expect(verifier.calls, 0);
      expect(missions.selectedMission, isNull);
    },
  );

  test(
    'selección abandonada no se publica después de logout durante cancelación',
    () async {
      await login();
      missions.selectMission(first);
      verifier.pending = Completer<MissionLocationVerification>();
      final checking = missions.verifyLocation();
      verifier.onCancel = () => unawaited(auth.signOut());
      expect(missions.selectMission(second), isFalse);
      expect(missions.selectedMission, isNull);
      verifier.pending!.complete(verified(first));
      await checking;
      expect(missions.selectedMission, isNull);
      expect(
        missions.progress.values,
        everyElement(MissionStage.awaitingLocation),
      );
    },
  );

  test('dispose retira listener, es idempotente y no dispone Auth', () async {
    expect(auth.listeners.length, 1);
    missions.dispose();
    missions.dispose();
    expect(auth.listeners, isEmpty);
    await login();
    expect(auth.status, AuthStatus.authenticated);
    expect(missions.selectMission(first), isFalse);
    await auth.signOut();
    expect(missions.progress, isEmpty);
  });

  test(
    'dispose dentro de un listener retira Auth sin notificaciones tardías',
    () async {
      await login();
      var disposed = false;
      missions.addListener(() {
        disposed = true;
        missions.dispose();
      });
      missions.selectMission(first);
      expect(disposed, isTrue);
      expect(auth.listeners, isEmpty);
      await auth.signOut();
      expect(missions.selectedMission, isNull);
      expect(missions.progress, isEmpty);
    },
  );

  test(
    'dispose durante cancelación no revive selección ni operación',
    () async {
      await login();
      missions.selectMission(first);
      verifier.pending = Completer<MissionLocationVerification>();
      final checking = missions.verifyLocation();
      verifier.onCancel = missions.dispose;
      await auth.signOut();
      verifier.pending!.complete(verified(first));
      await checking;
      expect(auth.listeners, isEmpty);
      expect(missions.selectedMission, isNull);
      expect(missions.progress, isEmpty);
      expect(missions.canAnswer, isFalse);
    },
  );

  test(
    'un listener Auth anterior tampoco puede usar datos de A al cerrar sesión',
    () async {
      await login();
      late MissionController local;
      var observed = false;
      void earlier() {
        if (auth.status != AuthStatus.unauthenticated) return;
        observed = true;
        expect(local.selectedMission, isNull);
        expect(local.verification, isNull);
        expect(local.unlockedRiddle, isNull);
        expect(
          local.progress.values,
          everyElement(MissionStage.awaitingLocation),
        );
        expect(local.selectMission(second), isFalse);
        expect(local.submitAnswer('mapa'), MissionAnswerResult.notReady);
      }

      // Solo observar la primera notificación, antes del listener de local.
      var once = false;
      void firstListener() {
        if (once || auth.status != AuthStatus.unauthenticated) return;
        once = true;
        earlier();
      }

      auth.addListener(firstListener);
      local = MissionController(
        authController: auth,
        locationVerifier: verifier,
      );
      local.selectMission(first);
      await local.verifyLocation();
      local.submitAnswer('mapa');
      await auth.signOut();
      expect(observed, isTrue);
      expect(local.selectedMission, isNull);
      local.dispose();
      auth.removeListener(firstListener);
    },
  );

  test(
    'logout al notificar finalización elimina también el estado completado',
    () async {
      await login();
      await unlock();
      missions.addListener(() {
        if (missions.stage == MissionStage.completed) unawaited(auth.signOut());
      });
      missions.submitAnswer('mapa');
      expect(missions.selectedMission, isNull);
      expect(missions.progress[first], MissionStage.awaitingLocation);
      expect(missions.canAnswer, isFalse);
    },
  );
}
