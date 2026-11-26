import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../controllers/auth_controller.dart';

/// Quita las pantallas del formulario y vuelve a la sección previa, si existe.
void finishAuthNavigation(BuildContext context, AuthController auth) {
  final profile = auth.confirmedProfile;
  if (profile == null) return;
  final revision = auth.sessionRevision;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!context.mounted ||
        ModalRoute.of(context)?.isCurrent != true ||
        auth.sessionRevision != revision ||
        auth.confirmedProfile != profile) {
      return;
    }
    final router = GoRouter.of(context);
    var destination = router.routerDelegate.currentConfiguration;
    const authPaths = {'/bienvenida', '/registro', '/iniciar-sesion'};
    while (destination.matches.isNotEmpty &&
        authPaths.contains(destination.last.matchedLocation)) {
      destination = destination.remove(destination.last);
    }

    if (destination.matches.isEmpty) {
      router.go('/inicio');
    } else {
      router.restore(destination);
    }
  });
  WidgetsBinding.instance.ensureVisualUpdate();
}
