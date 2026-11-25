import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../controllers/auth_controller.dart';
import 'widgets/natural_ui.dart';
import 'widgets/viex_ui.dart';

/// Valida el formulario local. La creación de cuenta requiere el contrato de alta.
class SignUpView extends StatefulWidget {
  const SignUpView({super.key, required this.auth});
  final AuthController auth;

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
        : name.length > 100
        ? 'Usa hasta 100 caracteres'
        : null;
  }

  void _validate() {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _acceptedTerms
              ? 'Formulario válido. El registro de cuentas todavía no está disponible.'
              : 'Acepta los términos para continuar.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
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
          child: Form(
            key: _form,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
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
                      'El registro todavía no está disponible. Puedes revisar el formulario o explorar la demostración.',
                    ),
                  ),
                  const SizedBox(height: 18),
                  ViexField(
                    label: 'Nombre(s)',
                    hint: 'Tus nombres',
                    controller: _firstNames,
                    validator: _nameError,
                  ),
                  const SizedBox(height: 14),
                  ViexField(
                    label: 'Apellido(s)',
                    hint: 'Tus apellidos',
                    controller: _lastNames,
                    validator: _nameError,
                  ),
                  const SizedBox(height: 14),
                  ViexField(
                    label: 'Correo Electrónico',
                    hint: 'correo@ejemplo.com',
                    controller: _email,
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
                    hint: 'Al menos 8 caracteres',
                    controller: _password,
                    icon: Icons.lock_outline,
                    obscureText: true,
                    validator: (value) => (value?.length ?? 0) >= 8
                        ? null
                        : 'Mínimo 8 caracteres',
                  ),
                  const SizedBox(height: 14),
                  ViexField(
                    label: 'Confirmar contraseña',
                    hint: 'Repite tu contraseña',
                    controller: _confirmation,
                    icon: Icons.lock_outline,
                    obscureText: true,
                    validator: (value) =>
                        value != null &&
                            value.isNotEmpty &&
                            value == _password.text
                        ? null
                        : 'Las contraseñas deben coincidir',
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _acceptedTerms,
                    onChanged: (value) =>
                        setState(() => _acceptedTerms = value ?? false),
                    title: const Text('Términos y condiciones'),
                  ),
                  FilledButton(
                    onPressed: _validate,
                    child: const Text('Validar formulario'),
                  ),
                  TextButton(
                    onPressed: () => context.go('/iniciar-sesion'),
                    child: const Text('Ya tengo cuenta'),
                  ),
                  OutlinedButton(
                    onPressed: () async {
                      if (widget.auth.isLoading) return;
                      await widget.auth.signOut();
                      if (context.mounted) context.go('/inicio');
                    },
                    child: const Text('Ver demostración sin crear cuenta'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
