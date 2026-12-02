import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../controllers/auth_controller.dart';
import 'widgets/demo_experience.dart';
import 'widgets/natural_ui.dart';
import 'widgets/viex_ui.dart';

class ExperienceDetailView extends StatelessWidget {
  const ExperienceDetailView({
    super.key,
    required this.experienceId,
    required this.auth,
  });
  final String experienceId;
  final AuthController auth;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Experiencia'),
      leading: IconButton(
        tooltip: 'Volver',
        icon: const Icon(Icons.arrow_back),
        onPressed: () =>
            context.canPop() ? context.pop() : context.go('/explorar'),
      ),
    ),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: auth,
        builder: (context, _) {
          final item = demoExperienceById(experienceId);
          final demo =
              !auth.isLoading &&
              auth.status == AuthStatus.unauthenticated &&
              auth.user == null;
          if (!demo || item == null) {
            return const Center(child: Text('Experiencia no disponible.'));
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: ViexExperienceImage(asset: item.imageAsset, height: 218),
              ),
              const SizedBox(height: 18),
              Text(
                item.title,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              Text('${item.category} · Demostración'),
              const SizedBox(height: 16),
              NaturalCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.description),
                    const SizedBox(height: 8),
                    Text('Precio ilustrativo: ${item.priceLabel}'),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: () => context.push('/itinerarios/crear'),
                icon: const Icon(Icons.map_outlined),
                label: const Text('Planificar un viaje'),
              ),
            ],
          );
        },
      ),
    ),
  );
}
