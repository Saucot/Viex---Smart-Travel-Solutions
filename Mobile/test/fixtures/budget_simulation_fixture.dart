// Respuesta sintética basada en Backend (Fase 08.2); no procede de Supabase.
const testItineraryId = '11111111-1111-4111-8111-111111111111';
const testSuggestedCommerceId = 'd3e00000-0000-4000-8000-000000000006';
const testSuggestedExperienceId = '18a84863-cdbd-47af-9846-a70442f28402';

Map<String, dynamic> simulationFixture({num budget = 100}) => {
  'itinerario_id': testItineraryId,
  'simulacion': true,
  'presupuesto_maximo': budget,
  'costo_original': 130,
  'costo_ajustado': 80,
  'ahorro': 50,
  'dentro_del_presupuesto': budget >= 80,
  'transporte_incluido': false,
  'actividades_conservadas': [
    <String, dynamic>{
      'actividad_id': 'dia-1-actividad-1',
      'nombre': 'Actividad protegida de ejemplo',
      'costo_estimado': 80,
      'protegida': true,
    },
  ],
  'actividades_retiradas': [
    <String, dynamic>{
      'actividad_id': 'dia-1-actividad-2',
      'nombre': 'Actividad opcional de ejemplo',
      'costo_estimado': 50,
      'protegida': false,
      'motivo': 'Actividad opcional retirada para respetar el presupuesto',
    },
  ],
  'actividades_sugeridas': <Object?>[],
  'advertencias': <String>[
    if (budget < 80) 'El presupuesto no alcanza para conservar todas las actividades protegidas.',
  ],
  'mensaje': 'Simulación generada; el itinerario original no fue modificado',
};

Map<String, dynamic> suggestedActivityFixture({
  String activityId = 'sugerencia-1',
  String replacesActivityId = 'dia-1-actividad-2',
  String experienceId = testSuggestedExperienceId,
  String commerceId = testSuggestedCommerceId,
  String name = 'Galería creativa',
  String? description = '[DEMO VIEX] Experiencia comercial económica.',
  String? category = 'Cultura',
  num estimatedCost = 20,
  bool protected = false,
  int day = 1,
  double? latitude = 25.57381,
  double? longitude = -103.49423,
  String? municipality = 'Gómez Palacio',
  String? address = 'Boulevard Forjadores S/N, Brittingham, Gómez Palacio',
  String? placeName = 'Taller Luz del Desierto',
}) => {
  'actividad_id': activityId,
  'reemplaza_actividad_id': replacesActivityId,
  'experiencia_id': experienceId,
  'comercio_id': commerceId,
  'nombre': name,
  'descripcion': description,
  'categoria': category,
  'costo_estimado': estimatedCost,
  'protegida': protected,
  'dia': day,
  'ubicacion': <String, dynamic>{
    'latitud': latitude,
    'longitud': longitude,
    'municipio': municipality,
    'direccion': address,
    'nombre_lugar': placeName,
  },
};

Map<String, dynamic> simulationWithSubstitutionsFixture({
  num budget = 100,
  num suggestedCost = 20,
  String itineraryId = testItineraryId,
}) {
  final adjusted = 80 + suggestedCost;
  final savings = 130 - adjusted;
  return {
    'itinerario_id': itineraryId,
    'simulacion': true,
    'presupuesto_maximo': budget,
    'costo_original': 130,
    'costo_ajustado': adjusted,
    'ahorro': savings,
    'dentro_del_presupuesto': budget >= adjusted,
    'transporte_incluido': false,
    'actividades_conservadas': [
      <String, dynamic>{
        'actividad_id': 'dia-1-actividad-1',
        'nombre': 'Actividad protegida de ejemplo',
        'costo_estimado': 80,
        'protegida': true,
      },
    ],
    'actividades_retiradas': [
      <String, dynamic>{
        'actividad_id': 'dia-1-actividad-2',
        'nombre': 'Actividad opcional de ejemplo',
        'costo_estimado': 50,
        'protegida': false,
        'motivo': 'Sustituida por una experiencia comercial más económica',
      },
    ],
    'actividades_sugeridas': [
      suggestedActivityFixture(estimatedCost: suggestedCost),
    ],
    'advertencias': <String>[
      if (budget < adjusted)
        'El presupuesto no alcanza aun aplicando alternativas.',
    ],
    'mensaje':
        'Simulación con alternativas comerciales generada; el itinerario original no fue modificado',
  };
}
