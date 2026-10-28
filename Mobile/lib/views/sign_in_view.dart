import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../controllers/auth_controller.dart';
import '../services/supabase_auth_service.dart';
import 'widgets/viex_ui.dart';

/// Figma 39:4. Login real por correo; demostración separada de la sesión.
class SignInView extends StatefulWidget {
  const SignInView({super.key, required this.controller});

  final AuthController controller;

  @override
  State<SignInView> createState() => _SignInViewState();
}

class _SignInViewState extends State<SignInView> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();

  static const _configurationError = AuthServiceException(
    AuthFailure.configuration,
  );

  // El controlador conserva el diagnóstico técnico; solo se adapta su presentación.
  String? get _travelerMessage =>
      widget.controller.message == _configurationError.message
      ? 'El inicio de sesión no está disponible en este momento. '
            'Inténtalo más tarde.'
      : widget.controller.message;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (widget.controller.isLoading || !_formKey.currentState!.validate()) {
      return;
    }
    await widget.controller.signIn(
      email: _email.text,
      password: _password.text,
    );
    if (kDebugMode &&
        widget.controller.message == _configurationError.message) {
      // Diagnóstico fijo, sin valores de configuración, identidad ni credenciales.
      debugPrint('VIEX Auth [configuration]: ${_configurationError.message}');
    }
    if (!mounted) return;
    _password.clear();
    if (GoRouter.of(context).routeInformationProvider.value.uri.path ==
            '/iniciar-sesion' &&
        widget.controller.status == AuthStatus.authenticated &&
        widget.controller.profile != null) {
      context.go('/inicio');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.go('/bienvenida'),
          ),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 16,
                ),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Iniciar Sesión',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 56),
                      ViexField(
                        label: 'Correo Electrónico',
                        hint: 'ejemplo@correo.com',
                        icon: Icons.mail_outline,
                        iconAsset: 'assets/figma/icon_correo.png',
                        keyboardType: TextInputType.emailAddress,
                        controller: _email,
                        validator: (s) => s != null && s.contains('@')
                            ? null
                            : 'Ingresa un correo válido',
                      ),
                      const SizedBox(height: 28),
                      ViexField(
                        label: 'Contraseña',
                        hint: 'Contraseña',
                        icon: Icons.lock_outline,
                        iconAsset: 'assets/figma/icon_contrasena.png',
                        obscureText: true,
                        controller: _password,
                        validator: (s) => s != null && s.isNotEmpty
                            ? null
                            : 'Ingresa una contraseña',
                      ),
                      const SizedBox(height: 26),
                      TextButton(
                        onPressed: widget.controller.isLoading ? null : _signIn,
                        child: Text(
                          widget.controller.isLoading
                              ? 'Iniciando sesión…'
                              : 'Iniciar sesión con correo',
                        ),
                      ),
                      if (widget.controller.isLoading)
                        const Center(child: CircularProgressIndicator()),
                      if (_travelerMessage != null)
                        Text(
                          _travelerMessage!,
                          textAlign: TextAlign.center,
                          key: const Key('auth-message'),
                        ),
                      if (widget.controller.user != null)
                        TextButton(
                          onPressed: widget.controller.isLoading
                              ? null
                              : widget.controller.signOut,
                          child: const Text('Cerrar sesión'),
                        ),
                      const SizedBox(height: 8),
                      Center(
                        child: ViexSocialButton(
                          provider: 'Google',
                          verb: 'Iniciar',
                          onPressed: () =>
                              showPendingFeature(context, 'Google Auth'),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Center(
                        child: ViexSocialButton(
                          provider: 'Apple',
                          verb: 'Iniciar',
                          onPressed: () =>
                              showPendingFeature(context, 'Apple Auth'),
                        ),
                      ),
                      const SizedBox(height: 35),
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Text('¿Aún no tienes cuenta?'),
                          TextButton(
                            onPressed: () => context.go('/registro'),
                            child: const Text('Registrarse'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      OutlinedButton(
                        onPressed: widget.controller.isLoading
                            ? null
                            : () async {
                                // La demostración no conserva una identidad autenticada.
                                await widget.controller.signOut();
                                if (context.mounted) context.go('/inicio');
                              },
                        child: const Text(
                          'Ver demostración sin iniciar sesión',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
