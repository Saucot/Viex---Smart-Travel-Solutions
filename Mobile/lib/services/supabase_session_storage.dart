import 'package:supabase_flutter/supabase_flutter.dart';

/// Ordena las escrituras del SDK para que el cierre de sesión pueda esperar
/// el borrado después de cualquier escritura de sesión previa.
class SupabaseSessionStorage extends SharedPreferencesLocalStorage {
  SupabaseSessionStorage({required super.persistSessionKey});

  Future<void> _latest = Future<void>.value();

  Future<void> get settled => _latest;

  Future<void> _enqueue(Future<void> Function() update) {
    return _latest = _latest.then(
      (_) => update(),
      onError: (Object _, StackTrace _) => update(),
    );
  }

  @override
  Future<void> persistSession(String persistSessionString) =>
      _enqueue(() => super.persistSession(persistSessionString));

  @override
  Future<void> removePersistedSession() =>
      _enqueue(super.removePersistedSession);
}
