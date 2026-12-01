import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:viex/controllers/auth_controller.dart';
import 'package:viex/controllers/budget_controller.dart';
import 'package:viex/controllers/commercial_catalog_controller.dart';
import 'package:viex/controllers/commercial_experience_controller.dart';
import 'package:viex/controllers/itinerary_controller.dart';
import 'package:viex/controllers/itinerary_map_controller.dart';
import 'package:viex/models/commercial_experience.dart';
import 'package:viex/models/commercial_place.dart';
import 'package:viex/models/user_itinerary.dart';
import 'package:viex/services/budget_optimizer_service.dart';
import 'package:viex/services/commercial_catalog_service.dart';
import 'package:viex/services/commercial_experience_service.dart';

import 'auth_fixture.dart';
import 'budget_simulation_fixture.dart';
import 'device_location_fixture.dart';
import 'itinerary_fixture.dart';

const c68CommerceId = 'd3e00000-0000-4000-8000-000000000006';
const c68ExperienceId = '18a84863-cdbd-47af-9846-a70442f28402';
const c68Latitude = 25.57381;
const c68Longitude = -103.49423;

/// JSON real confirmado por la consulta remota C68.
Map<String, dynamic> c68GeneratedJson() => <String, dynamic>{
  'dias': <Map<String, dynamic>>[
    <String, dynamic>{
      'dia': 1,
      'actividades': <Map<String, dynamic>>[
        <String, dynamic>{
          'nombre': 'Galería creativa',
          'categoria': 'Cultura',
          'ubicacion': <String, dynamic>{
            'latitud': 25.57381,
            'longitud': -103.49423,
            'direccion':
                'Referencia: Boulevard Forjadores, S/N, Brittingham, 35030, Gómez Palacio, Durango, México',
            'municipio': 'Gómez Palacio',
            'nombre_lugar': 'Taller Luz del Desierto',
          },
          'comercio_id': c68CommerceId,
          'descripcion':
              '[DEMO VIEX] Recorrido por una exposición artística demostrativa.',
          'actividad_id': 'dia-1-actividad-1',
          'costo_estimado': 0,
          'experiencia_id': c68ExperienceId,
        },
      ],
    },
  ],
  'destino': 'Comarca Lagunera',
  'presupuesto_maximo': 0,
  'costo_total_estimado': 0,
};

Map<String, dynamic> c68ItineraryRowFixture({
  String id = ownItineraryId,
  String owner = testProfileId,
  String name = 'Ruta cultural C68',
}) =>
    itineraryFixture(id: id, owner: owner, name: name)
      ..['destino'] = 'Comarca Lagunera'
      ..['presupuesto'] = 0
      ..['itinerario_generado'] = c68GeneratedJson();

CommercialPlace c68CommercialPlace({
  String id = c68CommerceId,
  String name = 'Taller Luz del Desierto',
  String? category = 'Cultura',
  double? latitude = c68Latitude,
  double? longitude = c68Longitude,
  bool registered = true,
  bool ambiguous = false,
}) => CommercialPlace.fromRows(
  {
    'id': id,
    'nombre': name,
    'categoria': category,
    'descripcion': 'Espacio artístico demostrativo.',
    'activo': true,
    if (!registered && !ambiguous) 'latitud': latitude,
    if (!registered && !ambiguous) 'longitud': longitude,
  },
  [
    if (registered && latitude != null && longitude != null)
      {
        'id': 'a3e00000-0000-4000-8000-000000000001',
        'comercio_id': id,
        'latitud': latitude,
        'longitud': longitude,
        'ubicacion_confirmada': true,
        'calle': 'Boulevard Forjadores',
        'numero_exterior': 'S/N',
        'colonia': 'Brittingham',
        'municipio': 'Gómez Palacio',
        'estado': 'Durango',
        'codigo_postal': '35030',
      },
    if (ambiguous) ...[
      {
        'id': 'a3e00000-0000-4000-8000-000000000001',
        'comercio_id': id,
        'latitud': c68Latitude,
        'longitud': c68Longitude,
        'ubicacion_confirmada': true,
        'municipio': 'Gómez Palacio',
      },
      {
        'id': 'a3e00000-0000-4000-8000-000000000002',
        'comercio_id': id,
        'latitud': c68Latitude + 0.01,
        'longitud': c68Longitude - 0.01,
        'ubicacion_confirmada': true,
        'municipio': 'Gómez Palacio',
      },
    ],
  ],
)!;

CommercialExperience c68CommercialExperience({
  String id = c68ExperienceId,
  String comercioId = c68CommerceId,
  String title = 'Galería creativa',
}) => CommercialExperience.fromRow({
  'id': id,
  'comercio_id': comercioId,
  'titulo': title,
  'descripcion':
      '[DEMO VIEX] Recorrido por una exposición artística demostrativa.',
  'costo_estimado': 0,
})!;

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

Map<String, dynamic> mapSimulationWithSubstitutions(
  UserItinerary source, {
  num suggestedCost = 0,
  String commerceId = c68CommerceId,
  String experienceId = c68ExperienceId,
  String suggestedName = 'Galería creativa',
  String? placeName = 'Taller Luz del Desierto',
  String? address =
      'Referencia: Boulevard Forjadores, S/N, Brittingham, 35030, Gómez Palacio, Durango, México',
  String? municipality = 'Gómez Palacio',
  double? latitude = c68Latitude,
  double? longitude = c68Longitude,
}) {
  final base = mapSimulation(source);
  final removed = (base['actividades_retiradas'] as List).cast<Map<String, dynamic>>();
  if (removed.isEmpty) return base;
  final target = removed.last;
  final original = (base['costo_original'] as num).toDouble();
  final adjusted = (base['costo_ajustado'] as num).toDouble() + suggestedCost;
  return {
    ...base,
    'costo_ajustado': adjusted,
    'ahorro': original - adjusted,
    'actividades_sugeridas': [
      suggestedActivityFixture(
        activityId: 'sugerencia-${target['actividad_id']}',
        replacesActivityId: target['actividad_id'] as String,
        experienceId: experienceId,
        commerceId: commerceId,
        name: suggestedName,
        estimatedCost: suggestedCost,
        day: 1,
        latitude: latitude,
        longitude: longitude,
        municipality: municipality,
        address: address,
        placeName: placeName,
      ),
    ],
  };
}

class MapTestRig {
  MapTestRig({
    Map<String, dynamic>? json,
    bool approveFixtures = false,
    CommercialCatalogService? catalogService,
    CommercialExperienceService? experienceService,
  }) {
    source = UserItinerary.fromJson(json ?? mapItineraryFixture());
    authService = FakeAuthService();
    auth = AuthController(authService);
    catalog = catalogService == null
        ? null
        : CommercialCatalogController(auth, catalogService);
    experiences = experienceService == null
        ? null
        : CommercialExperienceController(
            auth,
            experienceService,
            catalog: catalog,
          );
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
      catalog: catalog,
      experiences: experiences,
    );
  }
  late UserItinerary source;
  late final FakeAuthService authService;
  late final AuthController auth;
  late final CommercialCatalogController? catalog;
  late final CommercialExperienceController? experiences;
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
    experiences?.dispose();
    catalog?.dispose();
    optimizer.close();
    mock.close();
    auth.dispose();
    await authService.close();
  }
}
