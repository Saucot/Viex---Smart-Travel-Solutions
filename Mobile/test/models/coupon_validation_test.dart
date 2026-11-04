import 'package:flutter_test/flutter_test.dart';
import 'package:viex/models/coupon_validation.dart';

void main() {
  test('cupón válido interpreta los metadatos confirmados', () {
    final result = CouponValidation.fromJson({
      'estado': 'valido',
      'cupon_id': 'coupon-test-only',
      'comercio_id': 'merchant-test-only',
      'titulo': 'Cupón de prueba',
      'descripcion': 'Datos simulados',
      'fecha_expiracion': '2026-12-01T14:00:00-06:00',
      'mensaje': 'Resultado de prueba',
    });
    expect(result.status, CouponValidationStatus.valid);
    expect(result.isValid, isTrue);
    expect(result.couponId, 'coupon-test-only');
    expect(result.merchantId, 'merchant-test-only');
    expect(result.title, 'Cupón de prueba');
    expect(result.description, 'Datos simulados');
    expect(result.expiresAt, DateTime.utc(2026, 12, 1, 20));
    expect(result.message, 'Resultado de prueba');
  });

  // Entradas literales del contrato de Cardiel, independientes del enum probado.
  const contractStates = {
    'valido': CouponValidationStatus.valid,
    'invalido': CouponValidationStatus.invalid,
    'expirado': CouponValidationStatus.expired,
    'inactivo': CouponValidationStatus.inactive,
    'ya_utilizado': CouponValidationStatus.alreadyUsed,
  };
  for (final entry in contractStates.entries) {
    test('${entry.key} no exige metadatos no garantizados', () {
      final result = CouponValidation.fromJson({'estado': entry.key});
      expect(result.status, entry.value);
      expect(result.isValid, entry.key == 'valido');
      expect(result.couponId, isNull);
      expect(result.merchantId, isNull);
      expect(result.title, isNull);
      expect(result.description, isNull);
      expect(result.expiresAt, isNull);
      expect(result.message, isNull);
    });
  }

  test('metadatos nulos se conservan como ausentes', () {
    final result = CouponValidation.fromJson({
      'estado': 'expirado',
      for (final key in [
        'cupon_id',
        'comercio_id',
        'titulo',
        'descripcion',
        'fecha_expiracion',
        'mensaje',
      ])
        key: null,
    });
    expect(result.status, CouponValidationStatus.expired);
    expect(result.expiresAt, isNull);
    expect(result.title, isNull);
  });

  for (final state in [
    null,
    1,
    true,
    '',
    'nuevo-estado',
    'desactivado',
    'VALIDO',
    ['valido'],
  ]) {
    test('rechaza estado desconocido o inválido: $state', () {
      expect(
        () => CouponValidation.fromJson({'estado': state}),
        throwsFormatException,
      );
    });
  }

  test('rechaza raíz inválida o estado ausente', () {
    for (final value in [null, [], 'valido', 1, <String, dynamic>{}]) {
      expect(() => CouponValidation.fromJson(value), throwsFormatException);
    }
  });

  for (final key in [
    'cupon_id',
    'comercio_id',
    'titulo',
    'descripcion',
    'fecha_expiracion',
    'mensaje',
  ]) {
    test('rechaza $key con tipo incorrecto sin exponer valores', () {
      expect(
        () => CouponValidation.fromJson({
          'estado': 'valido',
          key: {'dato': 'private-test-marker'},
        }),
        throwsA(
          isA<FormatException>().having(
            (e) => e.toString(),
            'sin datos',
            isNot(contains('private-test-marker')),
          ),
        ),
      );
    });
  }

  // Pendiente con Cardiel: confirmar el formato temporal obligatorio y su zona.
  // DateTime.tryParse normaliza fechas imposibles y admite fechas sin zona.
  // No se cambia el parser ni se fijan aquí reglas temporales aún no acordadas.
  test('rechaza fecha ilegible e ignora campos adicionales', () {
    expect(
      () => CouponValidation.fromJson({
        'estado': 'valido',
        'fecha_expiracion': 'no-fecha',
      }),
      throwsFormatException,
    );
    expect(
      CouponValidation.fromJson({
        'estado': 'ya_utilizado',
        'campo_futuro': true,
      }).status,
      CouponValidationStatus.alreadyUsed,
    );
  });
}
