import 'package:flutter_test/flutter_test.dart';
import 'package:viex/controllers/budget_controller.dart';
import 'package:viex/models/device_location.dart';
import 'package:viex/models/itinerary_draft.dart';

void main() {
  ItineraryDraft build({
    String name = ' Viaje ',
    String destination = ItineraryDraft.fixedDestination,
    int budget = 1,
    int radiusKm = ItineraryDraft.defaultExplorationRadiusKm,
    DateTime? start,
    DateTime? end,
  }) => ItineraryDraft(
    name: name,
    destination: destination,
    budgetCents: budget,
    radiusKm: radiusKm,
    start: start ?? DateTime(2026, 11, 30),
    end: end ?? DateTime(2026, 11, 30),
    interests: const ['Cultura', ' Cultura '],
  );

  test(
    'viaje de un día fija Comarca Lagunera, radio predeterminado 5 km y fechas civiles',
    () {
      final draft = build(start: DateTime.utc(2026, 11, 30, 23));
      expect(draft.name, 'Viaje');
      expect(draft.destination, 'Comarca Lagunera');
      expect(draft.radiusKm, 5);
      expect(ItineraryDraft.calendarDate(draft.start), '2026-11-30');
      expect(ItineraryDraft.calendarDate(draft.end), '2026-11-30');
      expect(draft.preferences, {
        'intereses': ['Cultura'],
      });
      expect(draft.budget, 0.01);
    },
  );

  test('acepta únicamente el destino fijo Comarca Lagunera', () {
    expect(build(destination: ' Comarca Lagunera ').destination, 'Comarca Lagunera');
    for (final invalid in [
      '   ',
      'Torreón, Coahuila',
      'Monterrey',
      'comarca lagunera',
      'ñ' * 151,
    ]) {
      expect(() => build(destination: invalid), throwsFormatException);
    }
  });

  test('rechaza nombre vacío o mayor de 150 caracteres', () {
    for (final input in ['   ', 'ñ' * 151]) {
      expect(() => build(name: input), throwsFormatException);
    }
  });

  test('acepta solo radios de exploración permitidos y calcula ampliaciones', () {
    for (final radius in [2, 5, 10, 20]) {
      expect(build(radiusKm: radius).radiusKm, radius);
    }
    for (final invalid in [-5, 0, 1, 3, 7, 15, 25, 100]) {
      expect(() => build(radiusKm: invalid), throwsFormatException);
    }
    expect(ItineraryDraft.largerRadiiKm(2), [5, 10, 20]);
    expect(ItineraryDraft.largerRadiiKm(5), [10, 20]);
    expect(ItineraryDraft.largerRadiiKm(10), [20]);
    expect(ItineraryDraft.largerRadiiKm(20), isEmpty);
  });

  test('rechaza fechas invertidas y años fuera de formato', () {
    expect(() => build(end: DateTime(2026, 11, 29)), throwsFormatException);
    expect(() => build(end: DateTime(10000)), throwsFormatException);
  });

  test('localToday usa la fecha civil local y validDateRange exige inicio >= hoy local', () {
    // 2026-12-01 23:30 en un huso local puede equivaler a 2026-12-02 en UTC,
    // pero localToday(local) debe conservar el día civil local.
    final localNight = DateTime(2026, 12, 1, 23, 30);
    final today = ItineraryDraft.localToday(localNight);
    expect(today, DateTime(2026, 12, 1));
    expect(today.isUtc, isFalse);

    // Si llega un DateTime UTC, toLocal() lo convierte a la zona del dispositivo.
    final fromUtc = ItineraryDraft.localToday(localNight.toUtc());
    expect(fromUtc, DateTime(localNight.year, localNight.month, localNight.day));

    expect(
      ItineraryDraft.validDateRange(
        DateTime(2026, 11, 30),
        DateTime(2026, 12, 2),
        minStartDate: today,
      ),
      isFalse,
    );
    expect(
      ItineraryDraft.validDateRange(
        DateTime(2026, 12, 1),
        DateTime(2026, 12, 1),
        minStartDate: today,
      ),
      isTrue,
    );
    expect(
      ItineraryDraft.validDateRange(
        DateTime(2026, 12, 2),
        DateTime(2026, 12, 1),
        minStartDate: today,
      ),
      isFalse,
    );
    expect(
      ItineraryDraft.validDateRange(
        DateTime(2026, 12, 1),
        DateTime(2026, 12, 4),
        minStartDate: today,
      ),
      isTrue,
    );
    expect(
      () => ItineraryDraft(
        name: 'Viaje pasado',
        start: DateTime(2026, 11, 30),
        end: DateTime(2026, 12, 1),
        budgetCents: 1000,
        interests: const ['Cultura'],
        minStartDate: today,
      ),
      throwsFormatException,
    );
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

  test(
    'ItineraryGenerationOrigin construye contrato JSON válido y oculta coordenadas en toString',
    () {
      final origin = ItineraryGenerationOrigin(
        latitude: 25.54,
        longitude: -103.41,
        radiusKm: 10,
      );
      expect(origin.toRequestBody('uuid-1'), {
        'itinerario_id': 'uuid-1',
        'origen': {'latitud': 25.54, 'longitud': -103.41},
        'radio_km': 10,
      });
      expect(origin.toString(), isNot(contains('25.54')));
      expect(origin.toString(), isNot(contains('-103.41')));
      expect(
        () => ItineraryGenerationOrigin(
          latitude: 91,
          longitude: -103,
          radiusKm: 5,
        ),
        throwsFormatException,
      );
      expect(
        () => ItineraryGenerationOrigin(
          latitude: 25,
          longitude: -181,
          radiusKm: 5,
        ),
        throwsFormatException,
      );
      expect(
        () => ItineraryGenerationOrigin(
          latitude: double.nan,
          longitude: -103,
          radiusKm: 5,
        ),
        throwsFormatException,
      );
      expect(
        () => ItineraryGenerationOrigin(
          latitude: 25,
          longitude: -103,
          radiusKm: 7,
        ),
        throwsFormatException,
      );
    },
  );

  test(
    'validateItineraryOriginReading detecta lectura fresca, obsoleta, futura y precisión insuficiente',
    () {
      final now = DateTime.utc(2026, 11, 30, 12, 0, 0);
      DeviceLocation reading({
        required DateTime timestamp,
        double? accuracy = 40,
        DeviceLocationAccuracy status = DeviceLocationAccuracy.precise,
      }) => DeviceLocation(
        latitude: 25.5,
        longitude: -103.4,
        horizontalAccuracy: accuracy,
        timestamp: timestamp,
        accuracyStatus: status,
      );

      expect(
        validateItineraryOriginReading(
          reading(timestamp: now.subtract(const Duration(seconds: 30))),
          now,
        ),
        isNull,
      );
      expect(
        validateItineraryOriginReading(
          reading(
            timestamp: now.subtract(const Duration(seconds: 10)),
            accuracy: itineraryOriginMaxHorizontalAccuracyMeters,
            status: DeviceLocationAccuracy.approximate,
          ),
          now,
        ),
        isNull,
      );
      expect(
        validateItineraryOriginReading(
          reading(timestamp: now.subtract(itineraryOriginMaxAge)),
          now,
        ),
        ItineraryOriginIssue.staleReading,
      );
      expect(
        validateItineraryOriginReading(
          reading(timestamp: now.add(const Duration(seconds: 1))),
          now,
        ),
        ItineraryOriginIssue.invalidReading,
      );
      expect(
        validateItineraryOriginReading(
          reading(timestamp: now, accuracy: null),
          now,
        ),
        ItineraryOriginIssue.insufficientAccuracy,
      );
      expect(
        validateItineraryOriginReading(
          reading(
            timestamp: now,
            accuracy: itineraryOriginMaxHorizontalAccuracyMeters + 0.1,
          ),
          now,
        ),
        ItineraryOriginIssue.insufficientAccuracy,
      );
    },
  );
}
