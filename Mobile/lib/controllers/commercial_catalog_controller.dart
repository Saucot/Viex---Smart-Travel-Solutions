import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/commercial_place.dart';
import '../models/device_location.dart';
import '../services/commercial_catalog_service.dart';
import '../services/supabase_auth_service.dart';
import 'auth_controller.dart';

class CommercialCatalogController extends ChangeNotifier {
  CommercialCatalogController(
    this._auth,
    this._service, {
    DateTime Function()? clock,
    this.minRevalidateInterval = const Duration(seconds: 30),
  }) : _clock = clock ?? DateTime.now {
    _auth.addListener(_sessionChanged);
    _sessionChanged();
  }

  final AuthController _auth;
  final CommercialCatalogService _service;
  final DateTime Function() _clock;
  final Duration minRevalidateInterval;
  (int, String?)? _session;
  DateTime? _lastSyncedAt;
  int _version = 0;
  int _syncRevision = 0;
  bool _disposed = false;
  bool loading = false;
  bool loaded = false;
  String? error;
  List<CommercialPlace> places = const [];

  int get sessionRevision => _auth.sessionRevision;
  int get syncRevision => _syncRevision;
  bool get available => _auth.confirmedProfile != null;
  CommercialPlace? find(String id) =>
      places.where((place) => place.id == id).firstOrNull;

  void _sessionChanged() {
    final session = (_auth.sessionRevision, _auth.confirmedProfile?.id);
    if (session == _session) return;
    _session = session;
    ++_version;
    _lastSyncedAt = null;
    places = const [];
    loading = false;
    loaded = false;
    error = null;
    if (available) {
      unawaited(refresh());
    } else {
      notifyListeners();
    }
  }

  static const _jwtErrors = {'PGRST301', 'PGRST302', 'PGRST303', '401'};
  static const _permissionErrors = {'42501', '403'};

  /// Revalida el catálogo elegible si la sesión está disponible, no hay una
  /// consulta en curso y transcurrió al menos [minRevalidateInterval] desde
  /// la última sincronización satisfactoria (o si [force] es true).
  Future<void> revalidate({bool force = false}) async {
    if (_disposed || !available || loading) return;
    final lastSyncedAt = _lastSyncedAt;
    if (!force && lastSyncedAt != null) {
      final elapsed = _clock().toUtc().difference(lastSyncedAt);
      if (!elapsed.isNegative && elapsed < minRevalidateInterval) return;
    }
    await refresh();
  }

  Future<void> refresh() async {
    if (_disposed || !available || loading) return;
    final version = ++_version;
    bool current() => !_disposed && version == _version && available;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final token = await _auth.validAccessToken();
      if (!current()) return;
      if (token == null) throw const AuthServiceException(AuthFailure.session);
      List<CommercialPlace> items;
      try {
        items = await _service.load(token, isCurrent: current);
      } on PostgrestException catch (exception) {
        if (!current()) return;
        if (!_jwtErrors.contains(exception.code)) rethrow;
        // Un único refresh y reintento ante rechazo de JWT; si persiste, no
        // se destruye una sesión que Auth todavía considera válida.
        final freshToken = await _auth.validAccessToken(forceRefresh: true);
        if (!current()) return;
        if (freshToken == null) {
          throw const AuthServiceException(AuthFailure.session);
        }
        items = await _service.load(freshToken, isCurrent: current);
      }
      if (!current()) return;
      places = List.unmodifiable(items);
      loaded = true;
      _syncRevision++;
      _lastSyncedAt = _clock().toUtc();
    } on PostgrestException catch (exception) {
      if (current()) {
        if (_permissionErrors.contains(exception.code)) {
          places = const [];
          loaded = false;
          _lastSyncedAt = null;
          error = 'La cuenta no tiene acceso al catálogo comercial.';
        } else if (_jwtErrors.contains(exception.code)) {
          places = const [];
          loaded = false;
          _lastSyncedAt = null;
          error =
              'La sesión no pudo validarse con el catálogo comercial. Inténtalo de nuevo o vuelve a iniciar sesión.';
        } else {
          error = 'No se pudo consultar el catálogo. Inténtalo de nuevo.';
        }
      }
    } on AuthServiceException catch (exception) {
      if (current()) {
        if (exception.kind != AuthFailure.network) {
          places = const [];
          loaded = false;
          _lastSyncedAt = null;
        }
        error = exception.kind == AuthFailure.network
            ? 'Revisa tu conexión y vuelve a consultar el catálogo.'
            : 'La sesión no permite consultar el catálogo comercial.';
      }
    } catch (_) {
      if (current()) {
        error = 'No se pudo conectar con el catálogo. Inténtalo de nuevo.';
      }
    } finally {
      if (current()) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Iterable<CommercialPlace> matching(String query, String? category) {
    final key = commercialSearchKey(query);
    return places.where(
      (place) =>
          (category == null ||
              commercialSearchKey(place.category ?? '') ==
                  commercialSearchKey(category)) &&
          commercialSearchKey(
            [
              place.name,
              ?place.category,
              ?place.description,
              ?place.address,
            ].join(' '),
          ).contains(key),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _auth.removeListener(_sessionChanged);
    super.dispose();
  }
}

/// Identifica nombres normalizados repetidos entre registros con distinto UUID.
Set<String> duplicateCommercialNames(Iterable<CommercialPlace> places) {
  final seen = <String, String>{};
  final duplicates = <String>{};
  for (final place in places) {
    final key = commercialSearchKey(place.name);
    final firstId = seen.putIfAbsent(key, () => place.id);
    if (firstId != place.id) duplicates.add(key);
  }
  return duplicates;
}

/// Selección determinista para Inicio: prioriza diversidad de categorías,
/// ubicación registrada/utilizable e información comercial disponible.
/// No sugiere popularidad, valoración ni recomendación de IA.
List<CommercialPlace> selectFeaturedCommercialPlaces(
  Iterable<CommercialPlace> places, {
  int limit = 3,
  String? Function(String? category)? categoryGroupOf,
}) {
  if (limit <= 0) return const [];
  final candidates = places.toList(growable: false);
  if (candidates.isEmpty) return const [];

  int locationRank(CommercialPlace place) => switch (place.source) {
    CommercialLocationSource.registered => 0,
    CommercialLocationSource.legacy => 1,
    CommercialLocationSource.unavailable ||
    CommercialLocationSource.ambiguous => 2,
  };

  int detailScore(CommercialPlace place) =>
      (place.category != null ? 1 : 0) +
      (place.description != null ? 1 : 0) +
      (place.address != null ? 1 : 0);

  final ordered = [...candidates]
    ..sort((a, b) {
      final location = locationRank(a).compareTo(locationRank(b));
      if (location != 0) return location;
      final detail = detailScore(b).compareTo(detailScore(a));
      if (detail != 0) return detail;
      final name = commercialSearchKey(
        a.name,
      ).compareTo(commercialSearchKey(b.name));
      return name == 0 ? a.id.compareTo(b.id) : name;
    });

  final selected = <CommercialPlace>[];
  final selectedIds = <String>{};
  final seenGroups = <String>{};
  String? groupKey(CommercialPlace place) {
    final mapped = categoryGroupOf?.call(place.category);
    if (mapped != null && mapped.isNotEmpty) return mapped;
    final raw = commercialSearchKey(place.category ?? '');
    return raw.isEmpty ? null : raw;
  }

  for (final place in ordered) {
    if (selected.length >= limit) break;
    final group = groupKey(place);
    if (group != null && seenGroups.add(group)) {
      selected.add(place);
      selectedIds.add(place.id);
    }
  }
  for (final place in ordered) {
    if (selected.length >= limit) break;
    if (selectedIds.add(place.id)) {
      selected.add(place);
    }
  }
  return List.unmodifiable(selected);
}

const commercialPositionMaxAge = Duration(minutes: 2);

bool usableCommercialPosition(DeviceLocation location, DateTime now) {
  final age = now.toUtc().difference(location.timestamp);
  final accuracy = location.horizontalAccuracy;
  return !age.isNegative &&
      age < commercialPositionMaxAge &&
      accuracy != null &&
      accuracy <= 1000;
}

List<({CommercialPlace place, double meters})> commercialDistances(
  Iterable<CommercialPlace> places,
  DeviceLocation location,
) =>
    [
      for (final place in places)
        if (place.point case final point?)
          (
            place: place,
            meters: Geolocator.distanceBetween(
              location.latitude,
              location.longitude,
              point.latitude,
              point.longitude,
            ),
          ),
    ]..sort((a, b) {
      final distance = a.meters.compareTo(b.meters);
      return distance == 0 ? a.place.id.compareTo(b.place.id) : distance;
    });

String commercialDistanceLabel(double meters) => meters < 1000
    ? '${meters.floor()} m'
    : '${(meters / 1000).toStringAsFixed(1)} km';
