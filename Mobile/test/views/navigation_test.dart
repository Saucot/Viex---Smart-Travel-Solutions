import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:viex/main.dart';
import 'package:viex/views/welcome_view.dart';

void main() {
  testWidgets('La bienvenida permite abrir el registro', (tester) async {
    await tester.pumpWidget(const MyApp());
    expect(
      find.text('Descubre experiencias auténticas cerca de ti'),
      findsOneWidget,
    );
    await tester.tap(find.text('Crear Cuenta'));
    await tester.pumpAndSettle();
    expect(find.text('Nombre(s)'), findsOneWidget);
    expect(find.text('Apellido(s)'), findsOneWidget);
    expect(find.text('Correo Electrónico'), findsOneWidget);
  });

  testWidgets('Inicio de sesión separa login real y demostración', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.tap(find.text('Iniciar Sesión'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Iniciar sesión'), findsOneWidget);
    expect(find.text('Continuar con Google'), findsOneWidget);
    expect(find.text('Ver demostración sin iniciar sesión'), findsOneWidget);
  });

  testWidgets(
    'Itinerarios abre presupuesto demo y conserva el importe al volver',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MyApp());
      final router = GoRouter.of(tester.element(find.byType(WelcomeView)));
      router.go('/inicio');
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(NavigationDestination, 'Itinerarios'),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Presupuesto de demostración'),
        100,
      );
      await tester.tap(find.text('Presupuesto de demostración'));
      await tester.pumpAndSettle();
      expect(find.text('Presupuesto provisional'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), '80.25');
      await tester.tap(find.text('Aplicar presupuesto'));
      await tester.pumpAndSettle();
      router.pop();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Presupuesto de demostración'),
        100,
      );
      await tester.tap(find.text('Presupuesto de demostración'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const Key('budget-current'))).data,
        r'$80.25 MXN',
      );
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField))
            .controller!
            .text,
        '80.25',
      );
      expect(tester.takeException(), isNull);
    },
  );
}
