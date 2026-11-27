import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../controllers/budget_controller.dart';
import '../controllers/itinerary_controller.dart';
import '../models/user_itinerary.dart';
import 'widgets/budget_simulation_panel.dart';
import 'widgets/itinerary_selection_panel.dart';
import 'widgets/viex_ui.dart';

/// Demostración local y presentación de simulaciones mediante dependencia inyectada.
class BudgetView extends StatefulWidget {
  const BudgetView({
    super.key,
    required this.controller,
    this.itineraryController,
    this.contextItineraryId,
  });

  final BudgetController controller;
  final ItineraryController? itineraryController;
  final String? contextItineraryId;

  @override
  State<BudgetView> createState() => _BudgetViewState();
}

class _BudgetViewState extends State<BudgetView> {
  final _formKey = GlobalKey<FormState>();
  bool get _contextual => widget.contextItineraryId != null;

  UserItinerary? get _contextTrip {
    final trip = widget.itineraryController?.selected;
    return trip?.id == widget.contextItineraryId ? trip : null;
  }

  late final TextEditingController _budgetInput = TextEditingController(
    text: _initialBudget(),
  );

  String _initialBudget() {
    final controller = widget.controller;
    if (!_contextual) {
      final cents = controller.budgetCents;
      return cents == null ? '' : _amount(cents);
    }
    final trip = _contextTrip;
    if (trip == null) return '';
    final simulation = controller.simulation;
    final estimate =
        simulation != null &&
            simulation.itineraryId == trip.id &&
            identical(
              controller.simulationContentRevision,
              trip.contentRevision,
            )
        ? simulation.maximumBudget
        : trip.budget;
    return estimate?.toStringAsFixed(2) ?? '';
  }

  @override
  void dispose() {
    _budgetInput.dispose();
    super.dispose();
  }

  void _applyBudget() {
    if (_formKey.currentState!.validate()) {
      widget.controller.updateBudget(_budgetInput.text);
      FocusScope.of(context).unfocus();
    }
  }

  void _requestSimulation() {
    if (_formKey.currentState!.validate()) {
      FocusScope.of(context).unfocus();
      if (_contextual) {
        if (_contextTrip == null) return;
        final cents = BudgetController.parseBudgetCents(_budgetInput.text);
        if (cents != null) {
          widget.controller.requestSimulation(budgetCents: cents);
        }
      } else {
        widget.controller.updateBudget(_budgetInput.text);
        widget.controller.requestSimulation();
      }
    }
  }

  void _onBudgetEdited() {
    final controller = widget.controller;
    if ((_contextual ||
            BudgetController.parseBudgetCents(_budgetInput.text) !=
                controller.budgetCents) &&
        (controller.simulation != null || controller.isSimulating)) {
      controller.discardSimulation();
    }
    if (widget.itineraryController != null) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (_contextual) {
      return Scaffold(
        appBar: AppBar(title: const Text('Simular ajuste')),
        body: _buildContextualBody(),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Presupuesto provisional')),
      body: SafeArea(
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(overscroll: false),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Demostración local',
                      style: TextStyle(
                        color: ViexPalette.blue,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Costos ficticios en MXN. Sin conexión con Supabase ni '
                      'Gemini en estos ejemplos. Las actividades locales no '
                      'se reorganizan.',
                    ),
                    const SizedBox(height: 24),
                    Form(
                      key: _formKey,
                      onChanged: _onBudgetEdited,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _budgetField(),
                          const SizedBox(height: 8),
                          const Text(
                            'Usa punto o coma decimal, sin separadores de miles. '
                            'También puedes aplicar un presupuesto de cero.',
                          ),
                          const SizedBox(height: 16),
                          ViexPillButton(
                            label: 'Aplicar presupuesto',
                            onPressed: _applyBudget,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    ListenableBuilder(
                      listenable: widget.controller,
                      builder: (context, child) => _buildSummary(),
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      'Actividades de demostración',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (final activity in widget.controller.activities)
                      Card(
                        color: Colors.white,
                        shape: RoundedRectangleBorder(
                          side: const BorderSide(color: ViexPalette.lightGrey),
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                activity.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const Text('Costo estimado de ejemplo'),
                              Text(_money(activity.estimatedCostCents)),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 16),
                    const Text(
                      'El presupuesto se conserva solo durante esta sesión. '
                      'No se guarda al cerrar la aplicación. Las actividades '
                      'de ejemplo no cambian al modificar el presupuesto.',
                    ),
                    const SizedBox(height: 24),
                    ListenableBuilder(
                      listenable: Listenable.merge([
                        widget.controller,
                        widget.itineraryController,
                      ]),
                      builder: (context, child) => _buildSimulationSection(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _budgetField() => ViexField(
    label: 'Presupuesto (MXN)',
    controller: _budgetInput,
    hint: 'Ej. 100.00',
    icon: Icons.account_balance_wallet_outlined,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    validator: BudgetController.validateBudget,
  );

  Widget _buildContextualBody() => SafeArea(
    child: ListenableBuilder(
      listenable: Listenable.merge([
        widget.controller,
        widget.itineraryController,
      ]),
      builder: (context, _) {
        final trip = _contextTrip;
        if (trip == null) {
          return const Padding(
            padding: EdgeInsets.all(20),
            child: Text(
              'Vuelve a Mis itinerarios para seleccionar un viaje de tu cuenta.',
            ),
          );
        }
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(trip.name, style: Theme.of(context).textTheme.titleLarge),
            if (trip.budget case final limit?)
              Text('Presupuesto original: ${limit.toStringAsFixed(2)} MXN'),
            const SizedBox(height: 8),
            const Text(
              'La simulación propone ajustes y conserva la agenda y el presupuesto guardados.',
            ),
            const SizedBox(height: 16),
            Form(
              key: _formKey,
              onChanged: _onBudgetEdited,
              child: _budgetField(),
            ),
            const SizedBox(height: 16),
            _buildSimulationSection(),
          ],
        );
      },
    ),
  );
  Widget _buildSimulationSection() {
    final controller = widget.controller;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_contextual) ...[
          const Text(
            'Simulación de un itinerario propio',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            'Sección independiente de los ejemplos locales. Requiere una sesión '
            'válida y un itinerario propio seleccionado. No guarda cambios.',
          ),
          const SizedBox(height: 12),
          if (widget.itineraryController != null)
            ItinerarySelectionPanel(controller: widget.itineraryController!),
        ],
        if (widget.itineraryController?.canSimulate == true &&
            (!_contextual || controller.simulation != null))
          OutlinedButton.icon(
            key: const Key('open-itinerary-map'),
            onPressed: () => context.push(
              Uri(
                path: '/mapa',
                queryParameters: _contextual
                    ? {'viaje': widget.contextItineraryId}
                    : null,
              ).toString(),
            ),
            icon: const Icon(Icons.map_outlined),
            label: const Text('Ver itinerario en Mapa VIEX'),
          ),
        if (widget.itineraryController != null &&
            (controller.optimizerService == null ||
                controller.accessTokenProvider == null))
          Text(
            _contextual ? 'La simulación remota no está disponible.' : 'La simulación remota no está disponible. La demostración local sigue funcionando.',
          ),
        if (widget.itineraryController != null &&
            widget.itineraryController!.canSimulate &&
            BudgetController.parseBudgetCents(_budgetInput.text) == null)
          const Text('Introduce un presupuesto válido para simular.'),
        FilledButton(
          key: const Key('request-simulation'),
          onPressed:
              controller.isSimulating ||
                  (widget.itineraryController != null &&
                      (!widget.itineraryController!.canSimulate ||
                          controller.optimizerService == null ||
                          controller.accessTokenProvider == null ||
                          BudgetController.parseBudgetCents(
                                _budgetInput.text,
                              ) ==
                              null))
              ? null
              : _requestSimulation,
          style: FilledButton.styleFrom(
            backgroundColor: ViexPalette.orange,
            foregroundColor: ViexPalette.ink,
            minimumSize: const Size(0, 52),
            shape: const StadiumBorder(),
          ),
          child: const Text('Simular presupuesto'),
        ),
        if (controller.isSimulating) ...[
          const SizedBox(height: 12),
          const Center(child: CircularProgressIndicator()),
          const Text('Calculando simulación...', textAlign: TextAlign.center),
        ],
        if (controller.simulationError != null)
          Semantics(
            liveRegion: true,
            child: Text(
              controller.simulationError!,
              key: const Key('simulation-error'),
            ),
          ),
        if (controller.simulationStatus == BudgetSimulationStatus.discarded)
          const Text(
            'Simulación descartada. El itinerario original no cambió.',
            key: Key('simulation-discarded'),
          ),
        if (controller.simulation != null)
          BudgetSimulationPanel(simulation: controller.simulation!),
        if (controller.simulation != null || controller.isSimulating)
          TextButton(
            onPressed: controller.discardSimulation,
            child: const Text('Descartar simulación'),
          ),
      ],
    );
  }

  Widget _buildSummary() {
    final controller = widget.controller;
    final budget = controller.budgetCents;
    final difference = controller.differenceCents;
    return Card(
      color: ViexPalette.ivory,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Costo total estimado'),
            Text(
              _money(controller.totalEstimatedCents),
              key: const Key('budget-total'),
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
                color: ViexPalette.blue,
              ),
            ),
            const SizedBox(height: 12),
            const Text('Presupuesto aplicado'),
            Text(
              budget == null ? 'Sin definir' : _money(budget),
              key: const Key('budget-current'),
            ),
            const SizedBox(height: 12),
            const Text('Diferencia (presupuesto menos costo)'),
            Text(
              difference == null
                  ? 'Introduce un presupuesto para comparar.'
                  : _money(difference),
              key: const Key('budget-difference'),
            ),
            if (controller.isOverBudget) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  'La estimación supera tu presupuesto por '
                  '${_money(-difference!)}. Puedes mantener este presupuesto; '
                  'las actividades no se han modificado.',
                  key: const Key('over-budget-warning'),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

String _amount(int cents) =>
    '${cents.abs() ~/ 100}.${(cents.abs() % 100).toString().padLeft(2, '0')}';

String _money(int cents) => '${cents < 0 ? '-' : ''}\$${_amount(cents)} MXN';
