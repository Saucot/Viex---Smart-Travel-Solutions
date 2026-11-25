import 'package:flutter/material.dart';

import '../../models/budget_simulation.dart';
import 'viex_ui.dart';

/// Presenta exclusivamente la respuesta del servicio; no los fixtures locales.
class BudgetSimulationPanel extends StatelessWidget {
  const BudgetSimulationPanel({super.key, required this.simulation});

  final BudgetSimulation simulation;

  @override
  Widget build(BuildContext context) {
    return Card(
      key: const Key('simulation-result'),
      color: ViexPalette.sand,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Resultado de simulación',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: ViexPalette.blueDeep,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Solo simulación: no modifica ni guarda el itinerario original.',
            ),
            const SizedBox(height: 16),
            _metric(
              'Costo original del itinerario',
              simulation.originalCost,
              'simulation-original',
            ),
            _metric(
              'Costo ajustado',
              simulation.adjustedCost,
              'simulation-adjusted',
            ),
            _metric(
              'Ahorro estimado',
              simulation.savings,
              'simulation-savings',
            ),
            _metric(
              'Presupuesto máximo solicitado',
              simulation.maximumBudget,
              'simulation-budget',
            ),
            Text(
              simulation.withinBudget
                  ? 'Resultado dentro del presupuesto'
                  : 'Resultado por encima del presupuesto',
              key: const Key('simulation-compliance'),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: simulation.withinBudget
                    ? ViexPalette.success
                    : Theme.of(context).colorScheme.error,
              ),
            ),
            const Text('Transporte no incluido.'),
            if (simulation.warnings.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text(
                'Advertencias del Backend',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              for (final warning in simulation.warnings) Text(warning),
            ],
            _activities(
              'Actividades conservadas',
              simulation.keptActivities,
              'Sin actividades conservadas.',
            ),
            _activities(
              'Actividades retiradas',
              simulation.removedActivities,
              'Sin actividades retiradas.',
            ),
            _activities(
              'Actividades sugeridas',
              simulation.suggestedActivities,
              'Sin actividades sugeridas.',
            ),
            const SizedBox(height: 16),
            Text(simulation.message),
          ],
        ),
      ),
    );
  }

  Widget _metric(String label, double amount, String key) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label),
        Text(
          _money(amount),
          key: Key(key),
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
      ],
    ),
  );

  Widget _activities(
    String title,
    List<SimulatedBudgetActivity> activities,
    String emptyMessage,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 16),
      Text(
        title,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
      ),
      if (activities.isEmpty) Text(emptyMessage),
      for (final activity in activities)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                activity.name,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              Text('Costo estimado: ${_money(activity.estimatedCost)}'),
              Text(activity.protected ? 'Protegida' : 'Opcional'),
              if (activity is RemovedBudgetActivity)
                Text('Motivo: ${activity.reason}'),
            ],
          ),
        ),
    ],
  );
}

// Estos valores ya están en unidades del Backend: no se dividen entre 100.
String _money(double amount) => '\$${amount.toStringAsFixed(2)}';
