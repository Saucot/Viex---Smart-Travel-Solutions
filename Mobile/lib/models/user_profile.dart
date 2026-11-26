import 'package:flutter/widgets.dart' show StringCharacters;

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
    this.lastNames,
  });

  final String id;
  final String authId;
  final String name;
  final String email;
  final String? lastNames;

  static final _whitespace = RegExp(r'\s+', unicode: true);

  static List<String> _words(String value) =>
      value.trim().split(_whitespace).where((word) => word.isNotEmpty).toList();

  String get firstName => _words(name).firstOrNull ?? '';

  String get fullName => _words('$name ${lastNames ?? ''}').join(' ');

  String get initials {
    final names = _words(name);
    if (names.isEmpty) return '';
    final surnames = _words(lastNames ?? '');
    final first = names.first.characters.first;
    final last = surnames.isNotEmpty
        ? surnames.first.characters.first
        : names.length > 1
        ? names.last.characters.first
        : '';
    return '$first$last'.toUpperCase();
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    String field(String key) {
      final value = json[key];
      if (value is! String || value.trim().isEmpty) {
        // No incluir la respuesta del servidor en la excepción.
        throw const FormatException('El perfil recibido no es válido.');
      }
      return value;
    }

    final lastNames = json['apellidos'];
    if (lastNames != null && lastNames is! String) {
      throw const FormatException('El perfil recibido no es válido.');
    }
    final trimmedLastNames = (lastNames as String?)?.trim();
    return UserProfile(
      id: field('id'),
      authId: field('auth_id'),
      name: field('nombre'),
      email: field('email'),
      lastNames: trimmedLastNames?.isEmpty == true ? null : trimmedLastNames,
    );
  }
}
