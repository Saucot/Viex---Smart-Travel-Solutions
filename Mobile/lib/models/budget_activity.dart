/// Actividad local de demostración, no un contrato de datos del Backend.
class BudgetActivity {
  const BudgetActivity({required this.name, required this.estimatedCostCents})
    : assert(estimatedCostCents >= 0);

  final String name;
  final int estimatedCostCents;
}

/// Importes ficticios en MXN para probar únicamente la interfaz de presupuesto.
const demoBudgetActivities = <BudgetActivity>[
  BudgetActivity(name: 'Clase de Barro Local', estimatedCostCents: 1700),
  BudgetActivity(name: 'Cuatrimotos Experience', estimatedCostCents: 1800),
  BudgetActivity(name: 'Hiking', estimatedCostCents: 2000),
];
