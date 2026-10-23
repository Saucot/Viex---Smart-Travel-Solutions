import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_auth_service.dart';

/// Configuración pública: estos valores son extraíbles del APK, no son secretos.
class SupabaseAuthConfig {
  const SupabaseAuthConfig({required this.url, required this.publicKey});

  factory SupabaseAuthConfig.fromEnvironment() {
    const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
    return const SupabaseAuthConfig(
      url: String.fromEnvironment('SUPABASE_URL'),
      publicKey: key != '' ? key : String.fromEnvironment('SUPABASE_ANON_KEY'),
    );
  }

  final String url;
  final String publicKey;

  bool get isValid {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/') ||
        publicKey.trim() != publicKey ||
        publicKey.isEmpty ||
        RegExp(r'\s').hasMatch(publicKey)) {
      return false;
    }
    if (publicKey.startsWith('sb_publishable_')) {
      return publicKey.length > 'sb_publishable_'.length;
    }
    // Aceptar únicamente JWT anon; rechazar service_role y sesiones de usuario.
    try {
      final parts = publicKey.split('.');
      if (parts.length != 3) return false;
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      return payload is Map && payload['role'] == 'anon';
    } catch (_) {
      return false;
    }
  }
}

/// Sin restauración de sesión ni callbacks OAuth. Refresh solo en memoria.
const viexAuthOptions = FlutterAuthClientOptions(
  persistSession: false,
  localStorage: EmptyLocalStorage(),
  detectSessionInUri: false,
);

Future<AuthService> initializeViexAuth(SupabaseAuthConfig config) async {
  if (!config.isValid) return const UnavailableAuthService();
  try {
    final supabase = await Supabase.initialize(
      url: config.url.replaceFirst(RegExp(r'/$'), ''),
      publishableKey: config.publicKey,
      authOptions: viexAuthOptions,
      debug: false,
    );
    return SupabaseAuthService(supabase.client);
  } catch (_) {
    // No imprimir la configuración ni excepciones que puedan contener claves.
    return const UnavailableAuthService();
  }
}
