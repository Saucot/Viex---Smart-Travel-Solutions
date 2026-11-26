import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../controllers/auth_controller.dart';
import 'widgets/auth_navigation.dart';
import 'widgets/viex_ui.dart';

class WelcomeView extends StatelessWidget {
  const WelcomeView({super.key, required this.auth});

  final AuthController auth;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: auth,
    builder: (context, _) {
      final restored = auth.restoringAtStartup && auth.confirmedProfile != null;
      if (restored) {
        finishAuthNavigation(context, auth);
      }
      final waiting = auth.restoringAtStartup && (auth.isLoading || restored);
      final canRetry =
          auth.restoringAtStartup &&
          (auth.canRetryRestoration || auth.canRetryProfile);
      return _content(context, waiting: waiting, canRetry: canRetry);
    },
  );

  Widget _content(
    BuildContext context, {
    required bool waiting,
    required bool canRetry,
  }) => Scaffold(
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
              if (waiting) ...[
                const Center(child: CircularProgressIndicator()),
                const SizedBox(height: 12),
                Text(
                  auth.status == AuthStatus.restoring
                      ? 'Restaurando tu sesión…'
                      : 'Comprobando tu perfil…',
                  textAlign: TextAlign.center,
                ),
              ] else ...[
                if (auth.message case final String message) ...[
                  Text(message, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                ],
                if (canRetry) ...[
                  FilledButton(
                    onPressed: auth.canRetryRestoration
                        ? auth.retryRestoration
                        : auth.retryProfile,
                    child: Text(
                      auth.canRetryRestoration
                          ? 'Reintentar sesión'
                          : 'Reintentar consulta del perfil',
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () async {
                      await auth.signOut();
                      if (context.mounted) context.go('/inicio');
                    },
                    child: const Text('Continuar sin sesión'),
                  ),
                ] else ...[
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
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
