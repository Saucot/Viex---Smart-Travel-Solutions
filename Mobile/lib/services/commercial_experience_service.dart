import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/commercial_experience.dart';
import '../models/commercial_place.dart';

abstract interface class CommercialExperienceService {
  Future<List<CommercialExperience>> load(
    String token, {
    String? comercioId,
    required bool Function() isCurrent,
  });
}

class SupabaseCommercialExperienceService
    implements CommercialExperienceService {
  const SupabaseCommercialExperienceService(this._client);

  final SupabaseClient _client;

  static const rpcName = 'catalogo_experiencias_elegibles';
  static const pageSize = 100;
  static const _requestTimeout = Duration(seconds: 15);

  @override
  Future<List<CommercialExperience>> load(
    String token, {
    String? comercioId,
    required bool Function() isCurrent,
  }) async {
    if (comercioId != null && !CommercialPlace.isValidUuid(comercioId)) {
      return const [];
    }

    final experiences = <String, CommercialExperience>{};
    final seenCursors = <String>{};
    String? afterId;

    while (isCurrent()) {
      final response = await _client
          .rpc(
            rpcName,
            params: <String, dynamic>{
              'p_comercio_id': comercioId,
              'p_limit': pageSize,
              'p_after_id': afterId,
            },
          )
          .setHeader('Authorization', 'Bearer $token')
          .timeout(_requestTimeout);
      if (!isCurrent()) return const [];
      if (response is! List) {
        throw const FormatException(
          'Respuesta inesperada del catálogo de experiencias.',
        );
      }

      String? pageLastId;
      for (final entry in response) {
        if (entry is! Map) continue;
        final rawId = entry['id'];
        if (CommercialPlace.isValidUuid(rawId)) {
          pageLastId = rawId as String;
        }
        final experience = CommercialExperience.fromRow(entry);
        if (experience == null) continue;
        if (comercioId != null && experience.comercioId != comercioId) continue;
        experiences[experience.id] = experience;
      }

      if (response.length < pageSize) break;
      if (pageLastId == null || !seenCursors.add(pageLastId)) break;
      afterId = pageLastId;
    }

    if (!isCurrent()) return const [];
    final result = experiences.values.toList()
      ..sort((a, b) {
        final title = commercialSearchKey(
          a.title,
        ).compareTo(commercialSearchKey(b.title));
        return title == 0 ? a.id.compareTo(b.id) : title;
      });
    return List.unmodifiable(result);
  }
}
