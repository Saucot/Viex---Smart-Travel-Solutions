import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'widgets/demo_experience.dart';
import 'widgets/viex_ui.dart';

/// Figma 39:6 representa Hiking. Otros ítems usan una ficha genérica de demo.
class ExperienceDetailView extends StatelessWidget {
  const ExperienceDetailView({super.key, required this.experienceId});
  final String experienceId;

  @override
  Widget build(BuildContext context) {
    final experience = demoExperienceById(experienceId);
    if (experience == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Experiencia no encontrada')),
      );
    }
    final isHiking = experience.id == 'hiking';
    return Scaffold(
      backgroundColor: Colors.white,
      bottomNavigationBar: const ViexBottomNav(active: 1),
      body: Stack(
        children: [
          SingleChildScrollView(
            child: Column(
              children: [
                SizedBox(
                  height: 305,
                  child: ViexExperienceImage(
                    asset: experience.imageAsset, height: 305,
                  ),
                ),
                Transform.translate(
                  offset: const Offset(0, -32),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(18, 18, 18, 32),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: Text(experience.title, textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900)),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            const Text('★★★★★',
                              style: TextStyle(color: Colors.orange, fontSize: 23)),
                            const SizedBox(width: 8),
                            const Text('5.0', style: TextStyle(fontWeight: FontWeight.bold)),
                            const Spacer(),
                            Text(experience.priceLabel,
                              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900)),
                          ],
                        ),
                        const SizedBox(height: 19),
                        ViexPillButton(
                          label: 'Reservar Ahora',
                          onPressed: () => showPendingFeature(context, 'Reservas'),
                        ),
                        const SizedBox(height: 19),
                        const Text('Qué incluye',
                            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 23)),
                        const SizedBox(height: 6),
                        Text(isHiking
                            ? 'Guía turístico para el momento del ascenso, hidratación, desayuno y atención médica en caso de ser necesario.'
                            : 'Información de servicios incluidos pendiente de integración.',
                          style: const TextStyle(fontSize: 14)),
                        const SizedBox(height: 18),
                        const Text('Itinerario',
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 23)),
                        const SizedBox(height: 7),
                        if (isHiking) ...[
                          const _ScheduleLine(icon: Icons.hiking,
                            text: 'Se inicia ascenso 4 am para esperar el amanecer...'),
                          const SizedBox(height: 10),
                          const _ScheduleLine(icon: Icons.terrain,
                            text: 'Se observa y toman fotografías desde la punta y se inicia el descenso 8 am'),
                        ] else
                          const Text('Itinerario detallado pendiente de integración.'),
                        const SizedBox(height: 16),
                        const Text('Reseñas',
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 23)),
                        const Text('Las reseñas reales todavía no están conectadas.',
                          style: TextStyle(color: ViexPalette.muted)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: CircleAvatar(
                backgroundColor: Colors.white,
                child: IconButton(
                  tooltip: 'Volver',
                  onPressed: () => context.go('/explorar'),
                  icon: const Icon(Icons.arrow_back, color: Colors.black),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScheduleLine extends StatelessWidget {
  const _ScheduleLine({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 27, color: ViexPalette.muted),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
      ],
    );
  }
}
