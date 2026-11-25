import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/user_itinerary.dart';
import 'supabase_auth_service.dart';

enum ItineraryFailure {
  unavailable,
  session,
  profileMissing,
  network,
  invalidResponse,
  query,
}

class ItineraryServiceException implements Exception {
  const ItineraryServiceException(this.kind);
  final ItineraryFailure kind;

  String get message => switch (kind) {
    ItineraryFailure.unavailable =>
      'La consulta de itinerarios no está disponible en este momento.',
    ItineraryFailure.session => 'Inicia sesión para consultar tus itinerarios.',
    ItineraryFailure.profileMissing =>
      'No hay un perfil propio disponible para consultar itinerarios.',
    ItineraryFailure.network => 'No se pudieron cargar tus itinerarios. Revisa tu conexión e inténtalo de nuevo.',
    ItineraryFailure.invalidResponse =>
      'No se pudo interpretar la lista de itinerarios de forma segura.',
    ItineraryFailure.query =>
      'No se pudieron consultar tus itinerarios. Inténtalo de nuevo.',
  };

  @override
  String toString() => 'ItineraryServiceException(${kind.name}): $message';
}

abstract interface class ItineraryService {
  Future<List<UserItinerary>> listOwnItineraries();
}

class UnavailableItineraryService implements ItineraryService {
  const UnavailableItineraryService();

  @override
  Future<List<UserItinerary>> listOwnItineraries() async {
    throw const ItineraryServiceException(ItineraryFailure.unavailable);
  }
}

/// Usa el mismo cliente y AuthService de 3A: nunca service_role ni tokens estáticos.
class SupabaseItineraryService implements ItineraryService {
  SupabaseItineraryService({
    required SupabaseClient supabaseClient,
    required AuthService authService,
  }) : _client = supabaseClient,
       _auth = authService;

  final SupabaseClient _client;
  final AuthService _auth;
  static const columns =
      'id,usuario_id,nombre,destino,presupuesto,estado,generado_at,itinerario_generado,fecha_inicio,fecha_fin';

  @override
  Future<List<UserItinerary>> listOwnItineraries() async {
    final userId = _auth.currentUser?.id;
    try {
      void checkSession() {
        if (userId == null ||
            _auth.currentUser?.id != userId ||
            _client.auth.currentUser?.id != userId) {
          throw const ItineraryServiceException(ItineraryFailure.session);
        }
      }

      checkSession();
      if (await _auth.validAccessToken() == null) {
        throw const ItineraryServiceException(ItineraryFailure.session);
      }
      checkSession();
      final profile = await _auth.getOwnProfile(userId!);
      checkSession();
      if (profile == null) {
        throw const ItineraryServiceException(ItineraryFailure.profileMissing);
      }
      if (profile.authId != userId) {
        throw const ItineraryServiceException(ItineraryFailure.invalidResponse);
      }
      final rows = await _client
          .from('itinerarios')
          .select(columns)
          .eq('usuario_id', profile.id)
          .order('nombre')
          .order('id');
      checkSession();
      final result = rows.map(UserItinerary.fromJson).toList(growable: false);
      if (result.any((item) => item.ownerProfileId != profile.id) ||
          result.map((item) => item.id).toSet().length != result.length) {
        throw const ItineraryServiceException(ItineraryFailure.invalidResponse);
      }
      return List.unmodifiable(result);
    } catch (error) {
      throw safeItineraryException(error);
    }
  }
}

ItineraryServiceException safeItineraryException(Object error) {
  if (error is ItineraryServiceException) return error;
  if (error is AuthServiceException) {
    return ItineraryServiceException(switch (error.kind) {
      AuthFailure.configuration => ItineraryFailure.unavailable,
      AuthFailure.session => ItineraryFailure.session,
      AuthFailure.network => ItineraryFailure.network,
      _ => ItineraryFailure.query,
    });
  }
  if (error is TimeoutException || error is http.ClientException) {
    return const ItineraryServiceException(ItineraryFailure.network);
  }
  if (error is FormatException || error is TypeError) {
    return const ItineraryServiceException(ItineraryFailure.invalidResponse);
  }
  return const ItineraryServiceException(ItineraryFailure.query);
}
