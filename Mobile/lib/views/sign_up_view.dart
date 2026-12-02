import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../controllers/auth_controller.dart';
import '../services/supabase_auth_service.dart';
import 'widgets/auth_navigation.dart';
import 'widgets/natural_ui.dart';
import 'widgets/viex_ui.dart';

/// Valida el formulario local. La creación de cuenta requiere el contrato de alta.
class SignUpView extends StatefulWidget {
  const SignUpView({
    super.key,
    required this.auth,
    this.returnToSignIn = false,
  });
  final AuthController auth;
  final bool returnToSignIn;

  @override
  State<SignUpView> createState() => _SignUpViewState();
}

class _SignUpViewState extends State<SignUpView> {
  final _form = GlobalKey<FormState>();
  final _firstNames = TextEditingController();
  final _lastNames = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _acceptedTerms = false;
  bool _showPassword = false;
  bool _showConfirmation = false;
  String? _message;
  String? _pendingEmail;
  int? _pendingRevision;
  static const _minimumPasswordLength = 8;
  static const _configurationError = AuthServiceException(
    AuthFailure.configuration,
  );
  static const _googleConfigurationError = AuthServiceException(
    AuthFailure.googleConfiguration,
  );

  String? _travelerMessage(String? raw) {
    if (raw == _configurationError.message) {
      return 'El registro no está disponible en este momento. '
          'Inténtalo más tarde.';
    }
    if (raw == _googleConfigurationError.message) {
      return 'El acceso con Google no está disponible en este momento. '
          'Puedes crear tu cuenta con correo o intentarlo más tarde.';
    }
    return raw;
  }

  @override
  void dispose() {
    _firstNames.dispose();
    _lastNames.dispose();
    _email.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  String? _nameError(String? value) {
    final name = value?.trim() ?? '';
    return name.isEmpty
        ? 'Completa este campo'
        : name.runes.length > 100
        ? 'Usa hasta 100 caracteres'
        : null;
  }

  Future<void> _register() async {
    final auth = widget.auth;
    if (auth.isLoading || auth.user != null) return;
    final valid = _form.currentState!.validate();
    setState(
      () => _message = valid && !_acceptedTerms
          ? 'Acepta los términos para continuar.'
          : null,
    );
    if (!valid || !_acceptedTerms) return;

    FocusScope.of(context).unfocus();
    final email = _email.text.trim();
    final result = await auth.signUp(
      email: email,
      password: _password.text,
      name: _firstNames.text,
      lastNames: _lastNames.text,
    );
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    switch (result) {
      case RegistrationResult.confirmationPending:
        _password.clear();
        _confirmation.clear();
        setState(() {
          _pendingEmail = email;
          _pendingRevision = auth.sessionRevision;
        });
      case RegistrationResult.authenticated:
        _password.clear();
        _confirmation.clear();
        _openHome();
      case RegistrationResult.failed:
        if (auth.user != null) {
          _password.clear();
          _confirmation.clear();
        }
        setState(() => _message = _travelerMessage(auth.message));
      case RegistrationResult.discarded:
        break;
    }
  }

  Future<void> _registerWithGoogle() async {
    final auth = widget.auth;
    if (auth.isLoading || auth.user != null) return;
    if (!_acceptedTerms) {
      setState(() => _message = 'Acepta los términos para continuar.');
      return;
    }
    setState(() => _message = null);
    FocusScope.of(context).unfocus();
    final result = await auth.signInWithGoogle();
    if (kDebugMode &&
        (auth.message == _configurationError.message ||
            auth.message == _googleConfigurationError.message)) {
      debugPrint('VIEX Auth [configuration]: ${auth.message}');
    }
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    switch (result) {
      case RegistrationResult.authenticated:
        _password.clear();
        _confirmation.clear();
        _openHome();
      case RegistrationResult.failed:
        if (auth.user != null) {
          _password.clear();
          _confirmation.clear();
        }
        setState(() => _message = _travelerMessage(auth.message));
      case RegistrationResult.confirmationPending:
      case RegistrationResult.discarded:
        break;
    }
  }

  void _openHome() {
    finishAuthNavigation(context, widget.auth);
  }

  void _openSignIn() {
    if (widget.returnToSignIn && context.canPop()) {
      context.pop();
    } else if (context.canPop()) {
      context.pushReplacement('/iniciar-sesion');
    } else {
      context.go('/iniciar-sesion');
    }
  }

  Widget _confirmationNotice(BuildContext context, String email) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Icon(
        Icons.mark_email_unread_outlined,
        color: ViexPalette.blue,
        size: 48,
      ),
      const SizedBox(height: 16),
      Text(
        'Confirma tu correo',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.headlineMedium,
      ),
      const SizedBox(height: 16),
      NaturalCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(email, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            const Text(
              'Si recibes un enlace de confirmación, ábrelo y después inicia sesión en VIEX. '
              'Revisa también el correo no deseado. Si ya confirmaste el correo, puedes iniciar sesión.',
            ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      FilledButton(
        onPressed: _openSignIn,
        child: const Text('Ir a iniciar sesión'),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.auth,
    builder: (context, _) => _buildRegistration(context),
  );

  Widget _buildRegistration(BuildContext context) {
    final auth = widget.auth;
    final pending = _pendingRevision == auth.sessionRevision
        ? _pendingEmail
        : null;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Volver',
          icon: const Icon(Icons.arrow_back),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/bienvenida'),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 510),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: pending != null
                  ? _confirmationNotice(context, pending)
                  : _registrationForm(context),
            ),
          ),
        ),
      ),
    );
  }

  Widget _registrationForm(BuildContext context) {
    final auth = widget.auth;
    final busy = auth.isLoading;
    final enabled = !busy && auth.user == null;
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Crear Cuenta',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 12),
          const NaturalCard(
            child: Text(
              'Crea tu cuenta con un correo al que tengas acceso. Antes de iniciar sesión, se te puede pedir confirmar el correo.',
            ),
          ),
          const SizedBox(height: 18),
          ViexField(
            label: 'Nombre(s)',
            hint: 'Tus nombres',
            controller: _firstNames,
            enabled: enabled,
            validator: _nameError,
          ),
          const SizedBox(height: 14),
          ViexField(
            label: 'Apellido(s)',
            hint: 'Tus apellidos',
            controller: _lastNames,
            enabled: enabled,
            validator: _nameError,
          ),
          const SizedBox(height: 14),
          ViexField(
            label: 'Correo Electrónico',
            hint: 'correo@ejemplo.com',
            controller: _email,
            enabled: enabled,
            icon: Icons.mail_outline,
            keyboardType: TextInputType.emailAddress,
            validator: (value) =>
                RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                    .hasMatch(value?.trim() ?? '')
                ? null
                : 'Ingresa un correo válido',
          ),
          const SizedBox(height: 14),
          ViexField(
            label: 'Contraseña',
            hint: 'Al menos $_minimumPasswordLength caracteres',
            controller: _password,
            icon: Icons.lock_outline,
            enabled: enabled,
            obscureText: !_showPassword,
            suffixIcon: ViexPasswordVisibilityButton(
              show: _showPassword,
              label: 'contraseña',
              onPressed: enabled
                  ? () => setState(() => _showPassword = !_showPassword)
                  : null,
            ),
            validator: (value) => (value?.length ?? 0) >= _minimumPasswordLength
                ? null
                : 'Mínimo $_minimumPasswordLength caracteres',
          ),
          const SizedBox(height: 14),
          ViexField(
            label: 'Confirmar contraseña',
            hint: 'Repite tu contraseña',
            controller: _confirmation,
            icon: Icons.lock_outline,
            enabled: enabled,
            obscureText: !_showConfirmation,
            suffixIcon: ViexPasswordVisibilityButton(
              show: _showConfirmation,
              label: 'confirmación',
              onPressed: enabled
                  ? () => setState(() => _showConfirmation = !_showConfirmation)
                  : null,
            ),
            validator: (value) =>
                value != null && value.isNotEmpty && value == _password.text
                ? null
                : 'Las contraseñas deben coincidir',
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _acceptedTerms,
            onChanged: enabled
                ? (value) => setState(() => _acceptedTerms = value ?? false)
                : null,
            title: const Text('Términos y condiciones'),
          ),
          FilledButton(
            onPressed: enabled ? _register : null,
            child: Text(busy ? 'Registrando…' : 'Crear cuenta'),
          ),
          const SizedBox(height: 14),
          const ViexAuthDivider(),
          const SizedBox(height: 14),
          ViexGoogleButton(
            label: 'Registrarse con Google',
            onPressed: enabled ? _registerWithGoogle : null,
          ),
          if (busy) const Center(child: CircularProgressIndicator()),
          if (_message case final String message)
            Semantics(
              liveRegion: true,
              child: Text(
                message,
                key: const Key('registration-message'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (auth.canRetryProfile)
            TextButton(
              onPressed: () async {
                await auth.retryProfile();
                if (mounted) {
                  setState(() => _message = auth.message);
                  _openHome();
                }
              },
              child: const Text('Reintentar consulta del perfil'),
            ),
          TextButton(
            onPressed: busy ? null : _openSignIn,
            child: const Text('Ya tengo cuenta'),
          ),
          OutlinedButton(
            onPressed: busy
                ? null
                : () async {
                    await auth.signOut();
                    if (context.mounted) context.go('/inicio');
                  },
            child: const Text('Ver demostración sin crear cuenta'),
          ),
        ],
      ),
    );
  }
}
