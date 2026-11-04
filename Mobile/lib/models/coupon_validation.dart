enum CouponValidationStatus {
  valid('valido'),
  invalid('invalido'),
  expired('expirado'),
  inactive('inactivo'),
  alreadyUsed('ya_utilizado');

  const CouponValidationStatus(this.wireValue);
  final String wireValue;
}

/// Resultado de consulta: no representa un canje ni garantiza vigencia futura.
class CouponValidation {
  const CouponValidation._({
    required this.status,
    this.couponId,
    this.merchantId,
    this.title,
    this.description,
    this.expiresAt,
    this.message,
  });

  final CouponValidationStatus status;
  final String? couponId;
  final String? merchantId;
  final String? title;
  final String? description;
  final DateTime? expiresAt;
  final String? message;

  bool get isValid => status == CouponValidationStatus.valid;

  factory CouponValidation.fromJson(Object? json) {
    if (json is! Map<String, dynamic>) {
      throw const FormatException('La validación no es un objeto JSON.');
    }
    final state = json['estado'];
    final matches = CouponValidationStatus.values.where(
      (value) => value.wireValue == state,
    );
    if (matches.isEmpty) {
      throw const FormatException('El estado de validación no es reconocido.');
    }

    String? optionalText(String key) {
      final value = json[key];
      if (value == null) return null;
      if (value is! String) {
        throw const FormatException(
          'Los metadatos de validación no son válidos.',
        );
      }
      return value;
    }

    final expiration = optionalText('fecha_expiracion');
    final expiresAt = expiration == null ? null : DateTime.tryParse(expiration);
    if (expiration != null && expiresAt == null) {
      throw const FormatException('La fecha de expiración no es válida.');
    }
    return CouponValidation._(
      status: matches.single,
      couponId: optionalText('cupon_id'),
      merchantId: optionalText('comercio_id'),
      title: optionalText('titulo'),
      description: optionalText('descripcion'),
      expiresAt: expiresAt?.toUtc(),
      message: optionalText('mensaje'),
    );
  }
}
