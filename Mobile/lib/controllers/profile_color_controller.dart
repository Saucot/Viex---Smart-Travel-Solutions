import '../services/profile_color_preferences.dart';

// Los nombres de estas opciones también son sus identificadores persistidos.
enum ProfileHeaderColor { sky, lavender, mint, sand, rose, pearl }

/// Un identificador Auth nulo corresponde a la preferencia de invitado.
class ProfileColorController {
  ProfileColorController({ProfileColorPreferences? preferences})
    : _preferences = preferences ?? ProfileColorPreferences();

  final ProfileColorPreferences _preferences;
  final _colors = <String?, ProfileHeaderColor>{};
  final _reads = <String?, Future<void>>{};
  final _writes = <String?, Future<void>>{};

  ProfileHeaderColor colorFor(String? authId) =>
      _colors[authId] ?? ProfileHeaderColor.sky;

  Future<void> load(String? authId) => _reads.putIfAbsent(authId, () async {
    try {
      final saved = await _preferences.read(authId);
      _colors.putIfAbsent(
        authId,
        () =>
            ProfileHeaderColor.values.asNameMap()[saved] ??
            ProfileHeaderColor.sky,
      );
    } catch (_) {
      // Si el almacenamiento falla, se mantiene el estado en memoria.
    }
  });

  Future<void> select(String? authId, ProfileHeaderColor color) async {
    _colors[authId] = color;

    // Serializa los guardados de cada cuenta para conservar la última elección.
    final pending = _writes[authId] ?? Future<void>.value();
    final write = pending.then((_) async {
      try {
        await _preferences.write(authId, color.name);
      } catch (_) {
        // El color elegido sigue visible y la próxima selección puede guardarse.
      }
    });
    _writes[authId] = write;
    await write;
    if (identical(_writes[authId], write)) _writes.remove(authId);
  }
}
