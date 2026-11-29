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

  static const rpcName = 'catalogo_comercios_elegibles';
  static const pageSize = 100;
  static const _requestTimeout = Duration(seconds: 15);

  @override
  Future<List<CommercialPlace>> load(
    String token, {
    required bool Function() isCurrent,
  }) async {
    final places = <String, CommercialPlace>{};
    final seenCursors = <String>{};
    String? afterId;

    while (isCurrent()) {
      final response = await _client
          .rpc(
            rpcName,
            params: <String, dynamic>{
              'p_limit': pageSize,
              'p_after_id': afterId,
            },
          )
          .setHeader('Authorization', 'Bearer $token')
          .timeout(_requestTimeout);
      if (!isCurrent()) return const [];
      if (response is! List) {
        throw const FormatException(
          'Respuesta inesperada del catálogo comercial.',
        );
      }

      String? pageLastId;
      for (final entry in response) {
        if (entry is! Map) continue;
        final rawId = entry['id'];
        if (CommercialPlace.isValidUuid(rawId)) {
          pageLastId = rawId as String;
        }
        final rawAddresses = entry['domicilios'];
        final addresses = rawAddresses is List
            ? rawAddresses.whereType<Map>()
            : const <Map>[];
        final place = CommercialPlace.fromRows(entry, addresses);
        if (place != null) places[place.id] = place;
      }

      if (response.length < pageSize) break;
      if (pageLastId == null || !seenCursors.add(pageLastId)) break;
      afterId = pageLastId;
    }

    if (!isCurrent()) return const [];
    final result = places.values.toList()
      ..sort((a, b) {
        final name = commercialSearchKey(
          a.name,
        ).compareTo(commercialSearchKey(b.name));
        return name == 0 ? a.id.compareTo(b.id) : name;
      });
    return List.unmodifiable(result);
  }
}
