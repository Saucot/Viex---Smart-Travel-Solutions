import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'widgets/viex_ui.dart';

class WelcomeView extends StatelessWidget {
  const WelcomeView({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: ViexPalette.ivory,
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 550),
          child: ListView(
            padding: const EdgeInsets.all(24),
            shrinkWrap: true,
            children: [
              Text(
                'VIEX',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(color: ViexPalette.blueDeep),
              ),
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: const ViexExperienceImage(
                  asset: 'assets/figma/hiking.png',
                  height: 176,
                ),
              ),
              const SizedBox(height: 22),
              Text(
                'Descubre experiencias auténticas cerca de ti',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () => context.go('/registro'),
                child: const Text('Crear Cuenta'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () => context.go('/iniciar-sesion'),
                child: const Text('Iniciar Sesión'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
