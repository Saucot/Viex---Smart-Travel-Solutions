import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'widgets/viex_ui.dart';

/// Figma 2:31. Registro visual, no crea usuarios en Supabase.
class SignUpView extends StatefulWidget {
  const SignUpView({super.key});

  @override
  State<SignUpView> createState() => _SignUpViewState();
}

class _SignUpViewState extends State<SignUpView> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _acceptedTerms = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _validate() {
    if (_formKey.currentState!.validate()) {
      if (!_acceptedTerms) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Acepta los términos para continuar.')),
        );
        return;
      }
      showPendingFeature(context, 'Registro con correo');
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
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Crear Cuenta', textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 28),
                    ViexField(
                      label: 'Nombre Completo', hint: 'Paola Mesta',
                      controller: _name, icon: Icons.person_outline,
                      iconAsset: 'assets/figma/icon_usuario.png',
                      validator: (s) => s == null || s.trim().isEmpty
                          ? 'Escribe tu nombre' : null,
                    ),
                    const SizedBox(height: 17),
                    ViexField(
                      label: 'Correo Electrónico', hint: 'ejemplo@correo.com',
                      controller: _email, icon: Icons.mail_outline,
                      iconAsset: 'assets/figma/icon_correo.png',
                      keyboardType: TextInputType.emailAddress,
                      validator: (s) => s != null && s.contains('@')
                          ? null : 'Ingresa un correo válido',
                    ),
                    const SizedBox(height: 17),
                    ViexField(
                      label: 'Contraseña', hint: 'Contraseña',
                      controller: _password, icon: Icons.lock_outline,
                      iconAsset: 'assets/figma/icon_contrasena.png',
                      obscureText: true,
                      validator: (s) => s != null && s.length >= 8
                          ? null : 'Mínimo 8 caracteres',
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _acceptedTerms,
                      onChanged: (v) => setState(() => _acceptedTerms = v ?? false),
                      title: const Text('Términos y Condiciones', style: TextStyle(fontSize: 14)),
                    ),
                    TextButton(onPressed: _validate, child: const Text('Validar formulario (sin registrar)')),
                    const SizedBox(height: 10),
                    Center(child: ViexSocialButton(
                      provider: 'Google', verb: 'Registrarse',
                      onPressed: () => showPendingFeature(context, 'Google Auth'),
                    )),
                    const SizedBox(height: 18),
                    Center(child: ViexSocialButton(
                      provider: 'Apple', verb: 'Registrarse',
                      onPressed: () => showPendingFeature(context, 'Apple Auth'),
                    )),
                    const SizedBox(height: 24),
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text('¿Ya tienes cuenta?'),
                        TextButton(onPressed: () => context.go('/iniciar-sesion'),
                            child: const Text('Iniciar sesión')),
                      ],
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () => context.go('/inicio'),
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
}
