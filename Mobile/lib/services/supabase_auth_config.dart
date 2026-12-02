import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'google_identity_provider.dart';
import 'supabase_auth_service.dart';
import 'supabase_session_storage.dart';

/// Configuración pública: estos valores son extraíbles del APK, no son secretos.
class SupabaseAuthConfig {
  const SupabaseAuthConfig({
    required this.url,
    required this.publicKey,
    this.googleWebClientId = '',
  });

  factory SupabaseAuthConfig.fromEnvironment() {
    const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
    return const SupabaseAuthConfig(
      url: String.fromEnvironment('SUPABASE_URL'),
      publicKey: key != '' ? key : String.fromEnvironment('SUPABASE_ANON_KEY'),
      googleWebClientId: String.fromEnvironment('GOOGLE_WEB_CLIENT_ID'),
    );
  }

  final String url;
  final String publicKey;
  final String googleWebClientId;

  bool get hasValidGoogleWebClientId {
    const suffix = '.apps.googleusercontent.com';
    return googleWebClientId.isNotEmpty &&
        googleWebClientId.trim() == googleWebClientId &&
        !RegExp(r'\s').hasMatch(googleWebClientId) &&
        !googleWebClientId.startsWith('GOCSPX-') &&
        googleWebClientId.endsWith(suffix) &&
        googleWebClientId.length > suffix.length;
  }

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

/// El SDK conserva la sesión local. La confirmación de correo sigue en el navegador.
const viexAuthOptions = FlutterAuthClientOptions(
  persistSession: true,
  detectSessionInUri: false,
);

Future<AuthService> initializeViexAuth(
  SupabaseAuthConfig config, {
  http.Client? httpClient,
  GoogleIdentityProvider? googleIdentityProvider,
}) async {
  if (!config.isValid) return const UnavailableAuthService();
  try {
    final url = config.url.replaceFirst(RegExp(r'/$'), '');
    final project = Uri.parse(url).host.split('.').first;
    final storage = SupabaseSessionStorage(
      persistSessionKey: 'sb-$project-auth-token',
    );
    final supabase = await Supabase.initialize(
      url: url,
      publishableKey: config.publicKey,
      authOptions: viexAuthOptions.copyWith(localStorage: storage),
      httpClient: httpClient,
      debug: false,
    );
    final googleProvider =
        googleIdentityProvider ??
        (config.hasValidGoogleWebClientId
            ? NativeGoogleIdentityProvider(
                serverClientId: config.googleWebClientId,
              )
            : const UnavailableGoogleIdentityProvider());
    return SupabaseAuthService(
      supabase.client,
      storage,
      googleProvider,
    );
  } catch (_) {
    // No imprimir la configuración ni excepciones que puedan contener claves.
    return const UnavailableAuthService();
  }
}
