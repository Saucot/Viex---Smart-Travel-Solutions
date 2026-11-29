import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:viex/controllers/auth_controller.dart';
import 'package:viex/main.dart';
import 'package:viex/services/coupon_qr_service.dart';
import 'package:viex/services/supabase_auth_config.dart';
import 'package:viex/views/coupon_qr_view.dart';
import 'package:viex/views/welcome_view.dart';

import '../fixtures/auth_fixture.dart';
import '../fixtures/qr_scanner_fixture.dart';

void main() {
  late FakeAuthService authService;
  late AuthController auth;
  late FakeScanner camera;
  late CouponQrService service;
  late MockClient httpClient;
  late List<String> codes;
  late Future<http.Response> Function() respond;
  final navigator = GlobalKey<NavigatorState>();

  http.Response result(String state) => http.Response(
    jsonEncode({
      'estado': state,
      if (state == 'valido') 'titulo': 'Visita de prueba',
    }),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  void prepare() {
    authService = FakeAuthService()..user = testAuthUser;
    auth = AuthController(authService);
    camera = FakeScanner();
    codes = [];
    respond = () async => result('valido');
    httpClient = MockClient((request) {
      expect(request.url.path, '/functions/v1/validar-cupon-qr');
      codes.add(
        (jsonDecode(request.body) as Map<String, dynamic>)['codigo_qr']
            as String,
      );
      return respond();
    });
    service = CouponQrService(
      config: const SupabaseAuthConfig(
        url: 'https://qr-view-test.invalid',
        publicKey: 'sb_publishable_test-only',
      ),
      authService: authService,
      client: httpClient,
    );
  }

  void flowTest(String name, Future<void> Function(WidgetTester) body) {
    testWidgets(name, (tester) async {
      prepare();
      try {
        await body(tester);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        auth.dispose();
        service.close();
        httpClient.close();
        await authService.close();
      }
    });
  }

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(430, 932),
  }) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        navigatorObservers: [couponQrRouteObserver],
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => CouponQrView(
                    authController: auth,
                    couponService: service,
                    scannerController: camera,
                    previewBuilder: (_, _) => const SizedBox.expand(),
                  ),
                ),
              ),
              child: const Text('Abrir prueba'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir prueba'));
    await tester.pumpAndSettle();
  }

  Future<void> flush(WidgetTester tester) async {
    // Stream cancellation and asset decoding can finish outside fake time.
    for (var turn = 0; turn < 4; turn++) {
      await tester.pump();
      await tester.runAsync(() => Future<void>(() {}));
    }
    await tester.pump();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await flush(tester);
  }

  flowTest('manual vacío, pegar, consultar, carga y nueva consulta', (
    tester,
  ) async {
    final pending = Completer<http.Response>();
    respond = () => pending.future;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData'
          ? {'text': '  código-copiado  '}
          : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await open(tester);
    await tap(tester, find.text('Manual'));
    await tester.pumpAndSettle();
    final submit = find.widgetWithText(FilledButton, 'Consultar cupón');
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
    await tester.enterText(find.byType(TextField), '   ');
    await tester.pump();
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
    await tap(tester, find.text('Pegar'));
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '  código-copiado  ',
    );
    await tap(tester, submit);
    expect(codes, ['código-copiado']);
    expect(find.text('Validando cupón…'), findsOneWidget);
    expect(find.text('código-copiado'), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Cámara'))
          .onPressed,
      isNull,
    );
    pending.complete(result('invalido'));
    await flush(tester);
    await tester.pumpAndSettle();
    expect(find.text('Cupón inválido'), findsOneWidget);
    await tap(tester, find.text('Nueva consulta'));
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
  });

  flowTest(
    'cámara valida una vez por ciclo y admite el mismo código al rearmar',
    (tester) async {
      final pending = Completer<http.Response>();
      respond = () => pending.future;
      await open(tester);
      expect(camera.starts, 1);
      camera.emit(qr('codigo-de-prueba'));
      camera.emit(qr('codigo-de-prueba'));
      await flush(tester);
      expect(codes, ['codigo-de-prueba']);
      expect(camera.value.isRunning, isFalse);
      expect(find.text('Validando cupón…'), findsOneWidget);
      pending.complete(result('valido'));
      await flush(tester);
      await tester.pumpAndSettle();
      expect(find.text('Visita de prueba'), findsOneWidget);
      await tap(tester, find.text('Nueva consulta'));
      await tester.pumpAndSettle();
      expect(camera.starts, 2);
      camera.late(0, qr('obsoleto'));
      camera.emit(qr('codigo-de-prueba'));
      await flush(tester);
      await tester.pumpAndSettle();
      expect(codes, ['codigo-de-prueba', 'codigo-de-prueba']);
    },
  );

  flowTest('permiso denegado ofrece modo manual y no rearma por sí solo', (
    tester,
  ) async {
    camera.startStateError = MobileScannerErrorCode.permissionDenied;
    await open(tester);
    expect(find.text('Permiso de cámara denegado'), findsOneWidget);
    expect(camera.starts, 1);
    await tap(tester, find.text('Ingresar código manualmente'));
    expect(find.byType(TextField), findsOneWidget);
    expect(codes, isEmpty);
  });

  flowTest('pausa y cobertura cierran la cámara, al volver se reanuda', (
    tester,
  ) async {
    await open(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await flush(tester);
    expect(camera.value.isRunning, isFalse);
    camera.late(0, qr('obsoleto-por-pausa'));
    expect(codes, isEmpty);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(camera.starts, 2);
    unawaited(
      navigator.currentState!.push<void>(
        MaterialPageRoute(
          builder: (_) => const Scaffold(body: Text('Cubierta')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await flush(tester);
    expect(camera.value.isRunning, isFalse);
    camera.late(1, qr('obsoleto-por-cobertura'));
    expect(codes, isEmpty);
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(camera.starts, 3);
  });

  flowTest('salir durante el cierre de cámara invalida la captura pendiente', (
    tester,
  ) async {
    await open(tester);
    camera.stopGate = Completer<void>();
    camera.emit(qr('captura-pendiente'));
    await tester.pump();
    await tap(tester, find.byTooltip('Volver'));
    camera.stopGate!.complete();
    await tester.pumpAndSettle();
    expect(codes, isEmpty);
    expect(camera.disposals, 1);
  });

  flowTest('el diálogo de permiso no provoca un segundo inicio', (
    tester,
  ) async {
    camera.startGate = Completer<void>();
    await open(tester);
    expect(camera.starts, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await flush(tester);
    expect(camera.starts, 1);
    camera.startGate!.complete();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await flush(tester);
    expect(camera.starts, 1);
    expect(camera.value.isRunning, isTrue);
  });

  flowTest('salir durante HTTP descarta el resultado tardío', (tester) async {
    final pending = Completer<http.Response>();
    respond = () => pending.future;
    await open(tester);
    camera.emit(qr('consulta-pendiente'));
    await flush(tester);
    expect(codes, ['consulta-pendiente']);
    await tap(tester, find.byTooltip('Volver'));
    pending.complete(result('valido'));
    await flush(tester);
    await tester.pumpAndSettle();
    expect(find.byType(CouponQrView), findsNothing);
    expect(tester.takeException(), isNull);
    expect(camera.disposals, 1);
  });

  flowTest('logout invalida HTTP y vacía el código antes de otro inicio', (
    tester,
  ) async {
    final pending = Completer<http.Response>();
    respond = () => pending.future;
    await open(tester);
    await tap(tester, find.text('Manual'));
    await tester.enterText(find.byType(TextField), 'codigo-sesion-a');
    await tester.pump();
    await tap(tester, find.widgetWithText(FilledButton, 'Consultar cupón'));
    expect(codes, ['codigo-sesion-a']);
    await auth.signOut();
    pending.complete(result('valido'));
    await tester.pumpAndSettle();
    expect(find.text('Inicia sesión para consultar un cupón.'), findsOneWidget);
    expect(find.text('Visita de prueba'), findsNothing);
    await auth.signIn(
      email: 'test@example.invalid',
      password: 'test-only-password',
    );
    await flush(tester);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
  });

  flowTest('en un tamaño pequeño se puede desplazar hasta la acción', (
    tester,
  ) async {
    await open(tester, size: const Size(320, 570));
    await tap(tester, find.text('Manual'));
    await tester.enterText(find.byType(TextField), 'codigo');
    await tester.pump();
    final submit = find.widgetWithText(FilledButton, 'Consultar cupón');
    await tap(tester, submit);
    await tester.pumpAndSettle();
    expect(codes, ['codigo']);
    expect(tester.takeException(), isNull);
  });

  flowTest(
    'Explorar abre la consulta con el Auth compartido y recupera su contexto',
    (tester) async {
      authService.user = null;
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MyApp(authService: authService, couponQrService: service),
      );
      final router = GoRouter.of(tester.element(find.byType(WelcomeView)));
      router.go('/explorar');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Consultar cupón'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tap(tester, find.text('Consultar cupón'));
      await tester.pumpAndSettle();
      expect(
        find.text('Inicia sesión para consultar un cupón.'),
        findsOneWidget,
      );
      expect(codes, isEmpty);
      await tap(tester, find.byTooltip('Volver'));
      await tester.scrollUntilVisible(
        find.text('Consultar cupón'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Consultar cupón'), findsOneWidget);
    },
  );
}
