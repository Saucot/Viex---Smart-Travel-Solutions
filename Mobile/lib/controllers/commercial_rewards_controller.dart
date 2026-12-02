import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/commercial_place.dart';
import '../models/commercial_reward.dart';
import '../services/commercial_reward_service.dart';
import '../services/reward_location_verifier.dart';
import '../services/supabase_auth_service.dart';
import 'auth_controller.dart';
import 'commercial_catalog_controller.dart';

enum RewardClaimStep {
  idle,
  verifyingLocationForRiddle,
  loadingRiddle,
  riddleReady,
  verifyingLocationForClaim,
  claiming,
  claimed,
  error,
}

/// Controlador de recompensas comerciales: catálogo por comercio, geofencing,
/// acertijos, obtención idempotente de token individual y Mis cupones.
class CommercialRewardsController extends ChangeNotifier {
  CommercialRewardsController(
    this._auth,
    this._service,
    this._locationVerifier, {
    this.catalog,
    DateTime Function()? clock,
    this.minMyCouponsRevalidateInterval = const Duration(seconds: 30),
  }) : _clock = clock ?? DateTime.now {
    _auth.addListener(_sessionChanged);
    catalog?.addListener(_catalogChanged);
    _sessionChanged();
  }

  final AuthController _auth;
  final CommercialRewardService _service;
  final RewardLocationVerifier _locationVerifier;
  final CommercialCatalogController? catalog;
  final DateTime Function() _clock;
  final Duration minMyCouponsRevalidateInterval;

  static const _jwtErrors = {'PGRST301', 'PGRST302', 'PGRST303', '401'};

  (int, String?)? _session;
  int _placeVersion = 0;
  int _myCouponsVersion = 0;
  int _claimVersion = 0;
  int _acquisitionSeq = 0;
  int _syncedCatalogRevision = 0;
  bool _awaitingInitialCatalogSync = false;
  bool _disposed = false;
  DateTime? _myCouponsLastSyncedAt;
  Future<void>? _activePlaceLoadFuture;

  String? activeComercioId;
  bool placeLoading = false;
  bool placeLoaded = false;
  String? placeError;
  List<CommercialCoupon> placeCoupons = const [];

  bool myCouponsLoading = false;
  bool myCouponsLoaded = false;
  String? myCouponsError;
  List<UserCoupon> myCoupons = const [];
  final Map<String, ({UserCoupon coupon, int seq})> _recentAcquiredByCouponId =
      {};
  final Map<String, String> _knownTokenByCouponId = {};

  RewardClaimStep claimStep = RewardClaimStep.idle;
  String? claimComercioId;
  String? claimCouponId;
  String? riddleQuestion;
  String? claimedToken;
  String? claimError;
  bool claimCanOpenSettings = false;
  bool claimRefreshMyCouponsWarning = false;

  int get sessionRevision => _auth.sessionRevision;
  bool get available => _auth.confirmedProfile != null;

  bool get isClaimBusy =>
      claimStep == RewardClaimStep.verifyingLocationForRiddle ||
      claimStep == RewardClaimStep.loadingRiddle ||
      claimStep == RewardClaimStep.verifyingLocationForClaim ||
      claimStep == RewardClaimStep.claiming;

  List<UserCoupon> get effectiveMyCoupons {
    final seenTokens = {for (final item in myCoupons) item.tokenCanje};
    final seenCouponIds = {
      for (final item in myCoupons)
        if (item.couponId != null) item.couponId!,
    };
    final extra = _recentAcquiredByCouponId.entries
        .where(
          (entry) =>
              !seenTokens.contains(entry.value.coupon.tokenCanje) &&
              !seenCouponIds.contains(entry.key),
        )
        .map((entry) => entry.value.coupon);
    return List.unmodifiable([...extra, ...myCoupons]);
  }

  UserCoupon? ownedCouponFor(String couponId) {
    final nowUtc = _clock().toUtc();
    final knownToken = _knownTokenByCouponId[couponId];
    UserCoupon? remoteMatch;
    int priority(UserCoupon item) => switch (item.statusAt(nowUtc)) {
      UserCouponStatus.redeemed => 3,
      UserCouponStatus.expired => 2,
      UserCouponStatus.available => 1,
    };
    for (final item in myCoupons) {
      final matches = item.couponId != null
          ? item.couponId == couponId
          : (knownToken != null && item.tokenCanje == knownToken);
      if (matches) {
        if (remoteMatch == null || priority(item) > priority(remoteMatch)) {
          remoteMatch = item;
        }
      }
    }
    if (remoteMatch != null) return remoteMatch;

    final local = _recentAcquiredByCouponId[couponId]?.coupon;
    if (local == null) return null;
    for (final item in myCoupons) {
      if ((item.couponId == null || item.couponId == couponId) &&
          item.tokenCanje == local.tokenCanje) {
        return item;
      }
    }
    return local;
  }

  void _resetClaimFields() {
    claimStep = RewardClaimStep.idle;
    claimComercioId = null;
    claimCouponId = null;
    riddleQuestion = null;
    claimedToken = null;
    claimError = null;
    claimCanOpenSettings = false;
    claimRefreshMyCouponsWarning = false;
  }

  void _sessionChanged() {
    final session = (_auth.sessionRevision, _auth.confirmedProfile?.id);
    if (session == _session) return;
    _session = session;
    ++_placeVersion;
    ++_myCouponsVersion;
    ++_claimVersion;
    _acquisitionSeq = 0;
    _myCouponsLastSyncedAt = null;
    _activePlaceLoadFuture = null;
    _locationVerifier.cancel();
    _syncedCatalogRevision = catalog?.syncRevision ?? 0;
    _awaitingInitialCatalogSync =
        available && catalog != null && !catalog!.loaded;

    activeComercioId = null;
    placeLoading = false;
    placeLoaded = false;
    placeError = null;
    placeCoupons = const [];

    myCouponsLoading = false;
    myCouponsLoaded = false;
    myCouponsError = null;
    myCoupons = const [];
    _recentAcquiredByCouponId.clear();
    _knownTokenByCouponId.clear();

    _resetClaimFields();

    if (available) {
      unawaited(refreshMyCoupons());
    } else {
      notifyListeners();
    }
  }

  void _catalogChanged() {
    final catalog = this.catalog;
    if (_disposed || catalog == null || !available) return;

    var changed = false;

    if (catalog.loaded) {
      final currentPlaceId = activeComercioId;
      if (currentPlaceId != null && catalog.find(currentPlaceId) == null) {
        ++_placeVersion;
        if (placeCoupons.isNotEmpty ||
            placeLoading ||
            placeLoaded ||
            placeError != null) {
          placeCoupons = const [];
          placeLoading = false;
          placeLoaded = false;
          placeError = null;
          changed = true;
        }
      }

      final activeClaimComercioId = claimComercioId;
      if (activeClaimComercioId != null &&
          catalog.find(activeClaimComercioId) == null) {
        ++_claimVersion;
        _locationVerifier.cancel();
        _resetClaimFields();
        changed = true;
      }
    }

    if (catalog.syncRevision != _syncedCatalogRevision) {
      final wasInitialSync = _awaitingInitialCatalogSync;
      _awaitingInitialCatalogSync = false;
      _syncedCatalogRevision = catalog.syncRevision;

      if (!wasInitialSync) {
        if (changed) notifyListeners();
        final currentPlaceId = activeComercioId;
        if (currentPlaceId != null && catalog.find(currentPlaceId) != null) {
          unawaited(loadForPlace(currentPlaceId, force: true));
        }
        unawaited(revalidateMyCoupons());
        return;
      }
    }

    if (changed) {
      notifyListeners();
    }
  }

  Future<T?> _runWithJwtRetry<T>(
    Future<T> Function(String token) run,
    bool Function() current,
  ) async {
    final token = await _auth.validAccessToken();
    if (!current()) return null;
    if (token == null) throw const AuthServiceException(AuthFailure.session);
    try {
      return await run(token);
    } on PostgrestException catch (exception) {
      if (!current()) return null;
      if (!_jwtErrors.contains(exception.code)) rethrow;
      // Un único refresh y reintento ante rechazo de JWT.
      final freshToken = await _auth.validAccessToken(forceRefresh: true);
      if (!current()) return null;
      if (freshToken == null) {
        throw const AuthServiceException(AuthFailure.session);
      }
      return await run(freshToken);
    }
  }

  Future<void> loadForPlace(String comercioId, {bool force = false}) async {
    if (_disposed || !available) return;
    final samePlace = activeComercioId == comercioId;
    if (samePlace && !force && (placeLoading || placeLoaded)) return;

    final catalog = this.catalog;
    if (!CommercialPlace.isValidUuid(comercioId) ||
        (catalog != null &&
            catalog.loaded &&
            catalog.find(comercioId) == null)) {
      ++_placeVersion;
      activeComercioId = comercioId;
      placeCoupons = const [];
      placeLoading = false;
      placeLoaded = false;
      placeError = null;
      notifyListeners();
      return;
    }

    final session = _session;
    final version = ++_placeVersion;
    if (!samePlace) {
      activeComercioId = comercioId;
      placeCoupons = const [];
      placeLoaded = false;
      placeError = null;
    }
    bool current() =>
        !_disposed &&
        available &&
        _session == session &&
        activeComercioId == comercioId &&
        version == _placeVersion &&
        (catalog == null ||
            !catalog.loaded ||
            catalog.find(comercioId) != null);

    placeLoading = true;
    placeError = null;
    notifyListeners();

    Future<void> runLoad() async {
      try {
        final items = await _runWithJwtRetry(
          (token) => _service.loadEligibleCoupons(
            token,
            comercioId: comercioId,
            isCurrent: current,
          ),
          current,
        );
        if (items == null || !current()) return;
        placeCoupons = List.unmodifiable(
          items.where((item) => item.comercioId == comercioId),
        );
        placeLoaded = true;
      } on PostgrestException catch (exception) {
        if (current()) {
          placeError = CommercialRewardException.fromPostgrest(
            exception,
          ).message;
        }
      } on AuthServiceException catch (exception) {
        if (current()) {
          if (exception.kind != AuthFailure.network) {
            placeCoupons = const [];
            placeLoaded = false;
          }
          placeError = exception.kind == AuthFailure.network
              ? 'Revisa tu conexión y vuelve a consultar los cupones.'
              : 'La sesión no permite consultar los cupones comerciales.';
        }
      } on TimeoutException {
        if (current()) {
          placeError =
              const CommercialRewardException(
                CommercialRewardErrorCode.timeout,
              ).message;
        }
      } on FormatException {
        if (current()) {
          placeError =
              const CommercialRewardException(
                CommercialRewardErrorCode.invalidResponse,
              ).message;
        }
      } catch (_) {
        if (current()) {
          placeError =
              'No se pudieron consultar los cupones del establecimiento. Inténtalo de nuevo.';
        }
      } finally {
        if (version == _placeVersion) {
          _activePlaceLoadFuture = null;
        }
        if (current()) {
          placeLoading = false;
          notifyListeners();
        }
      }
    }

    final future = runLoad();
    _activePlaceLoadFuture = future;
    await future;
  }

  void clearPlaceSilentlyIfMatches(String comercioId) {
    if (activeComercioId != comercioId) return;
    ++_placeVersion;
    _activePlaceLoadFuture = null;
    activeComercioId = null;
    placeCoupons = const [];
    placeLoading = false;
    placeLoaded = false;
    placeError = null;
  }

  Future<bool> revalidateMyCoupons({bool force = false}) async {
    if (_disposed || !available || myCouponsLoading) return false;
    final lastSyncedAt = _myCouponsLastSyncedAt;
    if (!force && lastSyncedAt != null) {
      final elapsed = _clock().toUtc().difference(lastSyncedAt);
      if (!elapsed.isNegative && elapsed < minMyCouponsRevalidateInterval) {
        return false;
      }
    }
    return refreshMyCoupons(force: force);
  }

  Future<bool> refreshMyCoupons({bool force = false}) async {
    if (_disposed || !available) return false;
    if (myCouponsLoading && !force) return false;

    final session = _session;
    final version = ++_myCouponsVersion;
    final startAcquisitionSeq = _acquisitionSeq;
    bool current() =>
        !_disposed &&
        available &&
        _session == session &&
        version == _myCouponsVersion;

    myCouponsLoading = true;
    myCouponsError = null;
    notifyListeners();

    var succeeded = false;
    try {
      final items = await _runWithJwtRetry(
        (token) => _service.loadMyCoupons(token, isCurrent: current),
        current,
      );
      if (items == null || !current()) return false;
      myCoupons = List.unmodifiable(items);
      myCouponsLoaded = true;
      _myCouponsLastSyncedAt = _clock().toUtc();
      final serverTokens = <String>{};
      final serverCouponIds = <String>{};
      for (final item in items) {
        serverTokens.add(item.tokenCanje);
        final cid = item.couponId;
        if (cid == null) continue;
        serverCouponIds.add(cid);
        if (CommercialPlace.isValidUuid(cid) &&
            CommercialPlace.isValidUuid(item.tokenCanje) &&
            cid != item.acquisitionId &&
            item.tokenCanje != cid &&
            item.tokenCanje != item.acquisitionId) {
          _knownTokenByCouponId[cid] = item.tokenCanje;
        }
      }
      _recentAcquiredByCouponId.removeWhere(
        (couponId, local) =>
            local.seq <= startAcquisitionSeq ||
            serverTokens.contains(local.coupon.tokenCanje) ||
            serverCouponIds.contains(couponId),
      );
      _knownTokenByCouponId.removeWhere(
        (cid, token) =>
            !serverTokens.contains(token) &&
            !serverCouponIds.contains(cid) &&
            !_recentAcquiredByCouponId.containsKey(cid),
      );
      final nowUtc = _clock().toUtc();
      final activeCouponId = claimCouponId;
      final activeToken = claimedToken;
      final activeKnownToken = activeCouponId == null
          ? null
          : _knownTokenByCouponId[activeCouponId];
      final remoteActive = items.where((item) {
        if (activeCouponId != null && item.couponId != null) {
          return item.couponId == activeCouponId;
        }
        return (activeToken != null && item.tokenCanje == activeToken) ||
            (activeKnownToken != null && item.tokenCanje == activeKnownToken);
      });
      if (remoteActive.any((item) {
        final status = item.statusAt(nowUtc);
        return status == UserCouponStatus.redeemed ||
            status == UserCouponStatus.expired;
      })) {
        claimedToken = null;
        if (claimStep == RewardClaimStep.claimed) {
          claimStep = RewardClaimStep.idle;
        }
      }
      claimRefreshMyCouponsWarning = false;
      succeeded = true;
    } on PostgrestException catch (exception) {
      if (current()) {
        final mapped = CommercialRewardException.fromPostgrest(exception);
        if (mapped.code == CommercialRewardErrorCode.permission ||
            mapped.code == CommercialRewardErrorCode.session) {
          myCoupons = const [];
          myCouponsLoaded = false;
          _myCouponsLastSyncedAt = null;
        }
        myCouponsError = mapped.message;
      }
    } on AuthServiceException catch (exception) {
      if (current()) {
        if (exception.kind != AuthFailure.network) {
          myCoupons = const [];
          myCouponsLoaded = false;
          _myCouponsLastSyncedAt = null;
        }
        myCouponsError = exception.kind == AuthFailure.network
            ? 'Revisa tu conexión y vuelve a consultar tus cupones.'
            : 'La sesión no permite consultar tus cupones.';
      }
    } on TimeoutException {
      if (current()) {
        myCouponsError =
            const CommercialRewardException(
              CommercialRewardErrorCode.timeout,
            ).message;
      }
    } on FormatException {
      if (current()) {
        myCouponsError =
            const CommercialRewardException(
              CommercialRewardErrorCode.invalidResponse,
            ).message;
      }
    } catch (_) {
      if (current()) {
        myCouponsError = 'No se pudieron consultar tus cupones. Inténtalo de nuevo.';
      }
    } finally {
      if (current()) {
        myCouponsLoading = false;
        notifyListeners();
      }
    }
    return succeeded;
  }

  void prepareClaim({
    required String comercioId,
    required CommercialCoupon coupon,
  }) {
    if (_disposed || !available) return;
    final owned = ownedCouponFor(coupon.id);
    final nowUtc = _clock().toUtc();
    if (owned != null && owned.statusAt(nowUtc) == UserCouponStatus.available) {
      if (claimComercioId == comercioId &&
          claimCouponId == coupon.id &&
          claimStep == RewardClaimStep.claimed &&
          claimedToken == owned.tokenCanje) {
        return;
      }
      ++_claimVersion;
      _locationVerifier.cancel();
      _resetClaimFields();
      claimComercioId = comercioId;
      claimCouponId = coupon.id;
      claimedToken = owned.tokenCanje;
      claimStep = RewardClaimStep.claimed;
      notifyListeners();
      return;
    }

    if (claimComercioId == comercioId && claimCouponId == coupon.id) return;
    ++_claimVersion;
    _locationVerifier.cancel();
    _resetClaimFields();
    claimComercioId = comercioId;
    claimCouponId = coupon.id;
    notifyListeners();
  }

  Future<({CommercialPlace? place, CommercialCoupon? coupon})>
  _revalidateCommercialState({
    required CommercialPlace fallbackPlace,
    required CommercialCoupon fallbackCoupon,
    required bool Function() currentClaim,
  }) async {
    final catalog = this.catalog;
    if (catalog != null && catalog.available) {
      final beforeSync = catalog.syncRevision;
      await catalog.revalidate(force: true);
      if (!currentClaim()) return (place: null, coupon: null);
      if (catalog.syncRevision != beforeSync) {
        if (activeComercioId == fallbackPlace.id &&
            _activePlaceLoadFuture != null) {
          await _activePlaceLoadFuture;
        }
      } else if (activeComercioId == fallbackPlace.id &&
          _activePlaceLoadFuture != null) {
        await _activePlaceLoadFuture;
      } else if (!placeLoading) {
        await loadForPlace(fallbackPlace.id, force: true);
      }
    } else if (activeComercioId == fallbackPlace.id &&
        _activePlaceLoadFuture != null) {
      await _activePlaceLoadFuture;
    } else if (!placeLoading) {
      await loadForPlace(fallbackPlace.id, force: true);
    }

    if (!currentClaim()) return (place: null, coupon: null);

    final latestPlace = (catalog != null && catalog.loaded)
        ? catalog.find(fallbackPlace.id)
        : fallbackPlace;
    if (latestPlace == null) return (place: null, coupon: null);

    CommercialCoupon? latestCoupon = fallbackCoupon;
    if (activeComercioId == latestPlace.id && placeLoaded) {
      latestCoupon = placeCoupons
          .where((item) => item.id == fallbackCoupon.id)
          .firstOrNull;
    }
    return (place: latestPlace, coupon: latestCoupon);
  }

  Future<void> unlockRiddle({
    required CommercialPlace place,
    required CommercialCoupon coupon,
  }) async {
    if (_disposed || !available || isClaimBusy) return;
    if (catalog != null && catalog!.loaded && catalog!.find(place.id) == null) {
      ++_claimVersion;
      _resetClaimFields();
      claimComercioId = place.id;
      claimCouponId = coupon.id;
      claimStep = RewardClaimStep.error;
      claimError =
          const CommercialRewardException(
            CommercialRewardErrorCode.cuponNoDisponible,
          ).message;
      notifyListeners();
      return;
    }

    if (claimComercioId != place.id || claimCouponId != coupon.id) {
      _resetClaimFields();
      claimComercioId = place.id;
      claimCouponId = coupon.id;
    }

    final session = _session;
    final version = ++_claimVersion;
    bool currentClaim() =>
        !_disposed &&
        available &&
        _session == session &&
        version == _claimVersion &&
        claimComercioId == place.id &&
        claimCouponId == coupon.id &&
        (catalog == null || !catalog!.loaded || catalog!.find(place.id) != null);

    claimStep = RewardClaimStep.verifyingLocationForRiddle;
    claimError = null;
    claimCanOpenSettings = false;
    claimRefreshMyCouponsWarning = false;
    notifyListeners();

    final fresh = await _revalidateCommercialState(
      fallbackPlace: place,
      fallbackCoupon: coupon,
      currentClaim: currentClaim,
    );
    if (!currentClaim()) return;

    final effectivePlace = fresh.place;
    final effectiveCoupon = fresh.coupon;
    if (effectivePlace == null || effectiveCoupon == null) {
      claimStep = RewardClaimStep.error;
      claimError =
          const CommercialRewardException(
            CommercialRewardErrorCode.cuponNoDisponible,
          ).message;
      notifyListeners();
      return;
    }

    if (!effectiveCoupon.requiresRiddle) {
      riddleQuestion = null;
      claimStep = RewardClaimStep.riddleReady;
      claimError = null;
      claimCanOpenSettings = false;
      notifyListeners();
      return;
    }

    final locationResult = await _locationVerifier.verify(
      effectivePlace.confirmedPoint,
    );
    if (!currentClaim()) return;

    if (!locationResult.isVerified || locationResult.reading == null) {
      claimStep = RewardClaimStep.error;
      claimError = locationResult.userMessage;
      claimCanOpenSettings = locationResult.canOpenSettings;
      notifyListeners();
      return;
    }

    final reading = locationResult.reading!;
    claimStep = RewardClaimStep.loadingRiddle;
    notifyListeners();

    try {
      final question = await _runWithJwtRetry(
        (token) => _service.fetchNearbyRiddle(
          token,
          couponId: effectiveCoupon.id,
          latitude: reading.latitude,
          longitude: reading.longitude,
          accuracyMeters: reading.horizontalAccuracy!,
          capturedAtUtc: reading.timestamp,
        ),
        currentClaim,
      );
      if (!currentClaim()) return;
      riddleQuestion = question;
      claimStep = RewardClaimStep.riddleReady;
      claimError = null;
      claimCanOpenSettings = false;
    } on PostgrestException catch (exception) {
      if (!currentClaim()) return;
      final mapped = CommercialRewardException.fromPostgrest(exception);
      claimError = mapped.message;
      claimStep = RewardClaimStep.error;
      if (mapped.code == CommercialRewardErrorCode.cuponNoDisponible ||
          mapped.code == CommercialRewardErrorCode.cuponAgotado ||
          mapped.code == CommercialRewardErrorCode.acertijoNoDisponible) {
        unawaited(loadForPlace(effectivePlace.id, force: true));
      } else if (mapped.code ==
              CommercialRewardErrorCode.ubicacionComercialNoDisponible ||
          mapped.code == CommercialRewardErrorCode.fueraDelRadio) {
        final cat = catalog;
        if (cat != null && cat.available) {
          unawaited(cat.revalidate(force: true));
        }
      }
    } on AuthServiceException catch (exception) {
      if (!currentClaim()) return;
      claimStep = RewardClaimStep.error;
      claimError = exception.kind == AuthFailure.network
          ? const CommercialRewardException(
              CommercialRewardErrorCode.network,
            ).message
          : const CommercialRewardException(
              CommercialRewardErrorCode.session,
            ).message;
    } on TimeoutException {
      if (!currentClaim()) return;
      claimStep = RewardClaimStep.error;
      claimError =
          const CommercialRewardException(
            CommercialRewardErrorCode.timeout,
          ).message;
    } on FormatException {
      if (!currentClaim()) return;
      claimStep = RewardClaimStep.error;
      claimError =
          const CommercialRewardException(
            CommercialRewardErrorCode.invalidResponse,
          ).message;
    } catch (_) {
      if (!currentClaim()) return;
      claimStep = RewardClaimStep.error;
      claimError =
          const CommercialRewardException(
            CommercialRewardErrorCode.unexpected,
          ).message;
    } finally {
      if (currentClaim()) {
        notifyListeners();
      }
    }
  }

  Future<void> claimCoupon({
    required CommercialPlace place,
    required CommercialCoupon coupon,
    String? answer,
  }) async {
    if (_disposed || !available || isClaimBusy) return;
    if (catalog != null && catalog!.loaded && catalog!.find(place.id) == null) {
      ++_claimVersion;
      _resetClaimFields();
      claimComercioId = place.id;
      claimCouponId = coupon.id;
      claimStep = RewardClaimStep.error;
      claimError =
          const CommercialRewardException(
            CommercialRewardErrorCode.cuponNoDisponible,
          ).message;
      notifyListeners();
      return;
    }

    if (claimComercioId != place.id || claimCouponId != coupon.id) {
      _resetClaimFields();
      claimComercioId = place.id;
      claimCouponId = coupon.id;
    }

    final initialHasRiddle = coupon.requiresRiddle && riddleQuestion != null;
    final trimmedAnswer = answer?.trim();
    if (initialHasRiddle && (trimmedAnswer == null || trimmedAnswer.isEmpty)) {
      claimError =
          const CommercialRewardException(
            CommercialRewardErrorCode.respuestaRequerida,
          ).message;
      claimCanOpenSettings = false;
      claimStep = RewardClaimStep.riddleReady;
      notifyListeners();
      return;
    }

    final session = _session;
    final version = ++_claimVersion;
    bool currentClaim() =>
        !_disposed &&
        available &&
        _session == session &&
        version == _claimVersion &&
        claimComercioId == place.id &&
        claimCouponId == coupon.id &&
        (catalog == null || !catalog!.loaded || catalog!.find(place.id) != null);

    claimStep = RewardClaimStep.verifyingLocationForClaim;
    claimError = null;
    claimCanOpenSettings = false;
    claimRefreshMyCouponsWarning = false;
    notifyListeners();

    final fresh = await _revalidateCommercialState(
      fallbackPlace: place,
      fallbackCoupon: coupon,
      currentClaim: currentClaim,
    );
    if (!currentClaim()) return;

    final effectivePlace = fresh.place;
    final effectiveCoupon = fresh.coupon;
    if (effectivePlace == null || effectiveCoupon == null) {
      claimStep = RewardClaimStep.error;
      claimError =
          const CommercialRewardException(
            CommercialRewardErrorCode.cuponNoDisponible,
          ).message;
      notifyListeners();
      return;
    }

    if (effectiveCoupon.requiresRiddle && riddleQuestion == null) {
      claimStep = RewardClaimStep.error;
      claimError =
          const CommercialRewardException(
            CommercialRewardErrorCode.respuestaRequerida,
          ).message;
      notifyListeners();
      return;
    }

    final effectiveHasRiddle =
        effectiveCoupon.requiresRiddle && riddleQuestion != null;
    if (effectiveHasRiddle &&
        (trimmedAnswer == null || trimmedAnswer.isEmpty)) {
      claimError =
          const CommercialRewardException(
            CommercialRewardErrorCode.respuestaRequerida,
          ).message;
      claimCanOpenSettings = false;
      claimStep = RewardClaimStep.riddleReady;
      notifyListeners();
      return;
    }

    // Revalidación GPS obligatoria inmediatamente antes de obtener el cupón.
    final locationResult = await _locationVerifier.verify(
      effectivePlace.confirmedPoint,
    );
    if (!currentClaim()) return;

    if (!locationResult.isVerified || locationResult.reading == null) {
      claimError = locationResult.userMessage;
      claimCanOpenSettings = locationResult.canOpenSettings;
      claimStep = effectiveHasRiddle
          ? RewardClaimStep.riddleReady
          : RewardClaimStep.error;
      notifyListeners();
      return;
    }

    final reading = locationResult.reading!;
    claimStep = RewardClaimStep.claiming;
    notifyListeners();

    String? acquiredToken;
    try {
      acquiredToken = await _runWithJwtRetry(
        (token) => _service.claimNearbyCoupon(
          token,
          couponId: effectiveCoupon.id,
          latitude: reading.latitude,
          longitude: reading.longitude,
          accuracyMeters: reading.horizontalAccuracy!,
          capturedAtUtc: reading.timestamp,
          answer: effectiveHasRiddle ? trimmedAnswer : null,
        ),
        currentClaim,
      );
      if (acquiredToken == null || !currentClaim()) return;

      final validToken = acquiredToken.trim();
      if (!CommercialPlace.isValidUuid(validToken) ||
          validToken == effectiveCoupon.id) {
        throw const FormatException('Token individual de canje inválido.');
      }

      final nowUtc = _clock().toUtc();
      _knownTokenByCouponId[effectiveCoupon.id] = validToken;
      final remoteMatch = myCoupons
          .where(
            (item) => item.couponId != null
                ? item.couponId == effectiveCoupon.id
                : item.tokenCanje == validToken,
          )
          .firstOrNull;
      if (remoteMatch != null) {
        _recentAcquiredByCouponId.remove(effectiveCoupon.id);
        final remoteStatus = remoteMatch.statusAt(nowUtc);
        if (remoteStatus == UserCouponStatus.redeemed ||
            remoteStatus == UserCouponStatus.expired) {
          claimedToken = null;
          claimStep = RewardClaimStep.idle;
        } else {
          claimedToken = validToken;
          claimStep = RewardClaimStep.claimed;
        }
      } else {
        claimedToken = validToken;
        claimStep = RewardClaimStep.claimed;
        final previous = _recentAcquiredByCouponId[effectiveCoupon.id]?.coupon;
        final seq = ++_acquisitionSeq;
        _recentAcquiredByCouponId[effectiveCoupon.id] = (
          coupon: UserCoupon(
            tokenCanje: validToken,
            couponId: effectiveCoupon.id,
            recordId: previous?.recordId,
            comercioId: effectivePlace.id,
            comercioName: effectivePlace.name,
            title: effectiveCoupon.title,
            description: effectiveCoupon.description,
            obtainedAt: previous?.tokenCanje == validToken
                ? previous?.obtainedAt
                : nowUtc,
            startsAt: effectiveCoupon.startsAt,
            expiresAt: effectiveCoupon.expiresAt,
            redeemedAt: null,
            isRedeemed: false,
            rawStatus: null,
          ),
          seq: seq,
        );
      }
      claimError = null;
      claimCanOpenSettings = false;
      notifyListeners();
    } on PostgrestException catch (exception) {
      if (!currentClaim()) return;
      final mapped = CommercialRewardException.fromPostgrest(exception);
      claimError = mapped.message;
      if ((mapped.code == CommercialRewardErrorCode.respuestaIncorrecta ||
              mapped.code == CommercialRewardErrorCode.respuestaRequerida) &&
          effectiveHasRiddle) {
        claimStep = RewardClaimStep.riddleReady;
      } else {
        claimStep = RewardClaimStep.error;
        if (mapped.code == CommercialRewardErrorCode.respuestaRequerida) {
          riddleQuestion = null;
          unawaited(loadForPlace(effectivePlace.id, force: true));
        } else if (mapped.code == CommercialRewardErrorCode.cuponNoDisponible ||
            mapped.code == CommercialRewardErrorCode.cuponAgotado ||
            mapped.code == CommercialRewardErrorCode.acertijoNoDisponible) {
          unawaited(loadForPlace(effectivePlace.id, force: true));
        } else if (mapped.code ==
                CommercialRewardErrorCode.ubicacionComercialNoDisponible ||
            mapped.code == CommercialRewardErrorCode.fueraDelRadio) {
          final cat = catalog;
          if (cat != null && cat.available) {
            unawaited(cat.revalidate(force: true));
          }
        }
      }
      notifyListeners();
      return;
    } on AuthServiceException catch (exception) {
      if (!currentClaim()) return;
      claimStep = effectiveHasRiddle
          ? RewardClaimStep.riddleReady
          : RewardClaimStep.error;
      claimError = exception.kind == AuthFailure.network
          ? const CommercialRewardException(
              CommercialRewardErrorCode.network,
            ).message
          : const CommercialRewardException(
              CommercialRewardErrorCode.session,
            ).message;
      notifyListeners();
      return;
    } on TimeoutException {
      if (!currentClaim()) return;
      claimStep = effectiveHasRiddle
          ? RewardClaimStep.riddleReady
          : RewardClaimStep.error;
      claimError =
          const CommercialRewardException(
            CommercialRewardErrorCode.timeout,
          ).message;
      notifyListeners();
      return;
    } on FormatException {
      if (!currentClaim()) return;
      claimStep = effectiveHasRiddle
          ? RewardClaimStep.riddleReady
          : RewardClaimStep.error;
      claimError =
          const CommercialRewardException(
            CommercialRewardErrorCode.invalidResponse,
          ).message;
      notifyListeners();
      return;
    } catch (_) {
      if (!currentClaim()) return;
      claimStep = effectiveHasRiddle
          ? RewardClaimStep.riddleReady
          : RewardClaimStep.error;
      claimError =
          const CommercialRewardException(
            CommercialRewardErrorCode.unexpected,
          ).message;
      notifyListeners();
      return;
    }

    final refreshed = await refreshMyCoupons(force: true);
    if (currentClaim() && !refreshed) {
      claimRefreshMyCouponsWarning = true;
      notifyListeners();
    }
  }

  void cancelActiveClaim({bool notify = true}) {
    if (_disposed) return;
    ++_claimVersion;
    _locationVerifier.cancel();
    _resetClaimFields();
    if (notify) notifyListeners();
  }

  Future<bool> openLocationSettings() => _locationVerifier.openSettings();

  @override
  void dispose() {
    _disposed = true;
    ++_placeVersion;
    ++_myCouponsVersion;
    ++_claimVersion;
    _acquisitionSeq = 0;
    _myCouponsLastSyncedAt = null;
    _activePlaceLoadFuture = null;
    catalog?.removeListener(_catalogChanged);
    _auth.removeListener(_sessionChanged);
    _locationVerifier.cancel();
    _recentAcquiredByCouponId.clear();
    _knownTokenByCouponId.clear();
    super.dispose();
  }
}
