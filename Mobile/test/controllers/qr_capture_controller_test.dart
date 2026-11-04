import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:viex/controllers/auth_controller.dart';
import 'package:viex/controllers/qr_capture_controller.dart';
import 'package:viex/models/user_profile.dart';

import '../fixtures/auth_fixture.dart';

/// Conserva callbacks cancelados para reproducir entregas tardías del plugin.
class CaptureStream extends Stream<BarcodeCapture> {
  final events = StreamController<BarcodeCapture>.broadcast(sync: true);
  final callbacks = <void Function(BarcodeCapture)>[];

  @override
  StreamSubscription<BarcodeCapture> listen(
    void Function(BarcodeCapture)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    if (onData != null) callbacks.add(onData);
    return events.stream.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }
}

/// Doble de las APIs públicas 7.5.0; nunca invoca la cámara nativa.
class FakeScanner extends MobileScannerController {
  FakeScanner({super.autoStart = false, super.returnImage = false});
  final captures = CaptureStream();
  int starts = 0;
  int stops = 0;
  int disposals = 0;
  int activeStarts = 0;
  int maximumStarts = 0;
  bool closed = false;
  Completer<void>? startGate;
  Completer<void>? stopGate;
  Object? startFailure;
  Object? stopFailure;
  MobileScannerErrorCode? startStateError;
  void Function()? afterStop;

  @override
  Stream<BarcodeCapture> get barcodes => captures;

  @override
  Future<void> start({
    CameraFacing? cameraDirection,
    CameraLensType? cameraLensType,
  }) async {
    starts++;
    activeStarts++;
    if (activeStarts > maximumStarts) maximumStarts = activeStarts;
    try {
      await startGate?.future;
      if (closed) return;
      if (startFailure != null) throw startFailure!;
      value = value.copyWith(
        isInitialized: true,
        isRunning: startStateError == null,
        error: startStateError == null
            ? null
            : MobileScannerException(errorCode: startStateError!),
      );
    } finally {
      activeStarts--;
    }
  }

  @override
  Future<void> stop() async {
    stops++;
    await stopGate?.future;
    if (closed) return;
    if (stopFailure != null) throw stopFailure!;
    value = value.copyWith(isRunning: false);
    afterStop?.call();
  }

  void emit(BarcodeCapture capture) => captures.events.add(capture);
  void late(int index, BarcodeCapture capture) =>
      captures.callbacks[index](capture);

  // El super libera recursos nativos: este doble no posee ninguno.
  @override
  // ignore: must_call_super
  Future<void> dispose() async {
    if (closed) return;
    closed = true;
    disposals++;
    await captures.events.close();
    // No llamar super.dispose: liberaría una cámara nativa inexistente.
  }
}

BarcodeCapture qr(String? text) => BarcodeCapture(
  barcodes: [Barcode(format: BarcodeFormat.qrCode, rawValue: text)],
);

void main() {
  late FakeAuthService authService;
  late AuthController auth;
  late FakeScanner camera;
  late QrCaptureController controller;
  Future<void> tick() => Future<void>.delayed(Duration.zero);
  Future<void> login() => auth.signIn(
    email: 'test@example.invalid',
    password: 'test-only-password',
  );
  Future<void> scan() async {
    await login();
    await controller.start();
    expect(controller.status, QrCaptureStatus.scanning);
  }

  setUp(() {
    authService = FakeAuthService()
      ..fetchProfile = (id) async => UserProfile.fromJson(
        profileFixture(authId: id)
          ..['id'] = id == testAuthId ? testProfileId : 'other-test-profile',
      );
    auth = AuthController(authService);
    camera = FakeScanner();
    controller = QrCaptureController(
      authController: auth,
      scannerController: camera,
    );
  });

  tearDown(() async {
    controller.dispose();
    camera.startGate?.completeIfPending();
    camera.stopGate?.completeIfPending();
    await controller.settled;
    auth.dispose();
    await authService.close();
  });

  test(
    'sin sesión no arranca y login no solicita cámara automáticamente',
    () async {
      expect(controller.status, QrCaptureStatus.signedOut);
      await controller.start();
      await controller.restart();
      expect(camera.starts, 0);
      await login();
      expect(controller.status, QrCaptureStatus.idle);
      expect(controller.canStart, isTrue);
      expect(camera.starts, 0);
    },
  );

  test('requiere perfil propio', () async {
    authService.fetchProfile = (_) async => null;
    await login();
    await controller.start();
    expect(camera.starts, 0);
    expect(controller.status, QrCaptureStatus.signedOut);
  });

  test(
    'configuración predeterminada sin imágenes ni arranque automático',
    () async {
      final separate = QrCaptureController(authController: auth);
      expect(separate.camera.autoStart, isFalse);
      expect(separate.camera.returnImage, isFalse);
      expect(separate.camera.formats, [BarcodeFormat.qrCode]);
      separate.dispose();
      // El SDK real no tiene plataforma en esta prueba: no se arranca.
      await separate.settled;
    },
  );

  for (final useImage in [false, true]) {
    test(
      'rechaza configuración que ${useImage ? 'devuelve imágenes' : 'autoarranca'}',
      () async {
        final invalid = FakeScanner(
          autoStart: !useImage,
          returnImage: useImage,
        );
        expect(
          () => QrCaptureController(
            authController: auth,
            scannerController: invalid,
          ),
          throwsArgumentError,
        );
        await invalid.dispose();
      },
    );
  }

  for (final text in [
    'codigo-prueba',
    ' https://example.invalid/a?x=1 ',
    '{"codigo_qr":"solo-texto-de-prueba"}',
    'prefijo:sin-interpretar',
  ]) {
    test('entrega texto intacto: $text', () async {
      await scan();
      camera.emit(qr(text));
      await controller.settled;
      expect(controller.status, QrCaptureStatus.captured);
      expect(controller.capturedText, text);
      expect(camera.value.isRunning, isFalse);
      expect(authService.refreshCalls, 0);
    });
  }

  test('ignora formatos ajenos, texto nulo, vacío y espacios', () async {
    await scan();
    camera.emit(
      const BarcodeCapture(
        barcodes: [Barcode(format: BarcodeFormat.code128, rawValue: 'no-qr')],
      ),
    );
    for (final text in [null, '', ' \n\t ']) {
      camera.emit(qr(text));
    }
    camera.emit(const BarcodeCapture());
    await controller.settled;
    expect(controller.status, QrCaptureStatus.scanning);
    expect(controller.capturedText, isNull);
  });

  test('no elige arbitrariamente entre QR distintos del fotograma', () async {
    await scan();
    camera.emit(
      BarcodeCapture(barcodes: [...qr('a').barcodes, ...qr('b').barcodes]),
    );
    expect(controller.status, QrCaptureStatus.scanning);
    camera.emit(
      BarcodeCapture(barcodes: [...qr('a').barcodes, ...qr('a').barcodes]),
    );
    await controller.settled;
    expect(controller.capturedText, 'a');
  });

  test(
    'bloquea duplicados síncronamente y rearma el mismo texto al reiniciar',
    () async {
      await scan();
      var deliveries = 0;
      controller.addListener(() {
        if (controller.status == QrCaptureStatus.captured) deliveries++;
      });
      camera.emit(qr('duplicado'));
      camera.emit(qr('duplicado'));
      camera.emit(qr('otro'));
      expect(controller.status, QrCaptureStatus.stopping);
      await controller.settled;
      expect(deliveries, 1);
      expect(controller.capturedText, 'duplicado');
      await controller.restart();
      camera.emit(qr('duplicado'));
      await controller.settled;
      expect(deliveries, 2);
      expect(camera.starts, 2);
    },
  );

  test('start repetido no inicia operaciones simultáneas', () async {
    await login();
    final first = controller.start();
    final second = controller.start();
    await Future.wait([first, second]);
    expect(camera.starts, 1);
  });

  test('stop limpia resultado y permite una nueva captura legítima', () async {
    await scan();
    camera.emit(qr('anterior'));
    await controller.settled;
    await controller.stop();
    expect(controller.capturedText, isNull);
    camera.late(0, qr('tardio'));
    expect(controller.capturedText, isNull);
    await controller.start();
    camera.emit(qr('nuevo'));
    await controller.settled;
    expect(controller.capturedText, 'nuevo');
  });

  test('callback de suscripción anterior no afecta un reinicio', () async {
    await scan();
    await controller.restart();
    camera.late(0, qr('tardio'));
    expect(controller.status, QrCaptureStatus.scanning);
    expect(controller.capturedText, isNull);
    camera.emit(qr('vigente'));
    await controller.settled;
    expect(controller.capturedText, 'vigente');
  });

  test(
    'stop durante start pendiente no deja cámara ni resultado activo',
    () async {
      await login();
      camera.startGate = Completer<void>();
      final first = controller.start();
      await tick();
      expect(camera.starts, 1);
      final stopping = controller.stop();
      camera.startGate!.complete();
      await Future.wait([first, stopping]);
      expect(controller.status, QrCaptureStatus.idle);
      expect(camera.value.isRunning, isFalse);
      camera.late(0, qr('tardio'));
      expect(controller.capturedText, isNull);
    },
  );

  test('reinicio durante start serializa operaciones nativas', () async {
    await login();
    camera.startGate = Completer<void>();
    final first = controller.start();
    await tick();
    final second = controller.restart();
    camera.startGate!.complete();
    await Future.wait([first, second]);
    expect(camera.starts, 2);
    expect(camera.maximumStarts, 1);
    expect(controller.status, QrCaptureStatus.scanning);
    camera.late(0, qr('anterior'));
    expect(controller.capturedText, isNull);
  });

  for (final action in ['stop', 'logout', 'dispose']) {
    test(
      '$action desde listener starting impide adquisición posterior',
      () async {
        await login();
        controller.addListener(() {
          if (controller.status != QrCaptureStatus.starting) return;
          switch (action) {
            case 'stop':
              unawaited(controller.stop());
            case 'logout':
              unawaited(auth.signOut());
            case 'dispose':
              controller.dispose();
          }
        });
        await controller.start();
        await controller.settled;
        expect(camera.starts, 0);
        expect(controller.capturedText, isNull);
      },
    );
  }

  for (final action in ['stop', 'logout', 'dispose']) {
    test('$action desde listener stopping impide entregar texto', () async {
      await scan();
      controller.addListener(() {
        if (controller.status != QrCaptureStatus.stopping) return;
        switch (action) {
          case 'stop':
            unawaited(controller.stop());
          case 'logout':
            unawaited(auth.signOut());
          case 'dispose':
            controller.dispose();
        }
      });
      camera.emit(qr('descartado'));
      await controller.settled;
      expect(controller.capturedText, isNull);
      expect(controller.status, isNot(QrCaptureStatus.captured));
    });
  }

  test(
    'logout durante limpieza impide publicar un positivo ya calculado',
    () async {
      await scan();
      camera.afterStop = () => unawaited(auth.signOut());
      camera.emit(qr('descartado'));
      await controller.settled;
      expect(controller.capturedText, isNull);
      expect(controller.status, QrCaptureStatus.signedOut);
    },
  );

  test('cierre durante limpieza impide publicar y permite reiniciar', () async {
    await scan();
    camera.afterStop = () {
      camera.afterStop = null;
      unawaited(controller.stop());
    };
    camera.emit(qr('descartado'));
    await controller.settled;
    expect(controller.capturedText, isNull);
    await controller.restart();
    camera.emit(qr('vigente'));
    await controller.settled;
    expect(controller.capturedText, 'vigente');
  });

  test(
    'logout limpia captura y no arranca automáticamente al volver',
    () async {
      await scan();
      camera.emit(qr('usuario-anterior'));
      await controller.settled;
      await auth.signOut();
      expect(controller.capturedText, isNull);
      expect(controller.status, QrCaptureStatus.signedOut);
      await login();
      await controller.settled;
      expect(camera.starts, 1);
      expect(controller.status, QrCaptureStatus.idle);
    },
  );

  test('cambio de cuenta descarta callbacks de la cuenta anterior', () async {
    await scan();
    authService.emit(const AuthUser(id: otherAuthId));
    expect(controller.capturedText, isNull);
    await tick();
    await controller.settled;
    expect(controller.status, QrCaptureStatus.idle);
    camera.late(0, qr('cuenta-anterior'));
    expect(controller.capturedText, isNull);
    await controller.start();
    camera.emit(qr('cuenta-vigente'));
    await controller.settled;
    expect(controller.capturedText, 'cuenta-vigente');
  });

  test('refresh de la misma identidad conserva el ciclo de captura', () async {
    await scan();
    authService.emit(testAuthUser);
    await tick();
    expect(controller.status, QrCaptureStatus.scanning);
    expect(camera.starts, 1);
    camera.emit(qr('vigente'));
    await controller.settled;
    expect(controller.capturedText, 'vigente');
  });

  for (final code in [
    MobileScannerErrorCode.permissionDenied,
    MobileScannerErrorCode.unsupported,
    MobileScannerErrorCode.controllerNotAttached,
  ]) {
    test(
      'start resuelto con value.error $code no se trata como éxito',
      () async {
        await login();
        camera.startStateError = code;
        await controller.start();
        await controller.settled;
        expect(controller.status, QrCaptureStatus.error);
        expect(controller.errorCode, code);
        expect(controller.capturedText, isNull);
        camera.startStateError = null;
        await controller.restart();
        expect(controller.status, QrCaptureStatus.scanning);
      },
    );
  }

  test('excepción nativa conserva solo código seguro', () async {
    await login();
    camera.startFailure = MobileScannerException(
      errorCode: MobileScannerErrorCode.permissionDenied,
    );
    await controller.start();
    await controller.settled;
    expect(controller.errorCode, MobileScannerErrorCode.permissionDenied);
    expect(controller.capturedText, isNull);
  });

  test('error genérico no expone detalles del proveedor', () async {
    await login();
    camera.startFailure = StateError('dato-interno-de-prueba');
    await controller.start();
    await controller.settled;
    expect(controller.errorCode, MobileScannerErrorCode.genericError);
    expect(controller.status, QrCaptureStatus.error);
  });

  test('error runtime de cámara detiene y descarta callbacks', () async {
    await scan();
    camera.value = camera.value.copyWith(
      error: MobileScannerException(
        errorCode: MobileScannerErrorCode.permissionDenied,
      ),
    );
    await controller.settled;
    camera.late(0, qr('tardio'));
    expect(controller.status, QrCaptureStatus.error);
    expect(controller.capturedText, isNull);
  });

  test('error del stream no publica texto ni filtra excepción', () async {
    await scan();
    camera.captures.events.addError(StateError('interno'));
    await controller.settled;
    expect(controller.errorCode, MobileScannerErrorCode.genericError);
    expect(controller.capturedText, isNull);
  });

  test('fallo de stop impide entregar texto y admite recuperación', () async {
    await scan();
    camera.stopFailure = StateError('interno');
    camera.emit(qr('no-entregar'));
    await controller.settled;
    expect(controller.status, QrCaptureStatus.error);
    expect(controller.capturedText, isNull);
    camera.stopFailure = null;
    await controller.restart();
    camera.emit(qr('recuperado'));
    await controller.settled;
    expect(controller.capturedText, 'recuperado');
  });

  test(
    'dispose libera inicio pendiente e ignora callbacks sin disponer Auth',
    () async {
      await login();
      camera.startGate = Completer<void>();
      final starting = controller.start();
      await tick();
      controller.dispose();
      expect(camera.closed, isTrue);
      camera.late(0, qr('tardio'));
      expect(controller.capturedText, isNull);
      camera.startGate!.complete();
      await starting;
      await controller.settled;
      expect(camera.disposals, 1);
      await auth.signOut();
      expect(auth.status, AuthStatus.unauthenticated);
    },
  );

  test('no entrega texto hasta completar el cierre de cámara', () async {
    await scan();
    camera.stopGate = Completer<void>();
    camera.emit(qr('pendiente'));
    await tick();
    expect(controller.status, QrCaptureStatus.stopping);
    expect(controller.capturedText, isNull);
    camera.emit(qr('duplicado'));
    camera.stopGate!.complete();
    await controller.settled;
    expect(controller.capturedText, 'pendiente');
  });

  test(
    'cambio de cuenta durante stop pendiente descarta el texto anterior',
    () async {
      await scan();
      camera.stopGate = Completer<void>();
      camera.emit(qr('usuario-anterior'));
      await tick();
      authService.emit(const AuthUser(id: otherAuthId));
      await tick();
      camera.stopGate!.complete();
      await controller.settled;
      expect(controller.capturedText, isNull);
      expect(controller.status, QrCaptureStatus.idle);
      await controller.start();
      camera.emit(qr('usuario-vigente'));
      await controller.settled;
      expect(controller.capturedText, 'usuario-vigente');
    },
  );

  test(
    'reinicio durante cierre descarta el resultado que estaba pendiente',
    () async {
      await scan();
      camera.stopGate = Completer<void>();
      camera.emit(qr('anterior'));
      await tick();
      final restarting = controller.restart();
      camera.stopGate!.complete();
      await restarting;
      expect(controller.status, QrCaptureStatus.scanning);
      expect(controller.capturedText, isNull);
      camera.emit(qr('nuevo'));
      await controller.settled;
      expect(controller.capturedText, 'nuevo');
    },
  );

  test(
    'logout durante inicio pendiente requiere otro inicio explícito',
    () async {
      await login();
      camera.startGate = Completer<void>();
      final starting = controller.start();
      await tick();
      await auth.signOut();
      camera.startGate!.complete();
      await starting;
      await controller.settled;
      expect(camera.value.isRunning, isFalse);
      expect(controller.status, QrCaptureStatus.signedOut);
      await login();
      expect(camera.starts, 1);
      await controller.start();
      expect(camera.starts, 2);
      expect(controller.status, QrCaptureStatus.scanning);
    },
  );
}

extension on Completer<void> {
  void completeIfPending() {
    if (!isCompleted) complete();
  }
}
