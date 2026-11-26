import 'package:flutter_test/flutter_test.dart';
import 'package:viex/controllers/budget_controller.dart';
import 'package:viex/models/itinerary_draft.dart';

void main() {
  ItineraryDraft build({
    String name = ' Viaje ',
    String destination = ' Torreón, Coahuila ',
    int budget = 1,
    DateTime? start,
    DateTime? end,
  }) => ItineraryDraft(
    name: name,
    destination: destination,
    budgetCents: budget,
    start: start ?? DateTime(2026, 11, 30),
    end: end ?? DateTime(2026, 11, 30),
    interests: const ['Cultura', ' Cultura '],
  );

  test('viaje de un día preserva fechas civiles, acentos y preferencias', () {
    final draft = build(start: DateTime.utc(2026, 11, 30, 23));
    expect(draft.name, 'Viaje');
    expect(draft.destination, 'Torreón, Coahuila');
    expect(ItineraryDraft.calendarDate(draft.start), '2026-11-30');
    expect(ItineraryDraft.calendarDate(draft.end), '2026-11-30');
    expect(draft.preferences, {
      'intereses': ['Cultura'],
    });
    expect(draft.budget, 0.01);
  });

  test('rechaza nombre o destino vacío o mayor de 150 caracteres', () {
    for (final input in ['   ', 'ñ' * 151]) {
      expect(() => build(name: input), throwsFormatException);
      expect(() => build(destination: input), throwsFormatException);
    }
  });

  test('rechaza fechas invertidas y años fuera de formato', () {
    expect(() => build(end: DateTime(2026, 11, 29)), throwsFormatException);
    expect(() => build(end: DateTime(10000)), throwsFormatException);
  });

  test('valida presupuesto decimal y respeta el tamaño de numeric(10,2)', () {
    expect(
      BudgetController.parseBudgetCents(
        '99'
        '999'
        '999,99',
      ),
      9999999999,
    );
    expect(BudgetController.parseBudgetCents('350.50'), 35050);
    expect(BudgetController.parseBudgetCents('350,50'), 35050);
    expect(build(budget: 9999999999).budget, 99999999.99);
    expect(build(budget: 0).budget, 0);
    expect(() => build(budget: 10000000000), throwsFormatException);
    expect(() => build(budget: -1), throwsFormatException);
    for (final input in ['NaN', 'Infinity', '-1', '1,234', '12.345']) {
      expect(BudgetController.parseBudgetCents(input), isNull);
    }
  });
}
