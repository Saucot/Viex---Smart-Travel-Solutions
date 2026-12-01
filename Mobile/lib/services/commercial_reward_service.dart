import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/commercial_place.dart';
import '../models/commercial_reward.dart';

abstract interface class CommercialRewardService {
  Future<List<CommercialCoupon>> loadEligibleCoupons(
    String token, {
    required String comercioId,
    required bool Function() isCurrent,
  });

  Future<String?> fetchNearbyRiddle(
    String token, {
    required String couponId,
    required double latitude,
    required double longitude,
    required double accuracyMeters,
    required DateTime capturedAtUtc,
  });

  Future<String> claimNearbyCoupon(
    String token, {
    required String couponId,
    required double latitude,
    required double longitude,
    required double accuracyMeters,
    required DateTime capturedAtUtc,
    String? answer,
  });

  Future<List<UserCoupon>> loadMyCoupons(
    String token, {
    required bool Function() isCurrent,
  });
}

class SupabaseCommercialRewardService implements CommercialRewardService {
  const SupabaseCommercialRewardService(this._client);

  final SupabaseClient _client;

  static const eligibleCouponsRpc = 'catalogo_cupones_elegibles';
  static const nearbyRiddleRpc = 'consultar_acertijo_cercano';
  static const claimNearbyCouponRpc = 'obtener_cupon_cercano';
  static const myCouponsRpc = 'mis_cupones';
  static const _requestTimeout = Duration(seconds: 20);

  @override
  Future<List<CommercialCoupon>> loadEligibleCoupons(
    String token, {
    required String comercioId,
    required bool Function() isCurrent,
  }) async {
    if (!CommercialPlace.isValidUuid(comercioId)) {
      return const [];
    }
    final response = await _client
        .rpc(eligibleCouponsRpc, params: <String, dynamic>{'p_comercio_id': comercioId})
        .setHeader('Authorization', 'Bearer $token')
        .timeout(_requestTimeout);
    if (!isCurrent()) return const [];
    if (response is! List) {
      throw const FormatException(
        'Respuesta inesperada del catálogo de cupones.',
      );
    }

    final coupons = <String, CommercialCoupon>{};
    for (final entry in response) {
      if (entry is! Map) continue;
      final coupon = CommercialCoupon.fromRow(entry);
      if (coupon == null || coupon.comercioId != comercioId) continue;
      coupons[coupon.id] = coupon;
    }

    final sorted = coupons.values.toList()
      ..sort((a, b) {
        final title = commercialSearchKey(
          a.title,
        ).compareTo(commercialSearchKey(b.title));
        return title == 0 ? a.id.compareTo(b.id) : title;
      });
    return List.unmodifiable(sorted);
  }

  @override
  Future<String?> fetchNearbyRiddle(
    String token, {
    required String couponId,
    required double latitude,
    required double longitude,
    required double accuracyMeters,
    required DateTime capturedAtUtc,
  }) async {
    if (!CommercialPlace.isValidUuid(couponId)) {
      throw ArgumentError.value(couponId, 'couponId', 'UUID de cupón inválido');
    }
    final response = await _client
        .rpc(
          nearbyRiddleRpc,
          params: <String, dynamic>{
            'p_cupon_id': couponId,
            'p_latitud': latitude,
            'p_longitud': longitude,
            'p_precision_m': accuracyMeters,
            'p_capturado_at': capturedAtUtc.toUtc().toIso8601String(),
          },
        )
        .setHeader('Authorization', 'Bearer $token')
        .timeout(_requestTimeout);

    if (response == null) return null;
    if (response is! String) {
      throw const FormatException('Respuesta inesperada al consultar acertijo.');
    }
    final trimmed = response.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  @override
  Future<String> claimNearbyCoupon(
    String token, {
    required String couponId,
    required double latitude,
    required double longitude,
    required double accuracyMeters,
    required DateTime capturedAtUtc,
    String? answer,
  }) async {
    if (!CommercialPlace.isValidUuid(couponId)) {
      throw ArgumentError.value(couponId, 'couponId', 'UUID de cupón inválido');
    }
    final response = await _client
        .rpc(
          claimNearbyCouponRpc,
          params: <String, dynamic>{
            'p_cupon_id': couponId,
            'p_latitud': latitude,
            'p_longitud': longitude,
            'p_precision_m': accuracyMeters,
            'p_capturado_at': capturedAtUtc.toUtc().toIso8601String(),
            'p_respuesta': answer,
          },
        )
        .setHeader('Authorization', 'Bearer $token')
        .timeout(_requestTimeout);

    if (response is! String) {
      throw const FormatException('Respuesta inesperada al obtener cupón.');
    }
    final trimmed = response.trim();
    if (!CommercialPlace.isValidUuid(trimmed)) {
      throw const FormatException('Token individual de canje inválido.');
    }
    return trimmed;
  }

  @override
  Future<List<UserCoupon>> loadMyCoupons(
    String token, {
    required bool Function() isCurrent,
  }) async {
    final response = await _client
        .rpc(myCouponsRpc)
        .setHeader('Authorization', 'Bearer $token')
        .timeout(_requestTimeout);
    if (!isCurrent()) return const [];
    if (response is! List) {
      throw const FormatException('Respuesta inesperada de Mis cupones.');
    }

    final coupons = <String, UserCoupon>{};
    for (final entry in response) {
      if (entry is! Map) continue;
      final coupon = UserCoupon.fromRow(entry);
      if (coupon == null) continue;
      coupons[coupon.tokenCanje] = coupon;
    }

    final sorted = coupons.values.toList()
      ..sort((a, b) {
        final aDate = a.obtainedAt;
        final bDate = b.obtainedAt;
        if (aDate != null && bDate != null) {
          final cmp = bDate.compareTo(aDate);
          if (cmp != 0) return cmp;
        } else if (aDate != null || bDate != null) {
          return aDate != null ? -1 : 1;
        }
        final title = commercialSearchKey(
          a.title,
        ).compareTo(commercialSearchKey(b.title));
        return title == 0 ? a.tokenCanje.compareTo(b.tokenCanje) : title;
      });
    return List.unmodifiable(sorted);
  }
}
