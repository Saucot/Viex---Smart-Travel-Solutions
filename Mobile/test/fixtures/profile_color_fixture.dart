import 'package:shared_preferences/shared_preferences.dart';
import 'package:viex/controllers/profile_color_controller.dart';
import 'package:viex/services/profile_color_preferences.dart';

class FakeProfilePreferences implements SharedPreferencesAsync {
  FakeProfilePreferences({this.onRead, this.beforeWrite});

  final entries = <String, Object>{};
  final Future<String?> Function(String)? onRead;
  final Future<void> Function(String, String)? beforeWrite;

  ProfileColorController newController() =>
      ProfileColorController(preferences: ProfileColorPreferences(this));

  @override
  Future<String?> getString(String key) async {
    final read = onRead;
    return read == null ? entries[key] as String? : read(key);
  }

  @override
  Future<void> setString(String key, String value) async {
    await beforeWrite?.call(key, value);
    entries[key] = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
