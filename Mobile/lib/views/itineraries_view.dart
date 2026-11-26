import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../controllers/auth_controller.dart';
import '../controllers/budget_controller.dart';
import '../controllers/itinerary_controller.dart';
import 'widgets/itinerary_selection_panel.dart';
import 'widgets/natural_travel.dart';
import 'widgets/natural_ui.dart';
import 'widgets/viex_ui.dart';

class ItinerariesView extends StatelessWidget {
  const ItinerariesView({
    super.key,
    required this.controller,
    required this.authController,
    required this.budgetController,
    this.focusItineraryId,
  });

  final ItineraryController controller;
  final AuthController authController;
  final BudgetController budgetController;
  final String? focusItineraryId;

  @override
  Widget build(BuildContext context) => NaturalScaffold(
    title: 'Mis itinerarios',
    active: 2,
    auth: authController,
    body: ListenableBuilder(
      listenable: Listenable.merge([
        controller,
        authController,
        budgetController,
      ]),
      builder: (context, _) {
        final trip = controller.selected;
        final result = budgetController.simulation;
        final simulation =
            trip != null &&
                controller.canSimulate &&
                result?.itineraryId == trip.id &&
                trip.contentRevision != null &&
                identical(
                  budgetController.simulationContentRevision,
                  trip.contentRevision,
                )
            ? result
            : null;
        final maximum = simulation?.maximumBudget ?? trip?.budget;
        final cost = trip == null
            ? null
            : simulation?.adjustedCost ??
                  trip.originalActivities.fold<num>(
                    0,
                    (sum, activity) => sum + activity.cost,
                  );
        final focus = trip != null && trip.id == focusItineraryId;
        final agenda = NaturalSection(
          title: 'Agenda original',
          child: trip == null
              ? const NaturalCard(
                  child: Text(
                    'Las actividades aparecerán cuando selecciones un itinerario compatible.',
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (focus)
                      Text(
                        trip.name,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    if (focus) Text(trip.destination),
                    if (trip.originalActivities.isEmpty)
                      const NaturalCard(child: Text('Aún no hay actividades.'))
                    else
                      TripAgenda(
                        activities: trip.originalActivities,
                        auth: authController,
                      ),
                  ],
                ),
        );
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          children: [
            if (focus) agenda,
            NaturalSection(
              title: 'Mis viajes',
              action: TextButton.icon(
                onPressed: authController.isLoading
                    ? null
                    : () {
                        if (controller.creation ==
                            ItineraryCreationStatus.ready) {
                          controller.startAnotherDraft();
                        }
                        context.push('/itinerarios/crear');
                      },
                icon: const Icon(Icons.add),
                label: Text(
                  controller.hasFlow &&
                          controller.creation != ItineraryCreationStatus.ready
                      ? 'Continuar solicitud'
                      : 'Crear itinerario',
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (authController.isLoading) ...[
                    const Center(child: CircularProgressIndicator()),
                    const Text(
                      'Comprobando sesión…',
                      textAlign: TextAlign.center,
                    ),
                  ] else if (controller.status ==
                      ItineraryStatus.signedOut) ...[
                    const Text('Inicia sesión para consultar tus itinerarios.'),
                    const SizedBox(height: 8),
                    FilledButton.tonal(
                      onPressed: () => context.push('/iniciar-sesion'),
                      child: const Text('Iniciar sesión'),
                    ),
                  ] else if (controller.status ==
                      ItineraryStatus.profileMissing)
                    const Text(
                      'Tu sesión está activa, pero no hay un perfil disponible para consultar itinerarios.',
                    )
                  else
                    ItinerarySelectionPanel(
                      controller: controller,
                      showHeading: false,
                      travelCards: true,
                      onOpenDraft: (trip) {
                        unawaited(controller.openDraft(trip));
                        context.push('/itinerarios/crear');
                      },
                    ),
                ],
              ),
            ),
            if (trip != null) ...[
              NaturalMapCard(
                title: 'Mapa del itinerario',
                actionLabel: 'Ver itinerario en Mapa VIEX',
                onOpen: () => context.push('/mapa'),
              ),
              const SizedBox(height: 20),
              if (!focus) agenda,
            ] else ...[
              const NaturalSection(
                title: 'Mapa del itinerario',
                child: NaturalCard(
                  child: Text('Elige un itinerario para ver sus ubicaciones.'),
                ),
              ),
              agenda,
            ],
            NaturalSection(
              title: 'Presupuesto',
              child: NaturalCard(
                color: simulation == null
                    ? ViexPalette.ivory
                    : ViexPalette.sand,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (maximum != null && cost != null) ...[
                      Text(
                        simulation == null
                            ? 'Estimación del plan original'
                            : 'Simulación de presupuesto',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      if (simulation != null)
                        Text(
                          'Costo original: ${simulation.originalCost.toStringAsFixed(2)} MXN',
                        ),
                      Text(
                        '${simulation == null ? 'Costo estimado' : 'Costo simulado'}: ${cost.toStringAsFixed(2)} MXN',
                      ),
                      Text('Límite: ${maximum.toStringAsFixed(2)} MXN'),
                      const SizedBox(height: 10),
                      Semantics(
                        label: 'Proporción del presupuesto estimado',
                        child: LinearProgressIndicator(
                          value: maximum == 0
                              ? (cost == 0 ? 0 : 1)
                              : (cost / maximum).clamp(0, 1).toDouble(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Margen: ${(maximum - cost).toStringAsFixed(2)} MXN',
                      ),
                      if (simulation != null)
                        const Text('La agenda original se conserva.'),
                    ] else
                      const Text(
                        'Consulta el presupuesto o selecciona un itinerario para ver su estimación.',
                      ),
                    const SizedBox(height: 10),
                    if (controller.canSimulate)
                      FilledButton.tonalIcon(
                        onPressed: () => context.push('/presupuesto'),
                        icon: const Icon(Icons.account_balance_wallet_outlined),
                        label: const Text('Continuar a Presupuesto'),
                      )
                    else if (controller.status == ItineraryStatus.signedOut &&
                        !authController.isLoading)
                      OutlinedButton(
                        onPressed: () => context.push('/presupuesto'),
                        child: const Text('Presupuesto de demostración'),
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}
