import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/commercial_place.dart';

abstract interface class CommercialCatalogService {
  Future<List<CommercialPlace>> load(
    String token, {
    required bool Function() isCurrent,
  });
}

class SupabaseCommercialCatalogService implements CommercialCatalogService {
  const SupabaseCommercialCatalogService(this._client);
  final SupabaseClient _client;
  static const _pageSize = 100;
  // El texto libre direccion puede incluir el número interior copiado por B2B.
  static const commercialColumns =
      'id,nombre,categoria,descripcion,latitud,longitud,activo';
  static const addressColumns =
      'id,comercio_id,codigo_postal,colonia,municipio,estado,calle,numero_exterior,latitud,longitud,ubicacion_confirmada';

  @override
  Future<List<CommercialPlace>> load(
    String token, {
    required bool Function() isCurrent,
  }) async {
    final places = <String, CommercialPlace>{};
    for (var offset = 0; isCurrent(); offset += _pageSize) {
      final rows = await _client
          .from('comercios')
          .select(commercialColumns)
          .eq('activo', true)
          .order('id')
          .range(offset, offset + _pageSize - 1)
          .setHeader('Authorization', 'Bearer $token')
          .timeout(const Duration(seconds: 15));
      if (!isCurrent()) return const [];
      final ids = rows
          .map((row) => CommercialPlace.fromRows(row, const [])?.id)
          .whereType<String>()
          .toList();
      final addresses = <String, List<Map>>{};
      for (var start = 0; ids.isNotEmpty && isCurrent(); start += _pageSize) {
        final entries = await _client
            .from('domicilios')
            .select(addressColumns)
            .inFilter('comercio_id', ids)
            .eq('ubicacion_confirmada', true)
            .order('id')
            .range(start, start + _pageSize - 1)
            .setHeader('Authorization', 'Bearer $token')
            .timeout(const Duration(seconds: 15));
        if (!isCurrent()) return const [];
        for (final row in entries) {
          final id = row['comercio_id'];
          if (id is String) addresses.putIfAbsent(id, () => []).add(row);
        }
        if (entries.length < _pageSize) break;
      }
      if (!isCurrent()) return const [];
      for (final row in rows) {
        final place = CommercialPlace.fromRows(
          row,
          addresses[row['id']] ?? const [],
        );
        if (place != null) places[place.id] = place;
      }
      if (rows.length < _pageSize) break;
    }
    if (!isCurrent()) return const [];
    final result = places.values.toList()
      ..sort((a, b) {
        final name = commercialSearchKey(a.name)
            .compareTo(commercialSearchKey(b.name));
        return name == 0 ? a.id.compareTo(b.id) : name;
      });
    return List.unmodifiable(result);
  }
}
