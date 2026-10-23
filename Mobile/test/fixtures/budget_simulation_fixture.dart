// Respuesta sintética basada en Backend 4e1f6bf; no procede de Supabase.
const testItineraryId = '11111111-1111-4111-8111-111111111111';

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
