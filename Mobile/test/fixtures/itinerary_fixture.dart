import 'package:viex/models/user_itinerary.dart';
import 'package:viex/services/itinerary_service.dart';

import 'auth_fixture.dart';

const ownItineraryId = '44444444-4444-4444-8444-444444444444';
const secondItineraryId = '55555555-5555-4555-8555-555555555555';
const otherProfileId = '66666666-6666-4666-8666-666666666666';

Map<String, dynamic> itineraryFixture({
  String id = ownItineraryId,
  String owner = testProfileId,
  String name = 'Viaje de prueba',
  bool generated = true,
}) => {
  'id': id,
  'usuario_id': owner,
  'nombre': name,
  'destino': 'Destino de prueba',
  'presupuesto': 100.50,
  'estado': 'generado',
  'generado_at': '2026-10-23T12:00:00+00:00',
  'itinerario_generado': generated
      ? {
          'dias': [
            <String, dynamic>{
              'dia': 1,
              'actividades': [
                <String, dynamic>{
                  'nombre': 'Actividad de prueba',
                  'costo_estimado': 0,
                  'protegida': true,
                },
              ],
            },
          ],
        }
      : null,
};

class FakeItineraryService implements ItineraryService {
  int calls = 0;
  Future<List<UserItinerary>> Function()? fetch;
  @override
  Future<List<UserItinerary>> listOwnItineraries() async {
    calls++;
    return fetch == null ? [] : fetch!();
  }
}
