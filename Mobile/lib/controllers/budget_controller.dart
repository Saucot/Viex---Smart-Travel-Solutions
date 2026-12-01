import 'package:flutter/foundation.dart';

import '../models/budget_activity.dart';
import '../models/budget_simulation.dart';
import '../services/budget_optimizer_service.dart';
import '../services/supabase_auth_service.dart';

enum BudgetSimulationStatus {
  initial,
  loading,
  success,
  warning,
  error,
  discarded,
}

/// Estado de sesión y comparación de importes; no reajusta actividades.
class BudgetController extends ChangeNotifier {
  BudgetController({
    Iterable<BudgetActivity> activities = demoBudgetActivities,
    this.optimizerService,
    this.accessTokenProvider,
    this.refreshAccessTokenProvider,
  }) : activities = List.unmodifiable(activities);

  final List<BudgetActivity> activities;
  int? _budgetCents;
  final BudgetOptimizerService? optimizerService;
  final Future<String?> Function()? accessTokenProvider;
  final Future<String?> Function()? refreshAccessTokenProvider;
  String? _selectedItineraryId;
  Object? _selectedContentRevision;
  Object? _simulationContentRevision;
  BudgetSimulation? _simulation;
  BudgetSimulationStatus _simulationStatus = BudgetSimulationStatus.initial;
  String? _simulationError;
  int _requestVersion = 0;
  bool _disposed = false;

  BudgetSimulation? get simulation => _simulation;
  BudgetSimulationStatus get simulationStatus => _simulationStatus;
  String? get simulationError => _simulationError;
  bool get isSimulating => _simulationStatus == BudgetSimulationStatus.loading;
  String? get selectedItineraryId => _selectedItineraryId;
  Object? get simulationContentRevision => _simulationContentRevision;

  /// La futura selección autenticada suministra un itinerario propio.
  /// Pasar null al cerrar sesión también invalida cualquier respuesta pendiente.
  void selectItinerary(String? itineraryId, {Object? contentRevision}) {
    if (_disposed ||
        (_selectedItineraryId == itineraryId &&
            _selectedContentRevision == contentRevision)) {
      return;
    }
    _selectedItineraryId = itineraryId;
    _selectedContentRevision = contentRevision;
    _invalidateSimulation();
    notifyListeners();
  }

  void _invalidateSimulation() {
    _requestVersion++;
    _simulation = null;
    _simulationContentRevision = null;
    _simulationError = null;
    if (_simulationStatus != BudgetSimulationStatus.initial) {
      _simulationStatus = BudgetSimulationStatus.discarded;
    }
  }

  /// Descarta solo el resultado local; no cancela ni persiste datos del servidor.
  void discardSimulation() {
    if (_disposed) return;
    _invalidateSimulation();
    _simulationStatus = BudgetSimulationStatus.discarded;
    notifyListeners();
  }

  Future<void> requestSimulation({int? budgetCents}) async {
    if (_disposed || isSimulating) return;
    final cents = budgetCents ?? _budgetCents;
    final itineraryId = _selectedItineraryId;
    final service = optimizerService;
    final tokenProvider = accessTokenProvider;
    if (cents == null) {
      _showError('Introduce y aplica un presupuesto válido antes de simular.');
      return;
    }
    if (service == null || tokenProvider == null) {
      _showError(
        'La simulación remota requiere una sesión válida y un itinerario propio '
        'seleccionado. La demostración local sigue disponible.',
      );
      return;
    }
    if (itineraryId == null || itineraryId.trim().isEmpty) {
      _showError('Selecciona un itinerario propio antes de simular.');
      return;
    }

    final version = ++_requestVersion;
    final sourceRevision = _selectedContentRevision;
    _simulation = null;
    _simulationContentRevision = null;
    _simulationError = null;
    _simulationStatus = BudgetSimulationStatus.loading;
    notifyListeners();
    try {
      // El token se obtiene para esta petición y nunca se guarda en el estado.
      final token = await tokenProvider();
      if (!_isCurrent(version)) return;
      if (token == null || token.trim().isEmpty) {
        _showError('Necesitas una sesión válida para solicitar la simulación.');
        return;
      }
      BudgetSimulation result;
      try {
        result = await service.simulate(
          itineraryId: itineraryId,
          budgetCents: cents,
          accessToken: token,
        );
      } on BudgetOptimizerException catch (error) {
        final refresh = refreshAccessTokenProvider;
        if (!_isCurrent(version)) return;
        if (error.kind != BudgetOptimizerFailure.http ||
            error.statusCode != 401 ||
            refresh == null) {
          rethrow;
        }
        // Un único refresh y reintento. Otro 401 puede ser del gateway;
        // no se borra una sesión que Auth todavía considera válida.
        final freshToken = await refresh();
        if (!_isCurrent(version)) return;
        if (freshToken == null || freshToken.trim().isEmpty) {
          _showError(
            'Necesitas una sesión válida para solicitar la simulación.',
          );
          return;
        }
        result = await service.simulate(
          itineraryId: itineraryId,
          budgetCents: cents,
          accessToken: freshToken,
        );
      }
      if (!_isCurrent(version)) return;
      _simulation = result;
      _simulationContentRevision = sourceRevision;
      _simulationStatus =
          result.warnings.isNotEmpty ||
              !result.withinBudget ||
              result.hasAdjustedCostDiscrepancy
          ? BudgetSimulationStatus.warning
          : BudgetSimulationStatus.success;
      notifyListeners();
    } on BudgetOptimizerException catch (error) {
      if (_isCurrent(version)) _showError(error.message);
    } on AuthServiceException catch (error) {
      if (_isCurrent(version)) {
        _showError(
          error.kind == AuthFailure.network
              ? error.message
              : 'Necesitas una sesión válida para solicitar la simulación.',
        );
      }
    } on ArgumentError {
      if (_isCurrent(version)) {
        _showError(
          'Revisa la sesión, el itinerario y el presupuesto solicitado.',
        );
      }
    } catch (_) {
      if (_isCurrent(version)) {
        _showError('No se pudo preparar la simulación. Inténtalo nuevamente.');
      }
    }
  }

  bool _isCurrent(int version) => !_disposed && version == _requestVersion;

  void _showError(String message) {
    _simulation = null;
    _simulationContentRevision = null;
    _simulationError = message;
    _simulationStatus = BudgetSimulationStatus.error;
    notifyListeners();
  }

  int? get budgetCents => _budgetCents;

  int get totalEstimatedCents => activities.fold(
    0,
    (total, activity) => total + activity.estimatedCostCents,
  );

  int? get differenceCents =>
      _budgetCents == null ? null : _budgetCents! - totalEstimatedCents;

  bool get isOverBudget => (differenceCents ?? 0) < 0;

  /// Sin separadores de miles ni notación científica. Cero es válido.
  static int? parseBudgetCents(String? input) {
    final value = input?.trim() ?? '';
    if (!RegExp(r'^[0-9]+(?:[.,][0-9]{1,2})?$').hasMatch(value)) {
      return null;
    }
    final parts = value.replaceAll(',', '.').split('.');
    final fraction = (parts.length == 2 ? parts[1] : '').padRight(2, '0');
    return int.tryParse('${parts[0]}$fraction');
  }

  static String? validateBudget(String? input) {
    if (input == null || input.trim().isEmpty) {
      return 'Introduce un presupuesto.';
    }
    if (parseBudgetCents(input) == null) {
      return 'Usa un importe no negativo con hasta 2 decimales, sin miles.';
    }
    return null;
  }

  /// Un importe inválido nunca reemplaza el último presupuesto aplicado.
  bool updateBudget(String input) {
    if (_disposed) return false;
    final next = parseBudgetCents(input);
    if (next == null) return false;
    if (_budgetCents != next) {
      _budgetCents = next;
      _invalidateSimulation();
      notifyListeners();
    }
    return true;
  }

  @override
  void dispose() {
    _disposed = true;
    _requestVersion++;
    // El servicio inyectado pertenece al llamador, no al controlador.
    super.dispose();
  }
}
