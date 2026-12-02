import 'package:viex/models/commercial_reward.dart';
import 'package:viex/services/commercial_reward_service.dart';

import 'commercial_catalog_fixture.dart';

String couponId(int n) =>
    '22222222-2222-4222-8222-${n.toString().padLeft(12, '0')}';

String tokenId(int n) =>
    '33333333-3333-4333-8333-${n.toString().padLeft(12, '0')}';

String acquisitionId(int n) =>
    '44444444-4444-4444-8444-${n.toString().padLeft(12, '0')}';

Map<String, Object?> couponRow(
  int n, {
  required int comercio,
  String title = '2x1 en café artesanal',
  String? description = 'Válido en barra de especialidad.',
  DateTime? startsAt,
  DateTime? expiresAt,
  bool includeDefaultExpiry = true,
  bool requiresRiddle = false,
  int? redemptionLimit = 50,
}) => {
  'id': couponId(n),
  'comercio_id': commercialId(comercio),
  'titulo': title,
  'descripcion': description,
  'fecha_inicio': (startsAt ?? DateTime.utc(2026, 11, 1)).toIso8601String(),
  'fecha_expiracion': expiresAt != null
      ? expiresAt.toUtc().toIso8601String()
      : includeDefaultExpiry
      ? DateTime.utc(2026, 12, 31).toIso8601String()
      : null,
  'requiere_acertijo': requiresRiddle,
  'limite_canjes': redemptionLimit,
};

CommercialCoupon couponFixture(
  int n, {
  required int comercio,
  String title = '2x1 en café artesanal',
  String? description = 'Válido en barra de especialidad.',
  DateTime? startsAt,
  DateTime? expiresAt,
  bool includeDefaultExpiry = true,
  bool requiresRiddle = false,
  int? redemptionLimit = 50,
}) => CommercialCoupon.fromRow(
  couponRow(
    n,
    comercio: comercio,
    title: title,
    description: description,
    startsAt: startsAt,
    expiresAt: expiresAt,
    includeDefaultExpiry: includeDefaultExpiry,
    requiresRiddle: requiresRiddle,
    redemptionLimit: redemptionLimit,
  ),
)!;

Map<String, Object?> userCouponRow(
  int n, {
  int? coupon,
  int? acquisition,
  int? comercio = 1,
  String? comercioName = 'Café Laguna',
  String title = '2x1 en café artesanal',
  String? description = 'Válido en barra de especialidad.',
  DateTime? obtainedAt,
  DateTime? startsAt,
  DateTime? expiresAt,
  bool includeDefaultExpiry = true,
  DateTime? redeemedAt,
  bool? canjeado,
  String? estado,
}) => {
  'token_canje': tokenId(n),
  if (coupon != null) 'cupon_id': couponId(coupon),
  if (acquisition != null) 'adquisicion_id': acquisitionId(acquisition),
  if (comercio != null) 'comercio_id': commercialId(comercio),
  'comercio_nombre': ?comercioName,
  'titulo': title,
  'descripcion': description,
  'obtenido_at': (obtainedAt ?? DateTime.utc(2026, 12, 1, 10)).toIso8601String(),
  'fecha_inicio': ?startsAt?.toUtc().toIso8601String(),
  'fecha_expiracion': expiresAt != null
      ? expiresAt.toUtc().toIso8601String()
      : includeDefaultExpiry
      ? DateTime.utc(2026, 12, 31).toIso8601String()
      : null,
  'canjeado_at': ?redeemedAt?.toUtc().toIso8601String(),
  'canjeado': ?canjeado,
  'estado': ?estado,
};

UserCoupon userCouponFixture(
  int n, {
  int? coupon,
  int? acquisition,
  int? comercio = 1,
  String? comercioName = 'Café Laguna',
  String title = '2x1 en café artesanal',
  String? description = 'Válido en barra de especialidad.',
  DateTime? obtainedAt,
  DateTime? startsAt,
  DateTime? expiresAt,
  bool includeDefaultExpiry = true,
  DateTime? redeemedAt,
  bool? canjeado,
  String? estado,
}) => UserCoupon.fromRow(
  userCouponRow(
    n,
    coupon: coupon,
    acquisition: acquisition,
    comercio: comercio,
    comercioName: comercioName,
    title: title,
    description: description,
    obtainedAt: obtainedAt,
    startsAt: startsAt,
    expiresAt: expiresAt,
    includeDefaultExpiry: includeDefaultExpiry,
    redeemedAt: redeemedAt,
    canjeado: canjeado,
    estado: estado,
  ),
)!;

typedef RecordedRiddleRequest = ({
  String token,
  String couponId,
  double latitude,
  double longitude,
  double accuracyMeters,
  DateTime capturedAtUtc,
});

typedef RecordedClaimRequest = ({
  String token,
  String couponId,
  double latitude,
  double longitude,
  double accuracyMeters,
  DateTime capturedAtUtc,
  String? answer,
});

class FakeCommercialRewardService implements CommercialRewardService {
  FakeCommercialRewardService({
    this.coupons = const [],
    this.myCoupons = const [],
    this.riddleQuestion = '¿Cuál es el grano principal de nuestra barra?',
    this.claimToken,
  });

  List<CommercialCoupon> coupons;
  List<UserCoupon> myCoupons;
  String? riddleQuestion;
  String? claimToken;

  int couponsCalls = 0;
  int riddleCalls = 0;
  int claimCalls = 0;
  int myCouponsCalls = 0;

  final tokens = <String>[];
  final requestedComercioIds = <String>[];
  final riddleRequests = <RecordedRiddleRequest>[];
  final claimRequests = <RecordedClaimRequest>[];

  Future<List<CommercialCoupon>> Function(String token, String comercioId)?
  couponsHandler;
  Future<String?> Function(RecordedRiddleRequest request)? riddleHandler;
  Future<String> Function(RecordedClaimRequest request)? claimHandler;
  Future<List<UserCoupon>> Function(String token)? myCouponsHandler;

  @override
  Future<List<CommercialCoupon>> loadEligibleCoupons(
    String token, {
    required String comercioId,
    required bool Function() isCurrent,
  }) async {
    couponsCalls++;
    tokens.add(token);
    requestedComercioIds.add(comercioId);
    if (couponsHandler != null) return couponsHandler!(token, comercioId);
    return List.unmodifiable(
      coupons.where((item) => item.comercioId == comercioId),
    );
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
    riddleCalls++;
    tokens.add(token);
    final req = (
      token: token,
      couponId: couponId,
      latitude: latitude,
      longitude: longitude,
      accuracyMeters: accuracyMeters,
      capturedAtUtc: capturedAtUtc,
    );
    riddleRequests.add(req);
    if (riddleHandler != null) return riddleHandler!(req);
    return riddleQuestion;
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
    claimCalls++;
    tokens.add(token);
    final req = (
      token: token,
      couponId: couponId,
      latitude: latitude,
      longitude: longitude,
      accuracyMeters: accuracyMeters,
      capturedAtUtc: capturedAtUtc,
      answer: answer,
    );
    claimRequests.add(req);
    if (claimHandler != null) return claimHandler!(req);
    return claimToken ?? tokenId(1);
  }

  @override
  Future<List<UserCoupon>> loadMyCoupons(
    String token, {
    required bool Function() isCurrent,
  }) async {
    myCouponsCalls++;
    tokens.add(token);
    if (myCouponsHandler != null) return myCouponsHandler!(token);
    return List.unmodifiable(myCoupons);
  }
}
