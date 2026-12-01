import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/budget_simulation.dart';
import 'supabase_auth_config.dart';

enum BudgetOptimizerFailure { http, network, timeout, invalidResponse }

class BudgetOptimizerException implements Exception {
  const BudgetOptimizerException({
    required this.kind,
    required this.message,
    this.statusCode,
    this.backendMessage,
  });

  final BudgetOptimizerFailure kind;
  final String message;
  final int? statusCode;
  final String? backendMessage;

  // No incluye solicitudes, tokens ni el cuerpo de error del servidor.
  @override
  String toString() =>
      'BudgetOptimizerException(${kind.name}, $statusCode): $message';
}

/// Solo solicita simulaciones. No autentica, guarda sesiones ni persiste datos.
class BudgetOptimizerService {
  BudgetOptimizerService({
    http.Client? client,
    String? publicApiKey,
    Duration timeout = const Duration(seconds: 20),
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _timeout = timeout,
       _publicApiKey = publicApiKey {
    if (publicApiKey != null &&
        !SupabaseAuthConfig(
          url: endpoint.origin,
          publicKey: publicApiKey,
        ).isValid) {
      if (_ownsClient) _client.close();
      throw ArgumentError('Se requiere una clave pública cliente válida.');
    }
    if (timeout <= Duration.zero) {
      if (_ownsClient) _client.close();
      throw ArgumentError('El timeout debe ser positivo.');
    }
  }

  static final endpoint = Uri.parse(
    'https://wcbocccvuwlqfhldnbzm.supabase.co/functions/v1/optimizar-presupuesto',
  );
  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  final http.Client _client;
  final bool _ownsClient;
  final Duration _timeout;
  final String? _publicApiKey;

  /// El endpoint confirmado no debe recibir tokens de otro proyecto.
  static BudgetOptimizerService? forProject(
    SupabaseAuthConfig config, {
    http.Client? client,
  }) {
    if (!config.isValid || Uri.parse(config.url).origin != endpoint.origin) {
      return null;
    }
    return BudgetOptimizerService(
      client: client,
      publicApiKey: config.publicKey,
    );
  }

  Future<BudgetSimulation> simulate({
    required String itineraryId,
    required int budgetCents,
    required String accessToken,
    bool allowSubstitutions = true,
  }) async {
    if (!_uuid.hasMatch(itineraryId) || itineraryId.trim() != itineraryId) {
      throw ArgumentError('itineraryId debe ser un UUID válido.');
    }
    if (budgetCents < 0) {
      throw ArgumentError('budgetCents no puede ser negativo.');
    }
    if (accessToken.isEmpty || RegExp(r'\s').hasMatch(accessToken)) {
      throw ArgumentError('Se requiere un token de sesión sin espacios.');
    }

    final http.Response response;
    try {
      response = await _client
          .post(
            endpoint,
            headers: {
              'Authorization': 'Bearer $accessToken',
              'Content-Type': 'application/json',
              if (_publicApiKey != null) 'apikey': _publicApiKey,
            },
            body: jsonEncode({
              'itinerario_id': itineraryId,
              'presupuesto_maximo': budgetCents / 100,
              'permitir_sustituciones': allowSubstitutions,
            }),
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw const BudgetOptimizerException(
        kind: BudgetOptimizerFailure.timeout,
        message: 'La simulación excedió el tiempo de espera.',
      );
    } on http.ClientException {
      throw const BudgetOptimizerException(
        kind: BudgetOptimizerFailure.network,
        message: 'No se pudo conectar con el servicio de presupuesto.',
      );
    }

    if (response.statusCode != 200) {
      throw BudgetOptimizerException(
        kind: BudgetOptimizerFailure.http,
        statusCode: response.statusCode,
        message: _httpMessage(response.statusCode),
        backendMessage: _backendMessage(response),
      );
    }

    try {
      final simulation = BudgetSimulation.fromJson(
        jsonDecode(utf8.decode(response.bodyBytes)),
      );
      if (simulation.itineraryId.toLowerCase() != itineraryId.toLowerCase()) {
        throw const FormatException(
          'La respuesta pertenece a otro itinerario.',
        );
      }
      return simulation;
    } on FormatException {
      throw BudgetOptimizerException(
        kind: BudgetOptimizerFailure.invalidResponse,
        statusCode: response.statusCode,
        message: 'El servicio devolvió una simulación inválida.',
      );
    }
  }

  /// El propietario de un cliente inyectado se encarga de cerrarlo.
  void close() {
    if (_ownsClient) _client.close();
  }
}

String? _backendMessage(http.Response response) {
  try {
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    if (body is Map<String, dynamic> && body['error'] is String) {
      return body['error'] as String;
    }
  } on FormatException {
    // Un gateway puede devolver HTML o texto: se conserva el código HTTP.
  }
  return null;
}

String _httpMessage(int status) => switch (status) {
  400 => 'La solicitud de simulación no es válida.',
  401 => 'La sesión falta, ha expirado o fue rechazada.',
  403 => 'El usuario no tiene un perfil autorizado.',
  404 => 'No se encontró un itinerario accesible para el usuario.',
  405 => 'El servidor rechazó el método de la solicitud.',
  422 => 'El itinerario todavía no tiene actividades generadas.',
  500 => 'El servidor no pudo calcular la simulación.',
  _ => 'Respuesta HTTP inesperada del servicio de presupuesto.',
};
