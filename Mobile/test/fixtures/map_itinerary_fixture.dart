import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:viex/controllers/auth_controller.dart';
import 'package:viex/controllers/budget_controller.dart';
import 'package:viex/controllers/itinerary_controller.dart';
import 'package:viex/controllers/itinerary_map_controller.dart';
import 'package:viex/models/user_itinerary.dart';
import 'package:viex/services/budget_optimizer_service.dart';

import 'auth_fixture.dart';
import 'device_location_fixture.dart';
import 'itinerary_fixture.dart';

// Datos íntegramente sintéticos. Ningún lugar/posición representa un comercio.
Map<String, dynamic> mapItineraryFixture({
  int count = 7,
  bool coordinates = false,
  bool explicitIds = false,
  String id = ownItineraryId,
}) =>
    itineraryFixture(id: id, name: 'Itinerario sintético de mapa')
      ..['itinerario_generado'] = {
        'dias': [
          {
            'dia': 1,
            'actividades': List.generate(
              count,
              (index) => <String, dynamic>{
                if (explicitIds) 'actividad_id': 'fixture-${index + 1}',
                'nombre': 'Actividad sintética ${index + 1}',
                'costo_estimado': 10 + index,
                'protegida': index == 0,
                'ubicacion': <String, dynamic>{
                  'nombre_lugar': 'Lugar sintético ${index + 1}',
                  'direccion': 'Referencia sintética ${index + 1}',
                  if (coordinates) 'latitud': 25.0 + index / 100,
                  if (coordinates) 'longitud': -103.0 - index / 100,
                },
              },
            ),
          },
        ],
      };

List<Map<String, dynamic>> rawMapActivities(Map<String, dynamic> json) =>
    ((json['itinerario_generado'] as Map)['dias'] as List).first['actividades']
        as List<Map<String, dynamic>>;

Map<String, dynamic> mapSimulation(UserItinerary source) {
  Map<String, dynamic> activity(int index) {
    final item = source.originalActivities[index];
    return {
      'actividad_id': item.id,
      'nombre': item.name,
      'costo_estimado': item.cost,
      'protegida': item.protected,
    };
  }

  final count = source.originalActivities.length;
  final original = source.originalActivities.fold<double>(
    0,
    (sum, item) => sum + item.cost!,
  );
  final removedCost = count > 1 ? source.originalActivities.last.cost! : 0.0;
  return {
    'itinerario_id': source.id,
    'simulacion': true,
    'presupuesto_maximo': 500,
    'costo_original': original,
    'costo_ajustado': original - removedCost,
    'ahorro': removedCost,
    'dentro_del_presupuesto': true,
    'transporte_incluido': false,
    'actividades_conservadas': [
      for (var i = 0; i < (count > 1 ? count - 1 : count); i++) activity(i),
    ],
    'actividades_retiradas': [
      if (count > 1) {...activity(count - 1), 'motivo': 'Retirada sintética'},
    ],
    'actividades_sugeridas': <Object?>[],
    'advertencias': <String>[],
    'mensaje': 'Simulación sintética no guardada',
  };
}

class MapTestRig {
  MapTestRig({Map<String, dynamic>? json, bool approveFixtures = false}) {
    source = UserItinerary.fromJson(json ?? mapItineraryFixture());
    authService = FakeAuthService();
    auth = AuthController(authService);
    mock = MockClient((_) async {
      final result =
          await (respond?.call() ?? Future.value(mapSimulation(source)));
      return http.Response(
        jsonEncode(result),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    optimizer = BudgetOptimizerService(client: mock);
    budget = BudgetController(
      optimizerService: optimizer,
      accessTokenProvider: () => auth.validAccessToken(),
    );
    service = FakeItineraryService()..fetch = () async => [source];
    locationService = FakeDeviceLocationService();
    itineraries = ItineraryController(
      authController: auth,
      budgetController: budget,
      itineraryService: service,
      locationService: locationService,
      clock: () => DateTime.utc(2026, 10, 28, 12, 0, 10),
    );
    map = ItineraryMapController(
      itineraries: itineraries,
      budget: budget,
      approveCoordinates: approveFixtures ? (_, _) => true : null,
    );
  }
  late UserItinerary source;
  late final FakeAuthService authService;
  late final AuthController auth;
  late final MockClient mock;
  late final BudgetOptimizerService optimizer;
  late final BudgetController budget;
  late final FakeItineraryService service;
  late final FakeDeviceLocationService locationService;
  late final ItineraryController itineraries;
  late final ItineraryMapController map;
  Future<Map<String, dynamic>> Function()? respond;

  Future<void> prepare() async {
    await auth.signIn(
      email: 'test@example.invalid',
      password: 'test-only-password',
    );
    await itineraries.load();
    itineraries.selectItinerary(source.id);
    budget.updateBudget('500');
  }

  Future<void> dispose() async {
    map.dispose();
    itineraries.dispose();
    budget.dispose();
    optimizer.close();
    mock.close();
    auth.dispose();
    await authService.close();
  }
}
