import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../controllers/auth_controller.dart';
import '../services/supabase_auth_service.dart';
import 'widgets/auth_navigation.dart';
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
  bool _showPassword = false;

  static const _configurationError = AuthServiceException(
    AuthFailure.configuration,
  );
  static const _googleConfigurationError = AuthServiceException(
    AuthFailure.googleConfiguration,
  );

  // El controlador conserva el diagnóstico técnico; solo se adapta su presentación.
  String? get _travelerMessage {
    final message = widget.controller.message;
    if (message == _configurationError.message) {
      return 'El inicio de sesión no está disponible en este momento. '
          'Inténtalo más tarde.';
    }
    if (message == _googleConfigurationError.message) {
      return 'El acceso con Google no está disponible en este momento. '
          'Puedes iniciar sesión con correo o intentarlo más tarde.';
    }
    return message;
  }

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
    _logConfigurationDiagnostic();
    if (!mounted) return;
    _password.clear();
    _showPassword = false;
    _openAfterAuthentication();
  }

  Future<void> _signInWithGoogle() async {
    if (widget.controller.isLoading) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Términos y condiciones'),
        content: const Text(
          'Al continuar con Google, si aún no tienes una cuenta en VIEX '
          'se creará una con tu correo. Confirma que aceptas los Términos y '
          'condiciones para continuar.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Aceptar y continuar'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted || widget.controller.isLoading) return;
    FocusScope.of(context).unfocus();
    await widget.controller.signInWithGoogle();
    _logConfigurationDiagnostic();
    if (!mounted) return;
    _password.clear();
    _showPassword = false;
    _openAfterAuthentication();
  }

  void _logConfigurationDiagnostic() {
    if (!kDebugMode) return;
    final message = widget.controller.message;
    if (message == _configurationError.message ||
        message == _googleConfigurationError.message) {
      // Diagnóstico fijo, sin valores de configuración, identidad ni credenciales.
      debugPrint('VIEX Auth [configuration]: $message');
    }
  }

  void _openAfterAuthentication() {
    finishAuthNavigation(context, widget.controller);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () =>
                context.canPop() ? context.pop() : context.go('/bienvenida'),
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
                      Text(
                        'Iniciar Sesión',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 24),
                      ViexField(
                        label: 'Correo Electrónico',
                        hint: 'ejemplo@correo.com',
                        icon: Icons.mail_outline,
                        iconAsset: 'assets/figma/icon_correo.png',
                        keyboardType: TextInputType.emailAddress,
                        enabled: !widget.controller.isLoading,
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
                        obscureText: !_showPassword,
                        enabled: !widget.controller.isLoading,
                        suffixIcon: ViexPasswordVisibilityButton(
                          show: _showPassword,
                          label: 'contraseña',
                          onPressed: widget.controller.isLoading
                              ? null
                              : () => setState(
                                  () => _showPassword = !_showPassword,
                                ),
                        ),
                        controller: _password,
                        validator: (s) => s != null && s.isNotEmpty
                            ? null
                            : 'Ingresa una contraseña',
                      ),
                      const SizedBox(height: 26),
                      FilledButton(
                        onPressed: widget.controller.isLoading ? null : _signIn,
                        child: Text(
                          widget.controller.isLoading
                              ? 'Iniciando sesión…'
                              : 'Iniciar sesión',
                        ),
                      ),
                      const SizedBox(height: 16),
                      const ViexAuthDivider(),
                      const SizedBox(height: 16),
                      ViexGoogleButton(
                        label: 'Continuar con Google',
                        onPressed: widget.controller.isLoading
                            ? null
                            : _signInWithGoogle,
                      ),
                      if (widget.controller.isLoading)
                        const Center(child: CircularProgressIndicator()),
                      if (_travelerMessage != null)
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            _travelerMessage!,
                            textAlign: TextAlign.center,
                            key: const Key('auth-message'),
                          ),
                        ),
                      if (widget.controller.canRetryProfile)
                        TextButton(
                          onPressed: () async {
                            await widget.controller.retryProfile();
                            if (mounted) _openAfterAuthentication();
                          },
                          child: const Text('Reintentar consulta del perfil'),
                        ),
                      if (widget.controller.user != null)
                        TextButton(
                          onPressed: widget.controller.isLoading
                              ? null
                              : widget.controller.signOut,
                          child: const Text('Cerrar sesión'),
                        ),
                      const SizedBox(height: 8),
                      const SizedBox(height: 14),
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Text('¿Aún no tienes cuenta?'),
                          TextButton(
                            onPressed: widget.controller.isLoading
                                ? null
                                : () => context.push('/registro', extra: true),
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
