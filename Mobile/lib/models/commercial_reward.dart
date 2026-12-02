import 'package:supabase_flutter/supabase_flutter.dart';

import 'commercial_place.dart';

DateTime? _parseUtcTimestamp(Object? raw) {
  if (raw == null) return null;
  if (raw is DateTime) return raw.toUtc();
  if (raw is! String) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  return DateTime.tryParse(trimmed)?.toUtc();
}

String? _normalizedText(Object? raw) {
  if (raw is! String) return null;
  final trimmed = raw.trim();
  return trimmed.isEmpty ? null : trimmed;
}

String? _validUuidOrNull(Object? raw) {
  if (raw is! String) return null;
  final trimmed = raw.trim();
  return CommercialPlace.isValidUuid(trimmed) ? trimmed : null;
}

/// Cupón elegible publicado por un comercio afiliado (`catalogo_cupones_elegibles`).
class CommercialCoupon {
  const CommercialCoupon({
    required this.id,
    required this.comercioId,
    required this.title,
    required this.description,
    required this.startsAt,
    required this.expiresAt,
    required this.requiresRiddle,
    required this.redemptionLimit,
  });

  final String id;
  final String comercioId;
  final String title;
  final String? description;
  final DateTime startsAt;
  final DateTime? expiresAt;
  final bool requiresRiddle;
  final int? redemptionLimit;

  static CommercialCoupon? fromRow(Map row) {
    final id = _validUuidOrNull(row['id']);
    final comercioId = _validUuidOrNull(row['comercio_id']);
    final title = _normalizedText(row['titulo']);
    final startsAt = _parseUtcTimestamp(row['fecha_inicio']);
    final requiresRiddle = row['requiere_acertijo'];
    if (id == null ||
        comercioId == null ||
        title == null ||
        startsAt == null ||
        requiresRiddle is! bool) {
      return null;
    }

    final rawDescription = row['descripcion'];
    if (rawDescription != null && rawDescription is! String) return null;
    final description = _normalizedText(rawDescription);

    final rawExpiresAt = row['fecha_expiracion'];
    final expiresAt = _parseUtcTimestamp(rawExpiresAt);
    if (rawExpiresAt != null && expiresAt == null) return null;

    final rawLimit = row['limite_canjes'];
    int? redemptionLimit;
    if (rawLimit != null) {
      if (rawLimit is! num ||
          !rawLimit.isFinite ||
          rawLimit < 0 ||
          rawLimit != rawLimit.truncate()) {
        return null;
      }
      redemptionLimit = rawLimit.toInt();
    }

    // Se ignoran intencionalmente `codigo_qr` y cualquier campo sensible.
    return CommercialCoupon(
      id: id,
      comercioId: comercioId,
      title: title,
      description: description,
      startsAt: startsAt,
      expiresAt: expiresAt,
      requiresRiddle: requiresRiddle,
      redemptionLimit: redemptionLimit,
    );
  }

  bool isExpiredAt(DateTime nowUtc) =>
      expiresAt != null && !nowUtc.toUtc().isBefore(expiresAt!);

  bool isNotStartedAt(DateTime nowUtc) => nowUtc.toUtc().isBefore(startsAt);

  bool isActiveAt(DateTime nowUtc) =>
      !isNotStartedAt(nowUtc) && !isExpiredAt(nowUtc);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CommercialCoupon &&
          id == other.id &&
          comercioId == other.comercioId &&
          title == other.title &&
          description == other.description &&
          startsAt == other.startsAt &&
          expiresAt == other.expiresAt &&
          requiresRiddle == other.requiresRiddle &&
          redemptionLimit == other.redemptionLimit;

  @override
  int get hashCode => Object.hash(
    id,
    comercioId,
    title,
    description,
    startsAt,
    expiresAt,
    requiresRiddle,
    redemptionLimit,
  );
}

enum UserCouponStatus { available, redeemed, expired }

/// Cupón obtenido por el turista (`mis_cupones`).
class UserCoupon {
  const UserCoupon({
    required this.tokenCanje,
    required this.couponId,
    required this.recordId,
    required this.comercioId,
    required this.comercioName,
    required this.title,
    required this.description,
    required this.obtainedAt,
    required this.startsAt,
    required this.expiresAt,
    required this.redeemedAt,
    required this.isRedeemed,
    required this.rawStatus,
  });

  final String tokenCanje;
  final String? couponId;
  final String? recordId;
  final String? comercioId;
  final String? comercioName;
  final String title;
  final String? description;
  final DateTime? obtainedAt;
  final DateTime? startsAt;
  final DateTime? expiresAt;
  final DateTime? redeemedAt;
  final bool isRedeemed;
  final String? rawStatus;

  String? get acquisitionId => recordId;

  static UserCoupon? fromRow(Map row) {
    // El token individual de canje debe provenir exclusivamente de `token_canje`.
    final tokenCanje = _validUuidOrNull(row['token_canje']);
    if (tokenCanje == null) return null;

    final rawCouponId = row['cupon_id'];
    final couponId = _validUuidOrNull(rawCouponId);
    if (rawCouponId != null && couponId == null) return null;

    final rawAcquisitionId =
        row['adquisicion_id'] ?? row['usuario_cupon_id'] ?? row['id'];
    final recordId = _validUuidOrNull(rawAcquisitionId);
    if (rawAcquisitionId != null && recordId == null) return null;

    if (couponId != null && recordId != null && couponId == recordId) {
      return null;
    }
    if (tokenCanje == couponId || tokenCanje == recordId) {
      return null;
    }

    final rawComercioId = row['comercio_id'];
    final comercioId = _validUuidOrNull(rawComercioId);
    if (rawComercioId != null && comercioId == null) return null;

    final comercioName =
        _normalizedText(row['comercio_nombre']) ??
        _normalizedText(row['nombre_comercio']);
    final title =
        _normalizedText(row['titulo']) ??
        _normalizedText(row['cupon_titulo']);
    if (title == null) return null;

    final rawDescription = row['descripcion'] ?? row['cupon_descripcion'];
    if (rawDescription != null && rawDescription is! String) return null;
    final description = _normalizedText(rawDescription);

    final rawObtainedAt =
        row['obtenido_at'] ??
        row['obtenido_en'] ??
        row['fecha_obtencion'] ??
        row['created_at'];
    final obtainedAt = _parseUtcTimestamp(rawObtainedAt);
    if (rawObtainedAt != null && obtainedAt == null) return null;

    final rawStartsAt = row['fecha_inicio'];
    final startsAt = _parseUtcTimestamp(rawStartsAt);
    if (rawStartsAt != null && startsAt == null) return null;

    final rawExpiresAt = row['fecha_expiracion'];
    final expiresAt = _parseUtcTimestamp(rawExpiresAt);
    if (rawExpiresAt != null && expiresAt == null) return null;

    final rawRedeemedAt =
        row['canjeado_at'] ?? row['canjeado_en'] ?? row['fecha_canje'];
    final redeemedAt = _parseUtcTimestamp(rawRedeemedAt);
    if (rawRedeemedAt != null && redeemedAt == null) return null;

    final rawStatus = _normalizedText(row['estado']);
    final normalizedStatus = rawStatus == null
        ? null
        : commercialSearchKey(rawStatus);
    final isRedeemed =
        row['canjeado'] == true ||
        row['fue_canjeado'] == true ||
        redeemedAt != null ||
        normalizedStatus == 'canjeado' ||
        normalizedStatus == 'utilizado' ||
        normalizedStatus == 'usado';

    return UserCoupon(
      tokenCanje: tokenCanje,
      couponId: couponId,
      recordId: recordId,
      comercioId: comercioId,
      comercioName: comercioName,
      title: title,
      description: description,
      obtainedAt: obtainedAt,
      startsAt: startsAt,
      expiresAt: expiresAt,
      redeemedAt: redeemedAt,
      isRedeemed: isRedeemed,
      rawStatus: rawStatus,
    );
  }

  UserCouponStatus statusAt(DateTime nowUtc) {
    if (isRedeemed) return UserCouponStatus.redeemed;
    final normalizedStatus = rawStatus == null
        ? null
        : commercialSearchKey(rawStatus!);
    if (normalizedStatus == 'vencido' ||
        normalizedStatus == 'expirado' ||
        (expiresAt != null && !nowUtc.toUtc().isBefore(expiresAt!))) {
      return UserCouponStatus.expired;
    }
    return UserCouponStatus.available;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UserCoupon &&
          tokenCanje == other.tokenCanje &&
          couponId == other.couponId &&
          recordId == other.recordId &&
          comercioId == other.comercioId &&
          comercioName == other.comercioName &&
          title == other.title &&
          description == other.description &&
          obtainedAt == other.obtainedAt &&
          startsAt == other.startsAt &&
          expiresAt == other.expiresAt &&
          redeemedAt == other.redeemedAt &&
          isRedeemed == other.isRedeemed &&
          rawStatus == other.rawStatus;

  @override
  int get hashCode => Object.hash(
    tokenCanje,
    couponId,
    recordId,
    comercioId,
    comercioName,
    title,
    description,
    obtainedAt,
    startsAt,
    expiresAt,
    redeemedAt,
    isRedeemed,
    rawStatus,
  );

  @override
  String toString() =>
      'UserCoupon(couponId: $couponId, comercioId: $comercioId, title: $title, isRedeemed: $isRedeemed)';
}

enum CommercialRewardErrorCode {
  noAutenticado,
  perfilNoEncontrado,
  ubicacionInvalida,
  precisionInsuficiente,
  ubicacionObsoleta,
  fueraDelRadio,
  cuponNoDisponible,
  cuponAgotado,
  ubicacionComercialNoDisponible,
  acertijoNoDisponible,
  respuestaRequerida,
  respuestaIncorrecta,
  session,
  permission,
  network,
  timeout,
  invalidResponse,
  unexpected,
}

/// Excepción segura para recompensas comerciales: nunca expone tokens ni payloads crudos.
class CommercialRewardException implements Exception {
  const CommercialRewardException(this.code);

  final CommercialRewardErrorCode code;

  static const _jwtErrors = {'PGRST301', 'PGRST302', 'PGRST303', '401'};
  static const _permissionErrors = {'42501', '403'};

  static const _remoteCodeMap = <String, CommercialRewardErrorCode>{
    'NO_AUTENTICADO': CommercialRewardErrorCode.noAutenticado,
    'PERFIL_NO_ENCONTRADO': CommercialRewardErrorCode.perfilNoEncontrado,
    'UBICACION_INVALIDA': CommercialRewardErrorCode.ubicacionInvalida,
    'PRECISION_INSUFICIENTE': CommercialRewardErrorCode.precisionInsuficiente,
    'UBICACION_OBSOLETA': CommercialRewardErrorCode.ubicacionObsoleta,
    'FUERA_DEL_RADIO': CommercialRewardErrorCode.fueraDelRadio,
    'CUPON_NO_DISPONIBLE': CommercialRewardErrorCode.cuponNoDisponible,
    'CUPON_AGOTADO': CommercialRewardErrorCode.cuponAgotado,
    'UBICACION_COMERCIAL_NO_DISPONIBLE':
        CommercialRewardErrorCode.ubicacionComercialNoDisponible,
    'ACERTIJO_NO_DISPONIBLE': CommercialRewardErrorCode.acertijoNoDisponible,
    'RESPUESTA_REQUERIDA': CommercialRewardErrorCode.respuestaRequerida,
    'RESPUESTA_INCORRECTA': CommercialRewardErrorCode.respuestaIncorrecta,
  };

  static final _remoteCodePattern = RegExp(
    '\\b(${_remoteCodeMap.keys.join('|')})\\b',
  );

  static CommercialRewardException fromPostgrest(PostgrestException exception) {
    final fields = [
      exception.message,
      exception.details?.toString(),
      exception.hint,
      exception.code,
    ];
    for (final field in fields) {
      if (field == null || field.isEmpty) continue;
      final match = _remoteCodePattern.firstMatch(field);
      if (match != null) {
        final mapped = _remoteCodeMap[match.group(1)!];
        if (mapped != null) return CommercialRewardException(mapped);
      }
    }
    if (_jwtErrors.contains(exception.code)) {
      return const CommercialRewardException(CommercialRewardErrorCode.session);
    }
    if (_permissionErrors.contains(exception.code)) {
      return const CommercialRewardException(
        CommercialRewardErrorCode.permission,
      );
    }
    return const CommercialRewardException(
      CommercialRewardErrorCode.unexpected,
    );
  }

  String get message => switch (code) {
    CommercialRewardErrorCode.noAutenticado =>
      'Inicia sesión para consultar y obtener recompensas comerciales.',
    CommercialRewardErrorCode.perfilNoEncontrado =>
      'No encontramos tu perfil de viajero. Vuelve a iniciar sesión o verifica tu cuenta.',
    CommercialRewardErrorCode.ubicacionInvalida =>
      'No se pudo validar tu ubicación actual. Obtén una nueva lectura GPS e inténtalo de nuevo.',
    CommercialRewardErrorCode.precisionInsuficiente =>
      'La precisión del GPS no es suficiente (máximo 50 m). Muévete a un espacio más abierto e inténtalo de nuevo.',
    CommercialRewardErrorCode.ubicacionObsoleta =>
      'La lectura de ubicación caducó. Solicita una ubicación actualizada e inténtalo de nuevo.',
    CommercialRewardErrorCode.fueraDelRadio =>
      'Debes estar a menos de 100 m del establecimiento para acceder a esta recompensa.',
    CommercialRewardErrorCode.cuponNoDisponible =>
      'Este cupón ya no está disponible o dejó de estar vigente.',
    CommercialRewardErrorCode.cuponAgotado =>
      'Este cupón alcanzó su límite de canjes y ya está agotado.',
    CommercialRewardErrorCode.ubicacionComercialNoDisponible =>
      'El establecimiento no cuenta con una ubicación confirmada para validar tu cercanía.',
    CommercialRewardErrorCode.acertijoNoDisponible =>
      'El acertijo de este cupón no está disponible en este momento.',
    CommercialRewardErrorCode.respuestaRequerida =>
      'Escribe una respuesta para el acertijo antes de obtener el cupón.',
    CommercialRewardErrorCode.respuestaIncorrecta =>
      'La respuesta del acertijo no es correcta. Revísala e inténtalo de nuevo.',
    CommercialRewardErrorCode.session =>
      'La sesión no pudo validarse. Inicia sesión de nuevo e inténtalo otra vez.',
    CommercialRewardErrorCode.permission =>
      'Tu cuenta no tiene permisos para realizar esta consulta.',
    CommercialRewardErrorCode.network =>
      'No se pudo conectar con el servidor. Revisa tu conexión e inténtalo de nuevo.',
    CommercialRewardErrorCode.timeout =>
      'La solicitud tardó demasiado en responder. Inténtalo de nuevo.',
    CommercialRewardErrorCode.invalidResponse =>
      'No se pudo interpretar la respuesta de recompensas del servidor.',
    CommercialRewardErrorCode.unexpected =>
      'No se pudo completar la operación de recompensa. Inténtalo de nuevo.',
  };

  @override
  String toString() => 'CommercialRewardException(${code.name}): $message';
}
