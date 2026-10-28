/// Identidad de Auth sin contraseña, access token ni refresh token.
class AuthUser {
  const AuthUser({required this.id, this.email});

  final String id;
  final String? email;
}

/// usuarios.id es el ID del perfil; no es auth.users.id.
class UserProfile {
  const UserProfile({
    required this.id,
    required this.authId,
    required this.name,
    required this.email,
  });

  final String id;
  final String authId;
  final String name;
  final String email;

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    String field(String key) {
      final value = json[key];
      if (value is! String || value.trim().isEmpty) {
        // No incluir la respuesta del servidor en la excepción.
        throw const FormatException('El perfil recibido no es válido.');
      }
      return value;
    }

    return UserProfile(
      id: field('id'),
      authId: field('auth_id'),
      name: field('nombre'),
      email: field('email'),
    );
  }
}
