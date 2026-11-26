import 'package:flutter/material.dart';

import '../../controllers/itinerary_controller.dart';
import '../../models/user_itinerary.dart';
import 'natural_travel.dart';
import 'viex_ui.dart';

class ItinerarySelectionPanel extends StatelessWidget {
  const ItinerarySelectionPanel({
    super.key,
    required this.controller,
    this.showHeading = true,
    this.travelCards = false,
    this.onOpenDraft,
  });

  final ItineraryController controller;
  final bool showHeading;
  final bool travelCards;
  final ValueChanged<UserItinerary>? onOpenDraft;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showHeading) ...[
          const Text(
            'Mis itinerarios — datos de la cuenta',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: ViexPalette.blue,
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (!travelCards)
          const Text(
            'Estos datos son independientes de la demostración local. '
            'La selección no modifica ni guarda el itinerario.',
          ),
        const SizedBox(height: 8),
        if (controller.status == ItineraryStatus.signedOut)
          const Text('Inicia sesión para consultar tus itinerarios.'),
        if (controller.status == ItineraryStatus.profileMissing)
          const Text(
            'No hay un perfil propio disponible para consultar itinerarios.',
          ),
        if (controller.status == ItineraryStatus.initial)
          const Text('Consulta los itinerarios de tu cuenta para elegir uno.'),
        if (controller.status == ItineraryStatus.empty)
          const Text('No tienes itinerarios disponibles.'),
        if (controller.status == ItineraryStatus.loading) ...[
          const Center(child: CircularProgressIndicator()),
          const Text(
            'Consultando tus itinerarios...',
            textAlign: TextAlign.center,
          ),
        ],
        if (controller.message != null)
          Semantics(
            liveRegion: true,
            child: Text(controller.message!, key: const Key('itinerary-error')),
          ),
        OutlinedButton(
          key: const Key('load-itineraries'),
          onPressed: controller.canLoad ? controller.load : null,
          child: Text(
            controller.status == ItineraryStatus.initial
                ? 'Consultar mis itinerarios'
                : 'Actualizar itinerarios',
          ),
        ),
        if (travelCards && controller.itineraries.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: TravelStrip(
              controller: controller,
              onOpenDraft: onOpenDraft,
            ),
          )
        else
          for (final itinerary in controller.itineraries)
            Card(
              color: Colors.white,
              shape: RoundedRectangleBorder(
                side: const BorderSide(color: ViexPalette.lightGrey),
                borderRadius: BorderRadius.circular(15),
              ),
              child: ListTile(
                selected: controller.selected?.id == itinerary.id,
                title: Text(
                  itinerary.name.trim().isEmpty
                      ? 'Itinerario sin nombre'
                      : itinerary.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  [
                    itinerary.destination.trim().isEmpty
                        ? 'Destino sin indicar'
                        : itinerary.destination,
                    if (itinerary.budget != null)
                      'Presupuesto registrado: ${itinerary.budget!.toStringAsFixed(2)}',
                    if (itinerary.state != null) 'Estado: ${itinerary.state}',
                    switch (itinerary.generatedContentStatus) {
                      GeneratedContentStatus.missing =>
                        'Sin contenido generado. No disponible para simular.',
                      GeneratedContentStatus.incompatible =>
                        'Contenido generado incompatible con el optimizador.',
                      GeneratedContentStatus.compatible =>
                        'Contenido compatible con el optimizador.',
                    },
                  ].join('\n'),
                ),
                trailing: TextButton(
                  key: Key('select-itinerary-${itinerary.id}'),
                  onPressed: itinerary.canRequestSimulation
                      ? () => controller.selectItinerary(itinerary.id)
                      : null,
                  child: Text(
                    controller.selected?.id == itinerary.id
                        ? 'Elegido'
                        : 'Elegir',
                  ),
                ),
              ),
            ),
        if (controller.selected != null) ...[
          if (!travelCards)
            const Text(
              'Itinerario propio seleccionado.',
              key: Key('itinerary-selected'),
            ),
          TextButton(
            onPressed: () => controller.selectItinerary(null),
            child: const Text('Quitar selección'),
          ),
        ],
        const SizedBox(height: 12),
        if (!travelCards)
          const Text(
            'Para simular, elige un itinerario compatible e introduce un presupuesto válido. '
            'La simulación no guarda cambios.',
          ),
        const SizedBox(height: 12),
      ],
    ),
  );
}
