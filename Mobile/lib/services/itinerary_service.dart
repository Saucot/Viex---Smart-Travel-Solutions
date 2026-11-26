import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/itinerary_draft.dart';
import '../models/user_itinerary.dart';
import '../models/user_profile.dart';
import 'supabase_auth_service.dart';

enum ItineraryFailure {
  unavailable,
  session,
  profileMissing,
  network,
  invalidResponse,
  query,
  requestRejected,
  forbidden,
  notFound,
  conflict,
  rateLimited,
  provider,
  outcomeUnknown,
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
    ItineraryFailure.requestRejected =>
      'El servicio rechazó la solicitud. Revisa los datos del viaje.',
    ItineraryFailure.forbidden =>
      'Tu sesión no tiene autorización para esta operación.',
    ItineraryFailure.notFound =>
      'El itinerario no está disponible para esta cuenta.',
    ItineraryFailure.conflict =>
      'Existe un conflicto con la generación. Consulta el estado del viaje.',
    ItineraryFailure.rateLimited =>
      'El servicio alcanzó un límite temporal. Inténtalo más tarde.',
    ItineraryFailure.provider => 'El servicio no pudo completar la generación.',
    ItineraryFailure.outcomeUnknown => 'Todavía no podemos confirmar el resultado. Consulta el estado antes de volver a intentarlo.',
  };

  @override
  String toString() => 'ItineraryServiceException(${kind.name}): $message';
}

abstract interface class ItineraryService {
  bool get supportsGeneration;
  Future<List<UserItinerary>> listOwnItineraries();
  Future<String> createDraft(UserProfile profile, ItineraryDraft draft);
  Future<UserItinerary?> getOwnItinerary(UserProfile profile, String id);
  Future<void> generateItinerary(UserProfile profile, String id);
}

class UnavailableItineraryService implements ItineraryService {
  const UnavailableItineraryService();

  @override
  bool get supportsGeneration => false;

  @override
  Future<String> createDraft(UserProfile profile, ItineraryDraft draft) async =>
      throw const ItineraryServiceException(ItineraryFailure.unavailable);

  @override
  Future<UserItinerary?> getOwnItinerary(
    UserProfile profile,
    String id,
  ) async =>
      throw const ItineraryServiceException(ItineraryFailure.unavailable);

  @override
  Future<void> generateItinerary(UserProfile profile, String id) async =>
      throw const ItineraryServiceException(ItineraryFailure.unavailable);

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
    this.dataTimeout = const Duration(seconds: 20),
    this.generationTimeout = const Duration(seconds: 120),
  }) : _client = supabaseClient,
       _auth = authService;

  final SupabaseClient _client;
  final AuthService _auth;
  final Duration dataTimeout;
  final Duration generationTimeout;

  @override
  bool get supportsGeneration => true;

  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  void _checkAccount(String? authId) {
    if (authId == null ||
        _auth.currentUser?.id != authId ||
        _client.auth.currentUser?.id != authId) {
      throw const ItineraryServiceException(ItineraryFailure.session);
    }
  }

  Future<String> _accountToken(String? authId) async {
    _checkAccount(authId);
    try {
      final token = await _auth.validAccessToken();
      _checkAccount(authId);
      if (token == null) {
        throw const ItineraryServiceException(ItineraryFailure.session);
      }
      return token;
    } on AuthServiceException catch (error) {
      throw safeItineraryException(error);
    }
  }

  @override
  Future<String> createDraft(UserProfile profile, ItineraryDraft draft) async {
    final token = await _accountToken(profile.authId).timeout(dataTimeout);
    try {
      final row = await _client
          .from('itinerarios')
          .insert({
            'usuario_id': profile.id,
            'nombre': draft.name,
            'destino': draft.destination,
            'fecha_inicio': ItineraryDraft.calendarDate(draft.start),
            'fecha_fin': ItineraryDraft.calendarDate(draft.end),
            'presupuesto': draft.budget,
            'preferencias': draft.preferences,
          })
          .select('id')
          .single()
          .setHeader('Authorization', 'Bearer $token')
          .retry(enabled: false, requestTimeout: dataTimeout)
          .timeout(dataTimeout);
      _checkAccount(profile.authId);
      final id = row['id'];
      if (id is String && _uuid.hasMatch(id)) return id;
    } on ItineraryServiceException {
      rethrow;
    } on PostgrestException catch (error) {
      final code = error.code ?? '';
      if (code == '42501') {
        throw const ItineraryServiceException(ItineraryFailure.forbidden);
      }
      if (code == 'PGRST301' || code == 'PGRST303') {
        throw const ItineraryServiceException(ItineraryFailure.session);
      }
      if (code.startsWith('22') || code.startsWith('23')) {
        throw const ItineraryServiceException(ItineraryFailure.requestRejected);
      }
      throw const ItineraryServiceException(ItineraryFailure.outcomeUnknown);
    } catch (_) {
      // Una escritura sin respuesta usable pudo haber quedado confirmada.
      throw const ItineraryServiceException(ItineraryFailure.outcomeUnknown);
    }
    throw const ItineraryServiceException(ItineraryFailure.outcomeUnknown);
  }

  @override
  Future<UserItinerary?> getOwnItinerary(UserProfile profile, String id) async {
    final token = await _accountToken(profile.authId).timeout(dataTimeout);
    try {
      final row = await _client
          .from('itinerarios')
          .select(columns)
          .eq('usuario_id', profile.id)
          .eq('id', id)
          .maybeSingle()
          .setHeader('Authorization', 'Bearer $token')
          .timeout(dataTimeout);
      _checkAccount(profile.authId);
      if (row == null) return null;
      final itinerary = UserItinerary.fromJson(row);
      if (itinerary.id != id || itinerary.ownerProfileId != profile.id) {
        throw const ItineraryServiceException(ItineraryFailure.invalidResponse);
      }
      return itinerary;
    } catch (error) {
      throw safeItineraryException(error);
    }
  }

  @override
  Future<void> generateItinerary(UserProfile profile, String id) async {
    if (!_uuid.hasMatch(id)) {
      throw const ItineraryServiceException(ItineraryFailure.requestRejected);
    }
    final token = await _accountToken(profile.authId).timeout(dataTimeout);
    final abort = Completer<void>();
    try {
      final response = await _client.functions
          .invoke(
            'generar-itinerarios',
            headers: {'Authorization': 'Bearer $token'},
            body: {'itinerario_id': id},
            abortSignal: abort.future,
          )
          .timeout(
            generationTimeout,
            onTimeout: () {
              abort.complete();
              throw const ItineraryServiceException(
                ItineraryFailure.outcomeUnknown,
              );
            },
          );
      _checkAccount(profile.authId);
      final data = response.data;
      if (response.status != 200 ||
          data is! Map ||
          data['itinerario_id'] != id ||
          data['itinerario_generado'] is! Map) {
        throw const ItineraryServiceException(ItineraryFailure.outcomeUnknown);
      }
    } on FunctionException catch (error) {
      final kind = switch (error.status) {
        400 => ItineraryFailure.requestRejected,
        401 => ItineraryFailure.session,
        403 => ItineraryFailure.forbidden,
        404 => ItineraryFailure.notFound,
        409 => ItineraryFailure.conflict,
        429 => ItineraryFailure.rateLimited,
        // Un error de plataforma puede llegar mientras el servidor sigue activo.
        500 || 502
            when error is FunctionsHttpException &&
                error.details is Map &&
                (error.details as Map)['error'] is String =>
          ItineraryFailure.provider,
        _ => ItineraryFailure.outcomeUnknown,
      };
      throw ItineraryServiceException(kind);
    } on ItineraryServiceException {
      rethrow;
    } catch (_) {
      throw const ItineraryServiceException(ItineraryFailure.outcomeUnknown);
    }
  }

  static const columns =
      'id,usuario_id,nombre,destino,presupuesto,estado,generado_at,itinerario_generado,fecha_inicio,fecha_fin';

  @override
  Future<List<UserItinerary>> listOwnItineraries() async {
    final userId = _auth.currentUser?.id;
    try {
      final token = await _accountToken(userId).timeout(dataTimeout);
      final profile = await _auth.getOwnProfile(userId!).timeout(dataTimeout);
      _checkAccount(userId);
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
          .order('id')
          .setHeader('Authorization', 'Bearer $token')
          .timeout(dataTimeout);
      _checkAccount(userId);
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
