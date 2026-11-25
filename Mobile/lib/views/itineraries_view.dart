import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../controllers/auth_controller.dart';
import '../controllers/itinerary_controller.dart';
import 'widgets/itinerary_selection_panel.dart';
import 'widgets/viex_ui.dart';

class ItinerariesView extends StatelessWidget {
  const ItinerariesView({
    super.key,
    required this.controller,
    required this.authController,
  });

  final ItineraryController controller;
  final AuthController authController;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Mis itinerarios')),
    bottomNavigationBar: const ViexBottomNav(active: 2),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: Listenable.merge([controller, authController]),
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (authController.isLoading) ...[
              const Center(child: CircularProgressIndicator()),
              const SizedBox(height: 8),
              const Text('Comprobando sesión…', textAlign: TextAlign.center),
            ] else if (controller.status == ItineraryStatus.signedOut) ...[
              const Text('Inicia sesión para consultar tus itinerarios.'),
              const SizedBox(height: 12),
              FilledButton.tonal(
                onPressed: () => context.push('/iniciar-sesion'),
                child: const Text('Iniciar sesión'),
              ),
            ] else if (controller.status == ItineraryStatus.profileMissing) ...[
              const Text(
                'Tu sesión está activa, pero no hay un perfil disponible '
                'para consultar itinerarios. Contacta al equipo de VIEX.',
              ),
            ] else ...[
              ItinerarySelectionPanel(
                controller: controller,
                showHeading: false,
              ),
              if (controller.canSimulate) ...[
                FilledButton.tonalIcon(
                  onPressed: () => context.push('/presupuesto'),
                  icon: const Icon(Icons.account_balance_wallet_outlined),
                  label: const Text('Continuar a Presupuesto'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => context.push('/mapa'),
                  icon: const Icon(Icons.map_outlined),
                  label: const Text('Ver itinerario en Mapa VIEX'),
                ),
              ],
            ],
          ],
        ),
      ),
    ),
  );
}
