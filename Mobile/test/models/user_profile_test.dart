import 'package:flutter_test/flutter_test.dart';
import 'package:viex/models/user_profile.dart';

import '../fixtures/auth_fixture.dart';

void main() {
  test('nombre compuesto, apellidos compuestos e iniciales Unicode', () {
    final profile = UserProfile.fromJson(
      profileFixture()
        ..['nombre'] = '  E\u0301lodie   Anne '
        ..['apellidos'] = '  D’Ávila-López   de la Cruz ',
    );
    expect(profile.firstName, 'E\u0301lodie');
    expect(profile.fullName, 'E\u0301lodie Anne D’Ávila-López de la Cruz');
    expect(profile.initials, 'E\u0301D');
  });

  test('perfil antiguo conserva iniciales sin deducir apellidos', () {
    for (final lastNames in [null, '  ']) {
      final profile = UserProfile.fromJson(
        profileFixture()
          ..['nombre'] = '  Alex  Daniel   Moreno García '
          ..['apellidos'] = lastNames,
      );
      expect(profile.lastNames, isNull);
      expect(profile.firstName, 'Alex');
      expect(profile.fullName, 'Alex Daniel Moreno García');
      expect(profile.initials, 'AG');
    }
  });

  test('apellidos de tipo incorrecto producen un error seguro', () {
    expect(
      () => UserProfile.fromJson(profileFixture()..['apellidos'] = 42),
      throwsFormatException,
    );
  });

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
