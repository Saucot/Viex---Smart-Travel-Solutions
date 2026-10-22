import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:viex/controllers/budget_controller.dart';
import 'package:viex/views/budget_view.dart';

void main() {
  late BudgetController controller;
  setUp(() => controller = BudgetController());
  tearDown(() => controller.dispose());

  Future<void> openBudget(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(home: BudgetView(controller: controller)),
    );
  }

  Future<void> apply(WidgetTester tester, String value) async {
    final input = find.byType(TextFormField);
    await tester.ensureVisible(input);
    await tester.enterText(input, value);
    final button = find.text('Aplicar presupuesto');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  String summary(WidgetTester tester, String key) =>
      tester.widget<Text>(find.byKey(Key(key))).data!;

  testWidgets('identifica los ejemplos sin inventar un presupuesto inicial', (
    tester,
  ) async {
    await openBudget(tester);
    expect(find.text('Demostración local'), findsOneWidget);
    expect(find.textContaining('Sin conexión con Supabase'), findsOneWidget);
    expect(summary(tester, 'budget-total'), r'$55.00 MXN');
    expect(summary(tester, 'budget-current'), 'Sin definir');
    expect(find.byKey(const Key('over-budget-warning')), findsNothing);
    await tester.ensureVisible(find.text('Hiking'));
    expect(find.text('Clase de Barro Local'), findsOneWidget);
    expect(find.text('Cuatrimotos Experience'), findsOneWidget);
    expect(find.text('Hiking'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('advierte sobre el exceso sin bloquear cambios', (tester) async {
    await openBudget(tester);
    await apply(tester, '50,00');
    expect(summary(tester, 'budget-current'), r'$50.00 MXN');
    expect(summary(tester, 'budget-difference'), r'-$5.00 MXN');
    expect(find.byKey(const Key('over-budget-warning')), findsOneWidget);
    expect(
      find.textContaining('Puedes mantener este presupuesto'),
      findsOneWidget,
    );
    expect(controller.activities.length, 3);
    await apply(tester, '60');
    expect(summary(tester, 'budget-current'), r'$60.00 MXN');
    expect(summary(tester, 'budget-difference'), r'$5.00 MXN');
    expect(find.byKey(const Key('over-budget-warning')), findsNothing);
    expect(summary(tester, 'budget-total'), r'$55.00 MXN');
  });

  testWidgets('rechaza entradas inválidas sin perder el presupuesto', (
    tester,
  ) async {
    await openBudget(tester);
    await apply(tester, '60');
    await apply(tester, '-5');
    expect(find.textContaining('Usa un importe no negativo'), findsOneWidget);
    expect(summary(tester, 'budget-current'), r'$60.00 MXN');
    await apply(tester, '');
    expect(find.text('Introduce un presupuesto.'), findsOneWidget);
    expect(controller.budgetCents, 6000);
  });

  testWidgets('acepta cero y no advierte cuando el costo coincide', (
    tester,
  ) async {
    await openBudget(tester);
    await apply(tester, '0');
    expect(summary(tester, 'budget-current'), r'$0.00 MXN');
    expect(find.byKey(const Key('over-budget-warning')), findsOneWidget);
    await apply(tester, '55');
    expect(summary(tester, 'budget-difference'), r'$0.00 MXN');
    expect(find.byKey(const Key('over-budget-warning')), findsNothing);
  });

  testWidgets('desplaza en Android sin indicadores de overscroll', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.android),
        home: BudgetView(controller: controller),
      ),
    );
    final scroll = find.byType(SingleChildScrollView);
    final position = tester
        .state<ScrollableState>(
          find.descendant(of: scroll, matching: find.byType(Scrollable)).first,
        )
        .position;
    expect(position.maxScrollExtent, greaterThan(0));
    expect(find.byType(StretchingOverscrollIndicator), findsNothing);
    expect(find.byType(GlowingOverscrollIndicator), findsNothing);

    await tester.drag(scroll, const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(position.pixels, closeTo(position.maxScrollExtent, 0.1));
    await tester.drag(scroll, const Offset(0, -300));
    await tester.pump();
    expect(find.byType(StretchingOverscrollIndicator), findsNothing);

    await tester.drag(scroll, const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(position.pixels, lessThan(position.maxScrollExtent));
    expect(tester.takeException(), isNull);
  });

  testWidgets('permite desplazarse con teclado en una pantalla pequeña', (
    tester,
  ) async {
    await openBudget(tester);
    tester.view.physicalSize = const Size(320, 640);
    await tester.pump();
    await tester.showKeyboard(find.byType(TextFormField));
    tester.view.viewInsets = const FakeViewPadding(bottom: 250);
    addTearDown(tester.view.resetViewInsets);
    await tester.pump();
    await apply(tester, '50.01');
    expect(controller.budgetCents, 5001);
    await tester.ensureVisible(find.text('Hiking'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
