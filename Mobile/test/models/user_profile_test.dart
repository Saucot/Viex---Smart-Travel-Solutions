import 'package:flutter_test/flutter_test.dart';
import 'package:viex/models/user_profile.dart';

import '../fixtures/auth_fixture.dart';

void main() {
  test('perfil conserva separados el ID propio y el ID de Auth', () {
    final profile = UserProfile.fromJson(profileFixture());
    expect(profile.id, testProfileId);
    expect(profile.authId, testAuthId);
    expect(profile.email, 'test@example.invalid');
  });

  for (final key in ['id', 'auth_id', 'nombre', 'email']) {
    test(
      'perfil rechaza $key ausente o de tipo incorrecto sin exponer datos',
      () {
        for (final value in [
          null,
          1,
          '',
          <String, Object>{'secret': 'test-only'},
        ]) {
          final json = profileFixture()..[key] = value;
          expect(
            () => UserProfile.fromJson(json),
            throwsA(
              isA<FormatException>().having(
                (e) => e.toString(),
                'sin datos',
                isNot(contains('test-only')),
              ),
            ),
          );
        }
      },
    );
  }

  test(
    'representaciones de identidad y perfil no incluyen tokens o contraseñas',
    () {
      final json = profileFixture()
        ..['access_token'] = 'test-only-token'
        ..['password'] = 'test-only-password';
      final profile = UserProfile.fromJson(json);
      expect(profile.toString(), isNot(contains('test-only')));
      expect(testAuthUser.toString(), isNot(contains('test-only')));
    },
  );
}
