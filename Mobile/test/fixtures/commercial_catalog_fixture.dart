import 'package:viex/models/commercial_place.dart';
import 'package:viex/services/commercial_catalog_service.dart';

String commercialId(int n) =>
    '00000000-0000-4000-8000-${n.toString().padLeft(12, '0')}';

Map<String, Object?> commercialRow(
  int n, {
  String name = 'Café de prueba',
  String? category = 'Cafetería',
  double? latitude = 25,
  double? longitude = -103,
  List<Map<String, Object?>>? domicilios,
}) => {
  'id': commercialId(n),
  'nombre': name,
  'categoria': category,
  'latitud': latitude,
  'longitud': longitude,
  'activo': true,
  'domicilios': ?domicilios,
};

Map<String, Object?> commercialAddress(
  int n, {
  int id = 999,
  double latitude = 26,
  double longitude = -104,
}) => {
  'id': commercialId(id),
  'comercio_id': commercialId(n),
  'latitud': latitude,
  'longitud': longitude,
  'ubicacion_confirmada': true,
  'calle': 'Calle de prueba',
  'numero_exterior': '12',
  'numero_interior': 'Privado',
  'municipio': 'Torreón',
};

class FakeCommercialCatalog implements CommercialCatalogService {
  FakeCommercialCatalog(this.places);
  List<CommercialPlace> places;
  int requests = 0;
  final tokens = <String>[];
  Future<List<CommercialPlace>> Function()? handler;
  Future<List<CommercialPlace>> Function(String token)? tokenHandler;

  @override
  Future<List<CommercialPlace>> load(
    String token, {
    required bool Function() isCurrent,
  }) async {
    requests++;
    tokens.add(token);
    if (tokenHandler != null) return tokenHandler!(token);
    return handler == null ? places : handler!();
  }
}
