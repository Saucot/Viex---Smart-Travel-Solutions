import 'package:flutter_test/flutter_test.dart';
import 'package:viex/controllers/budget_controller.dart';
import 'package:viex/models/budget_activity.dart';

void main() {
  group('Validación del presupuesto local', () {
    final validAmounts = <String, int>{
      '0': 0,
      '0,00': 0,
      '100': 10000,
      '100.50': 10050,
      '100,5': 10050,
      ' 12.34 ': 1234,
      '0001.01': 101,
      '0.01': 1,
    };
    for (final entry in validAmounts.entries) {
      test('acepta ${entry.key} sin perder centavos', () {
        expect(BudgetController.validateBudget(entry.key), isNull);
        expect(BudgetController.parseBudgetCents(entry.key), entry.value);
      });
    }

    for (final input in <String?>[
      null,
      '',
      '   ',
      '-1',
      '-0.01',
      'NaN',
      'Infinity',
      '1e2',
      'abc',
      '12.345',
      '1,000',
      '1,000.00',
      '10.',
      '99999999999999999999999999999999',
    ]) {
      test('rechaza el importe inválido $input', () {
        expect(BudgetController.validateBudget(input), isNotNull);
        expect(BudgetController.parseBudgetCents(input), isNull);
      });
    }
  });

  group('Estado y cálculos', () {
    late BudgetController controller;
    setUp(() => controller = BudgetController());
    tearDown(() => controller.dispose());

    test('inicia sin presupuesto y suma los tres costos de demostración', () {
      expect(controller.budgetCents, isNull);
      expect(controller.totalEstimatedCents, 5500);
      expect(controller.differenceCents, isNull);
      expect(controller.isOverBudget, isFalse);
    });

    test('calcula disponible, igualdad y exceso sin bloquear cambios', () {
      expect(controller.updateBudget('60.00'), isTrue);
      expect(controller.differenceCents, 500);
      expect(controller.isOverBudget, isFalse);
      expect(controller.updateBudget('55'), isTrue);
      expect(controller.differenceCents, 0);
      expect(controller.isOverBudget, isFalse);
      expect(controller.updateBudget('50'), isTrue);
      expect(controller.budgetCents, 5000);
      expect(controller.differenceCents, -500);
      expect(controller.isOverBudget, isTrue);
      expect(controller.updateBudget('0'), isTrue);
      expect(controller.differenceCents, -5500);
    });

    test('no reemplaza el presupuesto con una entrada inválida', () {
      controller.updateBudget('100');
      expect(controller.updateBudget('-20'), isFalse);
      expect(controller.budgetCents, 10000);
      expect(controller.differenceCents, 4500);
    });

    test('notifica únicamente cuando cambia un importe válido', () {
      var notifications = 0;
      controller.addListener(() => notifications++);
      controller.updateBudget('60');
      controller.updateBudget('60,00');
      controller.updateBudget('inválido');
      controller.updateBudget('50');
      expect(notifications, 2);
    });

    test('el presupuesto no modifica las actividades', () {
      final before = controller.activities.toList();
      controller.updateBudget('1');
      expect(controller.activities, orderedEquals(before));
      expect(controller.totalEstimatedCents, 5500);
      expect(() => controller.activities.clear(), throwsUnsupportedError);
    });

    test('suma centavos exactamente y copia la lista recibida', () {
      final source = <BudgetActivity>[
        const BudgetActivity(name: 'Ejemplo A', estimatedCostCents: 10),
        const BudgetActivity(name: 'Ejemplo B', estimatedCostCents: 20),
      ];
      final custom = BudgetController(activities: source);
      addTearDown(custom.dispose);
      source.clear();
      custom.updateBudget('0.30');
      expect(custom.totalEstimatedCents, 30);
      expect(custom.differenceCents, 0);
      expect(custom.isOverBudget, isFalse);
    });

    test('una lista vacía tiene costo cero', () {
      final empty = BudgetController(activities: const []);
      addTearDown(empty.dispose);
      empty.updateBudget('0');
      expect(empty.totalEstimatedCents, 0);
      expect(empty.differenceCents, 0);
    });
  });
}
