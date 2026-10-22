import 'package:flutter/foundation.dart';

import '../models/budget_activity.dart';

/// Estado de sesión y comparación de importes; no reajusta actividades.
class BudgetController extends ChangeNotifier {
  BudgetController({Iterable<BudgetActivity> activities = demoBudgetActivities})
    : activities = List.unmodifiable(activities);

  final List<BudgetActivity> activities;
  int? _budgetCents;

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
    final next = parseBudgetCents(input);
    if (next == null) return false;
    if (_budgetCents != next) {
      _budgetCents = next;
      notifyListeners();
    }
    return true;
  }
}
