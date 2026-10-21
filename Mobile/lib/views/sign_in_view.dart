import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'widgets/viex_ui.dart';

/// Figma 39:4. Formulario visual; la autenticación real no está conectada.
class SignInView extends StatefulWidget {
  const SignInView({super.key});

  @override
  State<SignInView> createState() => _SignInViewState();
}

class _SignInViewState extends State<SignInView> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _validate() {
    if (_formKey.currentState!.validate()) {
      showPendingFeature(context, 'Inicio de sesión con correo');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(leading: IconButton(
        icon: const Icon(Icons.arrow_back),
        onPressed: () => context.go('/bienvenida'),
      )),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Iniciar Sesión',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 56),
                    ViexField(
                      label: 'Correo Electrónico',
                      hint: 'ejemplo@correo.com',
                      icon: Icons.mail_outline,
                      iconAsset: 'assets/figma/icon_correo.png',
                      keyboardType: TextInputType.emailAddress,
                      controller: _email,
                      validator: (s) => s != null && s.contains('@')
                          ? null : 'Ingresa un correo válido',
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
                          ? null : 'Ingresa una contraseña',
                    ),
                    const SizedBox(height: 26),
                    TextButton(onPressed: _validate, child: const Text('Validar formulario (sin autenticar)')),
                    const SizedBox(height: 8),
                    Center(child: ViexSocialButton(
                      provider: 'Google', verb: 'Iniciar',
                      onPressed: () => showPendingFeature(context, 'Google Auth'),
                    )),
                    const SizedBox(height: 20),
                    Center(child: ViexSocialButton(
                      provider: 'Apple', verb: 'Iniciar',
                      onPressed: () => showPendingFeature(context, 'Apple Auth'),
                    )),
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
                      onPressed: () => context.go('/inicio'),
                      child: const Text('Ver demostración sin iniciar sesión'),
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
}
