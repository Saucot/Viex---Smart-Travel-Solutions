import 'package:shared_preferences/shared_preferences.dart';

/// Persiste únicamente el identificador del tono para cada ámbito de Perfil.
class ProfileColorPreferences {
  ProfileColorPreferences([this._storage]);

  final SharedPreferencesAsync? _storage;
  late final _preferences = _storage ?? SharedPreferencesAsync();

  Future<String?> read(String? authId) => _preferences.getString(_key(authId));

  Future<void> write(String? authId, String color) =>
      _preferences.setString(_key(authId), color);

  String _key(String? authId) => authId == null
      ? 'viex.profile.color.guest'
      : 'viex.profile.color.account.$authId';
}
