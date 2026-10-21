import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'widgets/viex_ui.dart';

/// Figma 2:3. La navegación es local, sin autenticación.
class WelcomeView extends StatelessWidget {
  const WelcomeView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          return Container(
            width: double.infinity,
            height: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.white, Colors.white, Color(0xFF9DC8E6), Color(0xFF0067BB)],
                stops: [0, 0.31, 0.59, 1],
              ),
            ),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  children: [
                    SizedBox(height: constraints.maxHeight * 0.33),
                    const Text(
                      'Descubre experiencias auténticas cerca de ti',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 34,
                        height: 1.15,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF0078D4),
                      ),
                    ),
                    const Spacer(),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 290),
                      child: Column(
                        children: [
                          ViexPillButton(
                            label: 'Crear Cuenta',
                            onPressed: () => context.go('/registro'),
                          ),
                          const SizedBox(height: 16),
                          ViexPillButton(
                            label: 'Iniciar Sesión',
                            background: const Color(0x88D9D9D9),
                            borderColor: Colors.white70,
                            onPressed: () => context.go('/iniciar-sesion'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 44),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
