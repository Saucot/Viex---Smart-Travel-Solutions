import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/commercial_experience.dart';
import '../models/commercial_place.dart';
import '../services/commercial_experience_service.dart';
import '../services/supabase_auth_service.dart';
import 'auth_controller.dart';
import 'commercial_catalog_controller.dart';

class CommercialExperienceController extends ChangeNotifier {
  CommercialExperienceController(
    this._auth,
    this._service, {
    this.catalog,
  }) {
    _auth.addListener(_sessionChanged);
    catalog?.addListener(_catalogChanged);
    _sessionChanged();
  }

  final AuthController _auth;
  final CommercialExperienceService _service;
  final CommercialCatalogController? catalog;

  static const _jwtErrors = {'PGRST301', 'PGRST302', 'PGRST303', '401'};
  static const _permissionErrors = {'42501', '403'};

  (int, String?)? _session;
  int _catalogVersion = 0;
  int _placeVersion = 0;
  int _syncedCatalogRevision = 0;
  bool _awaitingInitialCatalogSync = false;
  bool _disposed = false;

  bool loading = false;
  bool loaded = false;
  String? error;
  List<CommercialExperience> experiences = const [];

  String? activeComercioId;
  bool placeLoading = false;
  bool placeLoaded = false;
  String? placeError;
  List<CommercialExperience> placeExperiences = const [];

  int get sessionRevision => _auth.sessionRevision;
  bool get available => _auth.confirmedProfile != null;

  void _sessionChanged() {
    final session = (_auth.sessionRevision, _auth.confirmedProfile?.id);
    if (session == _session) return;
    _session = session;
    ++_catalogVersion;
    ++_placeVersion;
    _syncedCatalogRevision = catalog?.syncRevision ?? 0;
    _awaitingInitialCatalogSync =
        available && catalog != null && !catalog!.loaded;
    experiences = const [];
    loading = false;
    loaded = false;
    error = null;
    activeComercioId = null;
    placeExperiences = const [];
    placeLoading = false;
    placeLoaded = false;
    placeError = null;
    if (available) {
      unawaited(refresh());
    } else {
      notifyListeners();
    }
  }

  void _catalogChanged() {
    final catalog = this.catalog;
    if (_disposed || catalog == null || !available) return;

    var changed = false;

    if (catalog.loaded) {
      final pruned = _filterEligible(experiences);
      if (pruned.length != experiences.length) {
        experiences = pruned;
        changed = true;
      }
      final currentPlaceId = activeComercioId;
      if (currentPlaceId != null && catalog.find(currentPlaceId) == null) {
        ++_placeVersion;
        if (placeExperiences.isNotEmpty ||
            placeLoading ||
            placeLoaded ||
            placeError != null) {
          placeExperiences = const [];
          placeLoading = false;
          placeLoaded = false;
          placeError = null;
          changed = true;
        }
      }
    }

    if (catalog.syncRevision != _syncedCatalogRevision) {
      final wasInitialSync = _awaitingInitialCatalogSync;
      _awaitingInitialCatalogSync = false;
      _syncedCatalogRevision = catalog.syncRevision;

      if (catalog.loaded && catalog.places.isEmpty) {
        ++_catalogVersion;
        ++_placeVersion;
        experiences = const [];
        loading = false;
        loaded = true;
        error = null;
        placeExperiences = const [];
        placeLoading = false;
        placeLoaded = false;
        placeError = null;
        notifyListeners();
        return;
      }

      if (!wasInitialSync) {
        if (changed) notifyListeners();
        unawaited(refresh(force: true));
        final currentPlaceId = activeComercioId;
        if (currentPlaceId != null && catalog.find(currentPlaceId) != null) {
          unawaited(loadForPlace(currentPlaceId, force: true));
        }
        return;
      }

      if (!loaded && !loading && error != null) {
        if (changed) notifyListeners();
        unawaited(refresh(force: true));
        return;
      }
    }

    if (changed) {
      notifyListeners();
    }
  }

  List<CommercialExperience> _filterEligible(
    Iterable<CommercialExperience> items,
  ) {
    final catalog = this.catalog;
    if (catalog == null || !catalog.loaded) {
      return List.unmodifiable(items);
    }
    final eligibleIds = {for (final place in catalog.places) place.id};
    return List.unmodifiable(
      items.where((item) => eligibleIds.contains(item.comercioId)),
    );
  }

  Future<List<CommercialExperience>?> _loadWithRetry(
    Future<List<CommercialExperience>> Function(String token) run,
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
      // Un único refresh y reintento ante rechazo de JWT; si persiste, no
      // se destruye una sesión que Auth todavía considera válida.
      final freshToken = await _auth.validAccessToken(forceRefresh: true);
      if (!current()) return null;
      if (freshToken == null) {
        throw const AuthServiceException(AuthFailure.session);
      }
      return await run(freshToken);
    }
  }

  Future<void> refresh({bool force = false}) async {
    if (_disposed || !available) return;
    if (loading && !force) return;
    final catalog = this.catalog;
    if (catalog != null && catalog.loaded && catalog.places.isEmpty) {
      ++_catalogVersion;
      experiences = const [];
      loading = false;
      loaded = true;
      error = null;
      notifyListeners();
      return;
    }
    final session = _session;
    final version = ++_catalogVersion;
    bool current() =>
        !_disposed && available && _session == session && version == _catalogVersion;

    loading = true;
    error = null;
    notifyListeners();
    try {
      final items = await _loadWithRetry(
        (token) => _service.load(token, isCurrent: current),
        current,
      );
      if (items == null || !current()) return;
      experiences = _filterEligible(items);
      loaded = true;
    } on PostgrestException catch (exception) {
      if (current()) {
        if (_permissionErrors.contains(exception.code)) {
          experiences = const [];
          loaded = false;
          error = 'La cuenta no tiene acceso al catálogo de experiencias.';
        } else if (_jwtErrors.contains(exception.code)) {
          experiences = const [];
          loaded = false;
          error =
              'La sesión no pudo validarse con el catálogo de experiencias. Inténtalo de nuevo o vuelve a iniciar sesión.';
        } else {
          error =
              'No se pudo consultar el catálogo de experiencias. Inténtalo de nuevo.';
        }
      }
    } on AuthServiceException catch (exception) {
      if (current()) {
        if (exception.kind != AuthFailure.network) {
          experiences = const [];
          loaded = false;
        }
        error = exception.kind == AuthFailure.network
            ? 'Revisa tu conexión y vuelve a consultar las experiencias.'
            : 'La sesión no permite consultar las experiencias comerciales.';
      }
    } catch (_) {
      if (current()) {
        error =
            'No se pudo conectar con el catálogo de experiencias. Inténtalo de nuevo.';
      }
    } finally {
      if (current()) {
        loading = false;
        notifyListeners();
      }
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
      placeExperiences = const [];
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
      placeExperiences = const [];
      placeLoaded = false;
      placeError = null;
    }
    bool current() =>
        !_disposed &&
        available &&
        _session == session &&
        activeComercioId == comercioId &&
        version == _placeVersion &&
        (catalog == null || !catalog.loaded || catalog.find(comercioId) != null);

    placeLoading = true;
    placeError = null;
    notifyListeners();
    try {
      final items = await _loadWithRetry(
        (token) =>
            _service.load(token, comercioId: comercioId, isCurrent: current),
        current,
      );
      if (items == null || !current()) return;
      placeExperiences = List.unmodifiable(
        items.where((item) => item.comercioId == comercioId),
      );
      placeLoaded = true;
    } on PostgrestException catch (exception) {
      if (current()) {
        if (_permissionErrors.contains(exception.code)) {
          placeExperiences = const [];
          placeLoaded = false;
          placeError =
              'La cuenta no tiene acceso a las experiencias de este establecimiento.';
        } else if (_jwtErrors.contains(exception.code)) {
          placeExperiences = const [];
          placeLoaded = false;
          placeError =
              'La sesión no pudo validarse al consultar las experiencias. Inténtalo de nuevo o vuelve a iniciar sesión.';
        } else {
          placeError =
              'No se pudieron consultar las experiencias del establecimiento. Inténtalo de nuevo.';
        }
      }
    } on AuthServiceException catch (exception) {
      if (current()) {
        if (exception.kind != AuthFailure.network) {
          placeExperiences = const [];
          placeLoaded = false;
        }
        placeError = exception.kind == AuthFailure.network
            ? 'Revisa tu conexión y vuelve a consultar las experiencias.'
            : 'La sesión no permite consultar las experiencias comerciales.';
      }
    } catch (_) {
      if (current()) {
        placeError =
            'No se pudo conectar para consultar las experiencias. Inténtalo de nuevo.';
      }
    } finally {
      if (current()) {
        placeLoading = false;
        notifyListeners();
      }
    }
  }

  void clearPlaceSilentlyIfMatches(String comercioId) {
    if (activeComercioId != comercioId) return;
    ++_placeVersion;
    activeComercioId = null;
    placeExperiences = const [];
    placeLoading = false;
    placeLoaded = false;
    placeError = null;
  }

  Iterable<({CommercialExperience experience, CommercialPlace place})>
  associatedWith(
    CommercialCatalogController catalog, {
    String query = '',
    String? category,
  }) {
    final normalizedQuery = commercialSearchKey(query);
    final normalizedCategory = category == null
        ? null
        : commercialSearchKey(category);
    final results =
        <({CommercialExperience experience, CommercialPlace place})>[];
    for (final experience in experiences) {
      final place = catalog.find(experience.comercioId);
      if (place == null) continue;
      if (normalizedCategory != null &&
          commercialSearchKey(place.category ?? '') != normalizedCategory) {
        continue;
      }
      if (normalizedQuery.isNotEmpty) {
        final haystack = commercialSearchKey(
          [
            experience.title,
            experience.description,
            place.name,
            ?place.category,
          ].join(' '),
        );
        if (!haystack.contains(normalizedQuery)) continue;
      }
      results.add((experience: experience, place: place));
    }
    return results;
  }

  @override
  void dispose() {
    _disposed = true;
    ++_catalogVersion;
    ++_placeVersion;
    catalog?.removeListener(_catalogChanged);
    _auth.removeListener(_sessionChanged);
    super.dispose();
  }
}
