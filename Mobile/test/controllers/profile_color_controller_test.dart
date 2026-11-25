import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:viex/controllers/profile_color_controller.dart';

import '../fixtures/profile_color_fixture.dart';

void main() {
  const alice = 'cuenta-a';
  const bob = 'cuenta-b';
  const guestKey = 'viex.profile.color.guest';

  test('recupera tonos de ambas cuentas y de invitado al reiniciar', () async {
    final storage = FakeProfilePreferences();
    final first = storage.newController();
    await first.select(alice, ProfileHeaderColor.mint);
    await first.select(bob, ProfileHeaderColor.rose);
    await first.select(null, ProfileHeaderColor.lavender);
    expect(storage.entries, {
      'viex.profile.color.account.$alice': 'mint',
      'viex.profile.color.account.$bob': 'rose',
      guestKey: 'lavender',
    });

    final restarted = storage.newController();
    expect(restarted.colorFor(alice), ProfileHeaderColor.sky);
    await Future.wait([
      restarted.load(alice),
      restarted.load(bob),
      restarted.load(null),
    ]);
    expect(restarted.colorFor(alice), ProfileHeaderColor.mint);
    expect(restarted.colorFor(bob), ProfileHeaderColor.rose);
    expect(restarted.colorFor(null), ProfileHeaderColor.lavender);
  });

  for (final invalid in ['tono-desconocido', 2]) {
    test('usa celeste si la preferencia es inválida ($invalid)', () async {
      final storage = FakeProfilePreferences()..entries[guestKey] = invalid;
      final colors = storage.newController();
      await colors.load(null);
      expect(colors.colorFor(null), ProfileHeaderColor.sky);

      await colors.select(null, ProfileHeaderColor.sand);
      expect(storage.entries[guestKey], 'sand');
    });
  }

  test('un fallo de lectura conserva el valor predeterminado', () async {
    final storage = FakeProfilePreferences(
      onRead: (_) async => throw StateError('lectura fallida'),
    );
    final colors = storage.newController();
    await colors.load(alice);
    expect(colors.colorFor(alice), ProfileHeaderColor.sky);
    expect(storage.entries, isEmpty);
  });

  test(
    'lo elegido se ve antes de guardar y prevalece sobre la lectura',
    () async {
      final pending = Completer<String?>();
      final storage = FakeProfilePreferences(onRead: (_) => pending.future);
      final colors = storage.newController();
      final load = colors.load(alice);
      final write = colors.select(alice, ProfileHeaderColor.mint);
      expect(colors.colorFor(alice), ProfileHeaderColor.mint);

      pending.complete('pearl');
      await Future.wait([load, write]);
      expect(colors.colorFor(alice), ProfileHeaderColor.mint);
      expect(storage.entries.values.single, 'mint');
    },
  );

  test(
    'un fallo de escritura deja el color visible y permite volver a elegir',
    () async {
      var fail = true;
      final storage = FakeProfilePreferences(
        beforeWrite: (_, _) async {
          if (fail) throw StateError('escritura fallida');
        },
      )..entries[guestKey] = 'pearl';
      final colors = storage.newController();
      await colors.load(null);
      await colors.select(null, ProfileHeaderColor.mint);
      expect(colors.colorFor(null), ProfileHeaderColor.mint);
      expect(storage.entries[guestKey], 'pearl');

      fail = false;
      await colors.select(null, ProfileHeaderColor.rose);
      expect(storage.entries[guestKey], 'rose');
    },
  );

  test('selecciones rápidas se guardan en orden por cuenta', () async {
    final firstWrite = Completer<void>();
    final started = <String>[];
    final storage = FakeProfilePreferences(
      beforeWrite: (_, value) async {
        started.add(value);
        if (value == 'mint') await firstWrite.future;
      },
    );
    final colors = storage.newController();
    final mint = colors.select(alice, ProfileHeaderColor.mint);
    final rose = colors.select(alice, ProfileHeaderColor.rose);
    await colors.select(bob, ProfileHeaderColor.pearl);
    expect(colors.colorFor(alice), ProfileHeaderColor.rose);
    expect(started, ['mint', 'pearl']);

    firstWrite.complete();
    await Future.wait([mint, rose]);
    final restarted = storage.newController();
    await restarted.load(alice);
    expect(restarted.colorFor(alice), ProfileHeaderColor.rose);
    expect(started, ['mint', 'pearl', 'rose']);
  });
}
