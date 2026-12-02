import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:viex/controllers/auth_controller.dart';
import 'package:viex/models/user_profile.dart';
import 'package:viex/services/supabase_auth_service.dart';

import '../fixtures/auth_fixture.dart';

void main() {
  late FakeAuthService service;
  late AuthController controller;

  Future<void> login() => controller.signIn(
    email: 'test@example.invalid',
    password: 'not-a-real-password',
  );
  Future<void> settle() => Future<void>.delayed(Duration.zero);

  Future<RegistrationResult> register() => controller.signUp(
    email: 'test@example.invalid',
    password: 'test-only-password',
    name: 'Alex Daniel',
    lastNames: 'Moreno García',
  );

  setUp(() {
    service = FakeAuthService();
    controller = AuthController(service);
  });
  tearDown(() async {
    controller.dispose();
    await service.close();
  });

  test('estado inicial sin identidad, perfil ni token', () async {
    expect(controller.status, AuthStatus.unauthenticated);
    expect(controller.user, isNull);
    expect(controller.profile, isNull);
    expect(await controller.validAccessToken(), isNull);
    expect(service.restorationCalls, 0);
  });

  AuthController restart() {
    controller.dispose();
    return controller = AuthController(service);
  }

  test(
    'valida sesión antes de cargar perfil y evita refrescos duplicados',
    () async {
      final saved = Completer<AuthUser?>();
      final profile = Completer<UserProfile?>();
      service
        ..user = testAuthUser
        ..restore = (() => saved.future)
        ..fetchProfile = (_) => profile.future;
      restart();
      expect(controller.status, AuthStatus.restoring);
      expect(await controller.validAccessToken(), isNull);
      service.emit(testAuthUser);
      expect(service.profileRequests, isEmpty);
      saved.complete(testAuthUser);
      await settle();
      expect(controller.status, AuthStatus.loading);
      service.emit(testAuthUser);
      expect(service.profileRequests, [testAuthId]);
      profile.complete(UserProfile.fromJson(profileFixture()));
      await settle();
      expect(controller.confirmedProfile?.id, testProfileId);
      expect(service.loginCalls, 0);
    },
  );

  for (final (failure, status) in [
    (AuthFailure.sessionExpired, AuthStatus.sessionExpired),
    (AuthFailure.session, AuthStatus.sessionInvalid),
  ]) {
    test('arranque rechaza credenciales guardadas: ${failure.name}', () async {
      service
        ..user = testAuthUser
        ..restore = () async {
          service.emit(null);
          throw AuthServiceException(failure);
        };
      restart();
      await settle();
      expect(controller.status, status);
      expect(controller.confirmedProfile, isNull);
      expect(await controller.validAccessToken(), isNull);
      expect(service.profileRequests, isEmpty);
    });
  }

  test(
    'error temporal de restauración ofrece otro intento sin exponer identidad',
    () async {
      service
        ..user = testAuthUser
        ..restore = () async {
          service.events.addError(
            const AuthServiceException(AuthFailure.network),
          );
          throw const AuthServiceException(AuthFailure.network);
        };
      restart();
      await settle();
      expect(controller.status, AuthStatus.error);
      expect(controller.canRetryRestoration, isTrue);
      expect(controller.user, isNull);
      expect(service.profileRequests, isEmpty);
      service.emit(testAuthUser);
      await settle();
      expect(service.profileRequests, isEmpty);
      service.restore = () async => testAuthUser;
      await controller.retryRestoration();
      expect(controller.status, AuthStatus.authenticated);
      expect(service.restorationCalls, 2);
      expect(service.profileRequests, [testAuthId]);
    },
  );

  test('logout descarta una restauración anterior que llega tarde', () async {
    final pending = Completer<AuthUser?>();
    service
      ..user = testAuthUser
      ..restore = () => pending.future;
    restart();
    expect(controller.status, AuthStatus.restoring);
    await controller.signOut();
    pending.complete(testAuthUser);
    await settle();
    expect(controller.status, AuthStatus.unauthenticated);
    expect(service.profileRequests, isEmpty);
    restart();
    expect(controller.status, AuthStatus.unauthenticated);
    expect(service.restorationCalls, 1);
  });

  test(
    'alta pendiente, sin perfil ni acceso; bloquea un segundo envío',
    () async {
      final pending = Completer<AuthUser?>();
      service.register = () => pending.future;
      final first = register();
      expect(controller.isLoading, isTrue);
      expect(await register(), RegistrationResult.discarded);
      expect(service.registrationCalls, 1);
      pending.complete(null);
      expect(await first, RegistrationResult.confirmationPending);
      expect(controller.status, AuthStatus.unauthenticated);
      expect(controller.confirmedProfile, isNull);
      expect(await controller.validAccessToken(), isNull);
      expect(service.profileRequests, isEmpty);
    },
  );

  test('alta con sesión válida confirma el perfil propio una vez', () async {
    service.register = () async => testAuthUser;
    expect(await register(), RegistrationResult.authenticated);
    expect(controller.confirmedProfile?.authId, testAuthId);
    expect(service.profileRequests, [testAuthId]);
  });

  test('alta tardía se descarta después de cerrar sesión', () async {
    final pending = Completer<AuthUser?>();
    service.register = () => pending.future;
    final first = register();
    await controller.signOut();
    pending.complete(testAuthUser);
    expect(await first, RegistrationResult.discarded);
    expect(controller.status, AuthStatus.unauthenticated);
    expect(controller.confirmedProfile, isNull);
    expect(service.profileRequests, isEmpty);
  });

  test('error de registro conserva el mensaje tipado y sin perfil', () async {
    service.register = () async =>
        throw const AuthServiceException(AuthFailure.rateLimited);
    expect(await register(), RegistrationResult.failed);
    expect(controller.status, AuthStatus.error);
    expect(controller.message, contains('demasiadas solicitudes'));
    expect(controller.confirmedProfile, isNull);
  });

  for (final missing in [true, false]) {
    test(
      'permite reintentar el perfil de la sesión vigente (ausente=$missing)',
      () async {
        service.fetchProfile = (_) async {
          if (missing) return null;
          throw const AuthServiceException(AuthFailure.network);
        };
        await login();
        expect(controller.canRetryProfile, isTrue);
        expect(await controller.validAccessToken(), isNull);
        service.fetchProfile = (id) async =>
            UserProfile.fromJson(profileFixture(authId: id));
        await controller.retryProfile();
        expect(controller.confirmedProfile?.authId, testAuthId);
        expect(service.loginCalls, 1);
      },
    );
  }

  test('fallo de red al obtener token no borra sesión ni perfil', () async {
    await login();
    service.token = () async =>
        throw const AuthServiceException(AuthFailure.network);
    await expectLater(
      controller.validAccessToken(),
      throwsA(isA<AuthServiceException>()),
    );
    expect(controller.status, AuthStatus.authenticated);
    expect(controller.user?.id, testAuthId);
    expect(controller.profile?.id, testProfileId);
    expect(service.logoutCalls, 0);
    service.token = () async => 'test-only-recovered-token';
    expect(await controller.validAccessToken(), 'test-only-recovered-token');
    expect(controller.message, isNull);
  });

  test(
    'refresh forzado obtiene un token nuevo sin duplicar el perfil',
    () async {
      await login();
      service.refresh = () async => 'test-only-refreshed-token';
      expect(
        await controller.validAccessToken(forceRefresh: true),
        'test-only-refreshed-token',
      );
      expect(service.refreshCalls, 1);
      expect(service.profileRequests, [testAuthId]);
    },
  );

  test(
    'error de red del stream no invalida una identidad aún vigente',
    () async {
      await login();
      service.events.addError(const AuthServiceException(AuthFailure.network));
      expect(controller.status, AuthStatus.authenticated);
      expect(controller.profile?.id, testProfileId);
      expect(service.logoutCalls, 0);
    },
  );

  test(
    'refresh rechazado invalida el contexto en vez de entregar token',
    () async {
      await login();
      service.refresh = () async =>
          throw const AuthServiceException(AuthFailure.session);
      expect(await controller.validAccessToken(forceRefresh: true), isNull);
      expect(controller.status, AuthStatus.error);
      expect(controller.profile, isNull);
    },
  );

  test('login y perfil propios confirmados; IDs diferenciados', () async {
    await login();
    expect(controller.status, AuthStatus.authenticated);
    expect(controller.user?.id, testAuthId);
    expect(controller.profile?.id, testProfileId);
    expect(controller.profile?.authId, testAuthId);
    expect(service.profileRequests, [testAuthId]);
    expect(await controller.validAccessToken(), 'test-only-access-token');
  });

  test(
    'perfil ausente mantiene estado explícito sin autorizar operaciones',
    () async {
      service.fetchProfile = (_) async => null;
      await login();
      expect(controller.status, AuthStatus.profileMissing);
      expect(controller.user?.id, testAuthId);
      expect(controller.profile, isNull);
      expect(controller.message, contains('no hay un perfil propio'));
      expect(await controller.validAccessToken(), isNull);
    },
  );

  test('error de credenciales y red nunca conserva datos anteriores', () async {
    for (final failure in [AuthFailure.credentials, AuthFailure.network]) {
      service.login = () async => throw AuthServiceException(failure);
      await login();
      expect(controller.status, AuthStatus.error);
      expect(controller.user, isNull);
      expect(controller.profile, isNull);
      expect(controller.message, AuthServiceException(failure).message);
    }
  });

  test(
    'logout limpia datos y bloquea cualquier respuesta o evento tardío',
    () async {
      await login();
      await controller.signOut();
      service.emit(testAuthUser);
      await settle();
      expect(controller.status, AuthStatus.unauthenticated);
      expect(controller.user, isNull);
      expect(controller.profile, isNull);
      expect(await controller.validAccessToken(), isNull);
    },
  );

  test('logout sin red limpia datos e informa límite de revocación', () async {
    await login();
    service.logout = () async =>
        throw const AuthServiceException(AuthFailure.network);
    await controller.signOut();
    expect(controller.status, AuthStatus.unauthenticated);
    expect(controller.profile, isNull);
    expect(controller.message, contains('revocación remota'));
    expect(await controller.validAccessToken(), isNull);
  });

  test('cambio de usuario limpia inmediatamente el perfil anterior', () async {
    await login();
    final pending = Completer<UserProfile?>();
    service.fetchProfile = (_) => pending.future;
    service.emit(const AuthUser(id: otherAuthId));
    expect(controller.status, AuthStatus.loading);
    expect(controller.profile, isNull);
    expect(controller.user?.id, otherAuthId);
    pending.complete(UserProfile.fromJson(profileFixture(authId: otherAuthId)));
    await settle();
    expect(controller.status, AuthStatus.authenticated);
    expect(controller.profile?.authId, otherAuthId);
  });

  test('refresh del mismo usuario no repite la consulta del perfil', () async {
    await login();
    service.emit(testAuthUser);
    await settle();
    expect(service.profileRequests, [testAuthId]);
    expect(controller.status, AuthStatus.authenticated);
  });

  test(
    'sesión caducada sin refresh válido descarta identidad y perfil',
    () async {
      await login();
      service.token = () async =>
          throw const AuthServiceException(AuthFailure.session);
      expect(await controller.validAccessToken(), isNull);
      expect(controller.status, AuthStatus.error);
      expect(controller.profile, isNull);
      expect(controller.user, isNull);
    },
  );

  test('evento signedOut invalida datos de sesión', () async {
    await login();
    service.emit(null);
    expect(controller.status, AuthStatus.unauthenticated);
    expect(controller.profile, isNull);
  });

  test(
    'errores del stream Auth se atienden sin exponer datos sensibles',
    () async {
      await login();
      service.events.addError(StateError('test-password-and-token'));
      expect(controller.status, AuthStatus.error);
      expect(controller.message, isNot(contains('test-password-and-token')));
      expect(controller.profile, isNull);
    },
  );

  test(
    'login duplicado mientras espera solo invoca una autenticación',
    () async {
      final pending = Completer<AuthUser>();
      service.login = () => pending.future;
      final first = login();
      await login();
      expect(service.loginCalls, 1);
      expect(controller.isLoading, isTrue);
      pending.complete(testAuthUser);
      await first;
      expect(controller.status, AuthStatus.authenticated);
    },
  );

  test(
    'login atrasado tras logout no vuelve a autenticar al controlador',
    () async {
      final pending = Completer<AuthUser>();
      service.login = () => pending.future;
      final first = login();
      await controller.signOut();
      pending.complete(testAuthUser);
      await first;
      expect(controller.status, AuthStatus.unauthenticated);
      expect(controller.profile, isNull);
      expect(service.profileRequests, isEmpty);
    },
  );

  test('perfil atrasado tras logout se descarta', () async {
    final pending = Completer<UserProfile?>();
    service.fetchProfile = (_) => pending.future;
    final first = login();
    await settle();
    await controller.signOut();
    pending.complete(UserProfile.fromJson(profileFixture()));
    await first;
    expect(controller.status, AuthStatus.unauthenticated);
    expect(controller.profile, isNull);
  });

  test('perfil atrasado de A nunca reemplaza perfil del usuario B', () async {
    final pending = Completer<UserProfile?>();
    service.fetchProfile = (id) => id == testAuthId
        ? pending.future
        : Future.value(UserProfile.fromJson(profileFixture(authId: id)));
    service.emit(testAuthUser);
    service.emit(const AuthUser(id: otherAuthId));
    await settle();
    pending.complete(UserProfile.fromJson(profileFixture()));
    await settle();
    expect(controller.user?.id, otherAuthId);
    expect(controller.profile?.authId, otherAuthId);
  });

  test('token atrasado tras logout no se entrega al consumidor', () async {
    await login();
    final pending = Completer<String?>();
    service.token = () => pending.future;
    final token = controller.validAccessToken();
    await controller.signOut();
    pending.complete('test-only-late-token');
    expect(await token, isNull);
  });

  test('perfil que no corresponde a Auth se rechaza', () async {
    service.fetchProfile = (_) async =>
        UserProfile.fromJson(profileFixture(authId: otherAuthId));
    await login();
    expect(controller.status, AuthStatus.error);
    expect(controller.profile, isNull);
  });

  test(
    'respuestas después de dispose no notifican ni generan excepción',
    () async {
      final separate = AuthController(service);
      final pending = Completer<AuthUser>();
      service.login = () => pending.future;
      final first = separate.signIn(
        email: 'test@example.invalid',
        password: 'test-only',
      );
      separate.dispose();
      pending.complete(testAuthUser);
      await first;
      expect(separate.profile, isNull);
    },
  );

  test('signInWithGoogle confirma perfil propio y entrega token', () async {
    expect(await controller.signInWithGoogle(), RegistrationResult.authenticated);
    expect(service.googleLoginCalls, 1);
    expect(controller.status, AuthStatus.authenticated);
    expect(controller.confirmedProfile?.id, testProfileId);
    expect(await controller.validAccessToken(), 'test-only-access-token');
  });

  test('cancelar Google deja estado limpio sin error ni perfil', () async {
    service.googleLogin = () async => null;
    expect(await controller.signInWithGoogle(), RegistrationResult.discarded);
    expect(controller.status, AuthStatus.unauthenticated);
    expect(controller.message, isNull);
    expect(controller.confirmedProfile, isNull);
    expect(service.profileRequests, isEmpty);
  });

  test('Google sin perfil propio bloquea acceso y permite reintentar', () async {
    service
      ..googleLogin = (() async => testAuthUser)
      ..fetchProfile = ((_) async => null);
    expect(await controller.signInWithGoogle(), RegistrationResult.failed);
    expect(controller.status, AuthStatus.profileMissing);
    expect(controller.canRetryProfile, isTrue);
    expect(await controller.validAccessToken(), isNull);
    service.fetchProfile = (id) async =>
        UserProfile.fromJson(profileFixture(authId: id));
    await controller.retryProfile();
    expect(controller.confirmedProfile?.authId, testAuthId);
    expect(service.googleLoginCalls, 1);
  });

  test('Google bloquea doble envío y descarta respuesta tardía tras logout', () async {
    final pending = Completer<AuthUser?>();
    service.googleLogin = () => pending.future;
    final first = controller.signInWithGoogle();
    expect(await controller.signInWithGoogle(), RegistrationResult.discarded);
    expect(service.googleLoginCalls, 1);
    await controller.signOut();
    pending.complete(testAuthUser);
    expect(await first, RegistrationResult.discarded);
    expect(controller.status, AuthStatus.unauthenticated);
    expect(controller.confirmedProfile, isNull);
    expect(service.profileRequests, isEmpty);
  });
}
