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
            if (simulation.hasSubstitutions) ...[
              const SizedBox(height: 8),
              Text(
                'Propuesta simulada: ${simulation.effectiveActivityCount} actividades '
                '(${simulation.keptActivities.length} conservadas + '
                '${simulation.suggestedActivities.length} sugeridas). '
                'El costo ajustado suma únicamente actividades conservadas y sugeridas, '
                'sin duplicar las sustituidas.',
                key: const Key('simulation-composition'),
                style: const TextStyle(color: ViexPalette.blueDeep),
              ),
            ],
            if (simulation.hasAdjustedCostDiscrepancy) ...[
              const SizedBox(height: 8),
              Text(
                'Nota: el costo ajustado reportado (${_money(simulation.adjustedCost)}) '
                'difiere de la suma de conservadas y sugeridas '
                '(${_money(simulation.calculatedAdjustedCost)}).',
                key: const Key('simulation-cost-discrepancy'),
                style: const TextStyle(
                  color: ViexPalette.warning,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
            if (simulation.warnings.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text(
                'Advertencias del Backend',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              for (final warning in simulation.warnings) Text(warning),
            ],
            _sectionHeader(
              'Actividades conservadas',
              Icons.check_circle_outline,
              ViexPalette.success,
            ),
            if (simulation.keptActivities.isEmpty)
              const Text('Sin actividades conservadas.')
            else
              for (final activity in simulation.keptActivities)
                _keptTile(activity),
            _sectionHeader(
              'Actividades retiradas',
              Icons.remove_circle_outline,
              ViexPalette.warning,
            ),
            if (simulation.removedActivities.isEmpty)
              const Text('Sin actividades retiradas.')
            else
              for (final activity in simulation.removedActivities)
                _removedTile(activity),
            _sectionHeader(
              'Actividades sugeridas',
              Icons.swap_horizontal_circle_outlined,
              ViexPalette.blueDeep,
            ),
            if (simulation.suggestedActivities.isEmpty)
              const Text('Sin actividades sugeridas.')
            else
              for (final activity in simulation.suggestedActivities)
                _suggestedTile(activity),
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

  Widget _sectionHeader(String title, IconData icon, Color color) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 4),
    child: Row(
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    ),
  );

  Widget _keptTile(SimulatedBudgetActivity activity) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(activity.name, style: const TextStyle(fontWeight: FontWeight.bold)),
        Text('Costo estimado: ${_money(activity.estimatedCost)}'),
        Text(activity.protected ? 'Protegida' : 'Opcional'),
      ],
    ),
  );

  Widget _removedTile(RemovedBudgetActivity activity) {
    final replacement = simulation.replacementFor(activity);
    return Padding(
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
          Text('Motivo: ${activity.reason}'),
          if (replacement != null)
            Text(
              'Sustituida por: ${replacement.name} (no se contabiliza en el costo ajustado)',
              key: Key('removed-replaced-by-${activity.activityId}'),
              style: const TextStyle(color: ViexPalette.blueDeep),
            ),
        ],
      ),
    );
  }

  Widget _suggestedTile(SuggestedBudgetActivity activity) {
    final replaced = simulation.replacedActivityFor(activity);
    final locationParts = [
      if (activity.location.placeName != null) activity.location.placeName!,
      if (activity.location.address != null) activity.location.address!,
      if (activity.location.municipality != null)
        activity.location.municipality!,
    ];
    final metadata = [
      'Día ${activity.day}',
      if (activity.category != null) activity.category!,
    ].join(' · ');
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ViexPalette.blueDeep),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            activity.name,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 2),
          Text(
            'Sustituye a: ${replaced != null ? '${replaced.name} (${_money(replaced.estimatedCost)})' : activity.replacesActivityId}',
            key: Key('suggested-replaces-${activity.activityId}'),
            style: const TextStyle(
              color: ViexPalette.blueDeep,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(metadata),
          Text('Costo estimado: ${_costLabel(activity.estimatedCost)}'),
          Text(activity.protected ? 'Protegida' : 'Opcional'),
          if (activity.description != null) ...[
            const SizedBox(height: 4),
            Text(activity.description!),
          ],
          if (locationParts.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              locationParts.join(' · '),
              style: const TextStyle(color: ViexPalette.muted),
            ),
          ],
        ],
      ),
    );
  }
}

// Estos valores ya están en unidades del Backend: no se dividen entre 100.
String _money(double amount) => '\$${amount.toStringAsFixed(2)}';

String _costLabel(double amount) =>
    amount == 0 ? '${_money(amount)} (Gratuita)' : _money(amount);
