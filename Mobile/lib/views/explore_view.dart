import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../controllers/auth_controller.dart';
import '../controllers/commercial_catalog_controller.dart';
import '../controllers/commercial_experience_controller.dart';
import '../controllers/commercial_rewards_controller.dart';
import '../controllers/gps_controller.dart';
import '../controllers/gps_lifecycle_binding.dart';
import '../models/commercial_place.dart';
import '../models/device_location.dart';
import '../services/device_location_service.dart';
import 'commercial_catalog_view.dart';
import 'commercial_map_view.dart';
import 'gps_view.dart';
import 'widgets/demo_experience.dart';
import 'widgets/natural_experiences.dart';
import 'widgets/natural_ui.dart';
import 'widgets/viex_ui.dart';

enum ExploreSortMode { alphabetical, distance }

/// Conserva la búsqueda mientras se navega entre pestañas de la misma sesión.
class ExploreSearchState {
  int? _sessionRevision;
  String _query = '';
  String? _category;
  ExploreSortMode _sortMode = ExploreSortMode.alphabetical;

  void _resetFor(int revision) {
    if (_sessionRevision == revision) return;
    _sessionRevision = revision;
    _query = '';
    _category = null;
    _sortMode = ExploreSortMode.alphabetical;
  }
}

class ExploreView extends StatefulWidget {
  const ExploreView({
    super.key,
    required this.authController,
    required this.search,
    this.catalog,
    this.experiences,
    this.rewards,
    this.proximityService,
    this.now,
  });
  final AuthController authController;
  final ExploreSearchState search;
  final CommercialCatalogController? catalog;
  final CommercialExperienceController? experiences;
  final CommercialRewardsController? rewards;
  final DeviceLocationService? proximityService;
  final DateTime Function()? now;
  @override
  State<ExploreView> createState() => _ExploreViewState();
}

class _ExploreViewState extends State<ExploreView> with RouteAware {
  late final _gps = GpsController(
    widget.proximityService ?? GeolocatorDeviceLocationService(),
  );
  late final GpsLifecycleBinding _lifecycle;
  ModalRoute<dynamic>? _route;
  Timer? _expiry;
  int _limit = 8;
  int _experienceLimit = 6;
  bool _catalogRevalidateScheduled = false;
  bool get _live => widget.catalog?.available ?? false;
  late final TextEditingController _search;
  ExploreSearchState get _state => widget.search;
  AuthController get _auth => widget.authController;
  bool get _demo =>
      _auth.status == AuthStatus.unauthenticated &&
      !_auth.isLoading &&
      _auth.user == null;

  @override
  void initState() {
    super.initState();
    _state._resetFor(_auth.sessionRevision);
    _search = TextEditingController(text: _state._query);
    _auth.addListener(_updateSession);
    _gps.addListener(_updatePosition);
    _lifecycle = GpsLifecycleBinding(
      _gps,
      isCurrent: () => _route?.isCurrent ?? true,
    );
    _scheduleCatalogRevalidate();
  }

  void _scheduleCatalogRevalidate() {
    final catalog = widget.catalog;
    if (_catalogRevalidateScheduled || catalog == null || !catalog.available) {
      return;
    }
    _catalogRevalidateScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _catalogRevalidateScheduled = false;
      if (!mounted || !(_route?.isCurrent ?? true)) return;
      final currentCatalog = widget.catalog;
      if (currentCatalog != null && currentCatalog.available) {
        unawaited(currentCatalog.revalidate());
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route == _route) return;
    gpsRouteObserver.unsubscribe(this);
    _route = route;
    if (route != null) gpsRouteObserver.subscribe(this, route);
  }

  @override
  void didPushNext() {
    if (_gps.isBusy) _gps.cancelReading();
  }

  @override
  void didPopNext() {
    _gps.activate();
    _scheduleCatalogRevalidate();
  }

  DateTime _nowUtc() => (widget.now ?? DateTime.now)().toUtc();

  void _updatePosition() {
    _expiry?.cancel();
    _expiry = null;
    final location = _gps.location;
    final now = _nowUtc();
    if (location == null || !usableCommercialPosition(location, now)) return;
    final remaining = location.timestamp
        .add(commercialPositionMaxAge)
        .difference(now);
    if (remaining > Duration.zero) {
      _expiry = Timer(remaining, _onPositionExpiry);
    }
  }

  void _onPositionExpiry() {
    if (!mounted) return;
    final location = _gps.location;
    if (location == null) return;
    final remaining = location.timestamp
        .add(commercialPositionMaxAge)
        .difference(_nowUtc());
    if (remaining > Duration.zero) {
      _expiry = Timer(remaining, _onPositionExpiry);
      return;
    }
    setState(() {});
  }

  void _updateSession() {
    if (_state._sessionRevision == _auth.sessionRevision) return;
    _gps.cancelReading();
    setState(() {
      _limit = 8;
      _experienceLimit = 6;
      _state._resetFor(_auth.sessionRevision);
      _search.clear();
    });
  }

  @override
  void dispose() {
    _auth.removeListener(_updateSession);
    gpsRouteObserver.unsubscribe(this);
    _expiry?.cancel();
    _gps.removeListener(_updatePosition);
    _lifecycle.dispose();
    _gps.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _filters() async {
    final revision = _auth.sessionRevision;
    final wasDemo = _demo;
    final selected = await showModalBottomSheet<({String? category})>(
      context: context,
      useSafeArea: true,
      builder: (sheet) => ListenableBuilder(
        listenable: Listenable.merge([_auth, widget.catalog]),
        builder: (_, _) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  wasDemo
                      ? 'Filtrar catálogo de demostración'
                      : 'Filtrar por categoría',
                  style: Theme.of(sheet).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                if (_auth.sessionRevision != revision ||
                    (wasDemo ? !_demo : !_live))
                  const Text(
                    'Los filtros ya no están disponibles en esta sesión.',
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final category in <String?>{
                        null,
                        if (wasDemo)
                          ...demoExperiences.map((item) => item.category)
                        else
                          ..._commercialCategories(),
                      })
                        ChoiceChip(
                          label: Text(category ?? 'Todas'),
                          selected: wasDemo
                              ? _state._category == category
                              : commercialSearchKey(_state._category ?? '') ==
                                    commercialSearchKey(category ?? ''),
                          onSelected: (_) =>
                              Navigator.of(sheet).pop((category: category)),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted ||
        selected == null ||
        (wasDemo ? !_demo : !_live) ||
        _auth.sessionRevision != revision) {
      return;
    }
    setState(() {
      _state._category = selected.category;
      _limit = 8;
      _experienceLimit = 6;
    });
  }

  Iterable<String> _commercialCategories() {
    final labels = <String, String>{};
    for (final place in widget.catalog!.places) {
      if (place.category case final category?) {
        labels.putIfAbsent(commercialSearchKey(category), () => category);
      }
    }
    final keys = labels.keys.toList()..sort();
    return keys.map((key) => labels[key]!);
  }

  void _clearSearch() {
    _limit = 8;
    _experienceLimit = 6;
    _search.clear();
    _state._query = '';
  }

  void _clearFilters() {
    setState(() {
      _clearSearch();
      _state._category = null;
    });
  }

  void _selectCategory(String? category) {
    setState(() {
      _state._category = category;
      _limit = 8;
      _experienceLimit = 6;
    });
  }

  void _selectSortMode(ExploreSortMode mode, {required bool hasPoints}) {
    setState(() {
      _state._sortMode = mode;
      _limit = 8;
    });
    if (mode == ExploreSortMode.distance && hasPoints) {
      final location = _gps.location;
      final valid =
          location != null && usableCommercialPosition(location, _nowUtc());
      if (!valid && !_gps.isBusy) {
        unawaited(_gps.obtainLocation());
      }
    }
  }

  Widget _mapAccessCard(CommercialCatalogController catalog) {
    final total = catalog.places.length;
    final located = catalog.places.where((place) => place.point != null).length;
    final groups = groupCommercialPoints(catalog.places).length;
    final subtitle = catalog.loading && total == 0
        ? 'Consultando ubicaciones comerciales…'
        : located == 0
        ? 'Sin ubicaciones comerciales disponibles todavía'
        : located == groups
        ? '$located de $total establecimientos con ubicación en el mapa'
        : '$located de $total establecimientos con ubicación ($groups marcadores distintos)';
    return NaturalCard(
      color: ViexPalette.sky,
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const ExcludeSemantics(
            child: Icon(Icons.map_outlined, color: ViexPalette.blueDeep),
          ),
          title: const Text('Mapa general'),
          subtitle: Text(subtitle),
          trailing: const ExcludeSemantics(child: Icon(Icons.chevron_right)),
          onTap: () => context.push('/mapa?vista=general'),
        ),
      ),
    );
  }

  Widget _unifiedCommercialCatalog() {
    final catalog = widget.catalog!;
    final matches = catalog.matching(_state._query, _state._category).toList();
    final duplicateNames = duplicateCommercialNames(catalog.places);
    final hasPoints = catalog.places.any((place) => place.point != null);
    final location = _gps.location;
    final validPosition =
        location != null && usableCommercialPosition(location, _nowUtc());
    final byDistance = _state._sortMode == ExploreSortMode.distance;
    final activeDistances = byDistance && validPosition
        ? commercialDistances(matches, location)
        : null;
    final withoutPoint = byDistance && validPosition
        ? matches.where((place) => place.point == null).toList(growable: false)
        : const <CommercialPlace>[];

    final rows = <({CommercialPlace place, CommercialDistance? distance})>[
      if (activeDistances != null && location != null) ...[
        for (final item in activeDistances)
          (
            place: item.place,
            distance: (
              meters: item.meters,
              horizontalAccuracy: location.horizontalAccuracy!,
              approximate:
                  location.accuracyStatus ==
                  DeviceLocationAccuracy.approximate,
              timestamp: location.timestamp,
              revision: catalog.sessionRevision,
              point: item.place.point!,
            ),
          ),
        for (final place in withoutPoint) (place: place, distance: null),
      ] else
        for (final place in matches) (place: place, distance: null),
    ];

    final hasActiveFilter =
        _state._query.trim().isNotEmpty || _state._category != null;
    final countLabel = hasActiveFilter
        ? '${matches.length} de ${catalog.places.length} establecimientos'
        : catalog.places.length == 1
        ? '1 establecimiento'
        : '${catalog.places.length} establecimientos';
    final mutedStyle = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: ViexPalette.muted);

    return NaturalSection(
      title: 'Establecimientos',
      action: IconButton(
        tooltip: 'Actualizar catálogo',
        onPressed: catalog.loading ? null : catalog.refresh,
        icon: const Icon(Icons.refresh),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CommercialCatalogFeedback(catalog: catalog),
          if (catalog.places.isNotEmpty) ...[
            Text(countLabel, style: mutedStyle),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ChoiceChip(
                  label: const Text('Alfabético'),
                  selected: _state._sortMode == ExploreSortMode.alphabetical,
                  onSelected: (_) => _selectSortMode(
                    ExploreSortMode.alphabetical,
                    hasPoints: hasPoints,
                  ),
                ),
                ChoiceChip(
                  label: const Text('Por distancia'),
                  selected: byDistance,
                  onSelected: hasPoints
                      ? (_) => _selectSortMode(
                          ExploreSortMode.distance,
                          hasPoints: hasPoints,
                        )
                      : null,
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          if (catalog.places.isNotEmpty &&
              ((byDistance && hasPoints) || _gps.status == GpsStatus.loading))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: NaturalCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Ordenados por distancia aproximada en línea recta, sin límite de radio.',
                    ),
                    const SizedBox(height: 6),
                    if (catalog.loading && !hasPoints)
                      const Text('Consultando ubicaciones del catálogo…')
                    else if (!catalog.loading &&
                        catalog.error == null &&
                        catalog.loaded &&
                        !hasPoints)
                      const Text(
                        'Todavía no hay ubicaciones comerciales disponibles.',
                      ),
                    if (_gps.status == GpsStatus.loading) ...[
                      const SizedBox(height: 4),
                      const LinearProgressIndicator(
                        semanticsLabel: 'Obteniendo tu ubicación',
                      ),
                    ],
                    if (_gps.message case final message?) ...[
                      const SizedBox(height: 6),
                      Semantics(liveRegion: true, child: Text(message)),
                    ],
                    if (_gps.failure == DeviceLocationFailure.deniedForever ||
                        _gps.failure == DeviceLocationFailure.serviceDisabled)
                      TextButton(
                        onPressed: _gps.openSettings,
                        child: const Text('Abrir ajustes'),
                      ),
                    if (hasPoints && location != null && !validPosition) ...[
                      const SizedBox(height: 6),
                      Semantics(
                        liveRegion: true,
                        child: const Text(
                          'La lectura es antigua o poco precisa. Se muestra el orden alfabético hasta actualizar tu ubicación.',
                        ),
                      ),
                    ],
                    if (hasPoints && validPosition) ...[
                      if (location.accuracyStatus ==
                          DeviceLocationAccuracy.approximate)
                        const Text('Android compartió tu ubicación aproximada.'),
                      Text(
                        'Precisión informada: ±${commercialDistanceLabel(location.horizontalAccuracy!)}.',
                        style: mutedStyle,
                      ),
                      if (withoutPoint.isNotEmpty)
                        Text(
                          withoutPoint.length == 1
                              ? '1 establecimiento sin ubicación aparece al final.'
                              : '${withoutPoint.length} establecimientos sin ubicación aparecen al final.',
                          style: mutedStyle,
                        ),
                    ],
                    const SizedBox(height: 4),
                    TextButton.icon(
                      icon: const Icon(Icons.my_location_outlined),
                      label: Text(
                        location == null
                            ? 'Usar mi ubicación'
                            : 'Actualizar mi ubicación',
                      ),
                      onPressed: !hasPoints || _gps.isBusy
                          ? null
                          : _gps.obtainLocation,
                    ),
                  ],
                ),
              ),
            )
          else if (hasPoints)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: TextButton.icon(
                icon: const Icon(Icons.my_location_outlined),
                label: Text(
                  location == null
                      ? 'Ordenar por mi ubicación'
                      : 'Actualizar mi ubicación',
                ),
                onPressed: _gps.isBusy
                    ? null
                    : () {
                        setState(() {
                          _state._sortMode = ExploreSortMode.distance;
                          _limit = 8;
                        });
                        unawaited(_gps.obtainLocation());
                      },
              ),
            ),
          if (catalog.places.isNotEmpty && matches.isEmpty) ...[
            Semantics(
              liveRegion: true,
              child: const Text(
                'No hay establecimientos que coincidan con la búsqueda.',
              ),
            ),
            if (hasActiveFilter)
              TextButton(
                onPressed: _clearFilters,
                child: const Text('Limpiar filtros'),
              ),
          ],
          for (final item in rows.take(_limit))
            CommercialRow(
              place: item.place,
              distance: item.distance,
              showLocationHint: duplicateNames.contains(
                commercialSearchKey(item.place.name),
              ),
              showUnavailableLocation: byDistance && validPosition,
            ),
          if (rows.length > _limit)
            TextButton(
              onPressed: () => setState(() => _limit += 8),
              child: const Text('Ver más establecimientos'),
            ),
        ],
      ),
    );
  }

  Widget _commercialExperiencesSection() {
    final catalog = widget.catalog!;
    final experiences = widget.experiences!;
    final allAssociated = experiences
        .associatedWith(catalog)
        .toList(growable: false);
    final matches = experiences
        .associatedWith(
          catalog,
          query: _state._query,
          category: _state._category,
        )
        .toList(growable: false);
    final waitingCatalog = !catalog.loaded && catalog.loading;
    final isLoading = experiences.loading || waitingCatalog;
    final hasActiveFilter =
        _state._query.trim().isNotEmpty || _state._category != null;
    final mutedStyle = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: ViexPalette.muted);
    final countLabel = hasActiveFilter
        ? '${matches.length} de ${allAssociated.length} experiencias'
        : allAssociated.length == 1
        ? '1 experiencia'
        : '${allAssociated.length} experiencias';

    return NaturalSection(
      title: 'Experiencias',
      action: IconButton(
        tooltip: 'Actualizar experiencias',
        onPressed: (experiences.loading || catalog.loading)
            ? null
            : () => unawaited(experiences.refreshWithCatalog()),
        icon: const Icon(Icons.refresh),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isLoading)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: LinearProgressIndicator(
                semanticsLabel: 'Consultando experiencias comerciales',
              ),
            ),
          if (experiences.error case final error?)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Semantics(
                liveRegion: true,
                child: NaturalCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(error),
                      if (experiences.loaded && allAssociated.isNotEmpty)
                        const Text(
                          'Se conserva la última consulta disponible.',
                        ),
                      TextButton(
                        onPressed: (experiences.loading || catalog.loading)
                            ? null
                            : () => unawaited(experiences.refreshWithCatalog()),
                        child: const Text('Reintentar'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (!isLoading &&
              experiences.error == null &&
              experiences.loaded &&
              catalog.loaded &&
              allAssociated.isEmpty)
            Semantics(
              liveRegion: true,
              child: const NaturalCard(
                child: Text(
                  'Todavía no hay experiencias comerciales publicadas.',
                ),
              ),
            ),
          if (allAssociated.isNotEmpty) ...[
            Text(countLabel, style: mutedStyle),
            const SizedBox(height: 8),
            if (matches.isEmpty) ...[
              Semantics(
                liveRegion: true,
                child: const Text(
                  'No hay experiencias que coincidan con la búsqueda.',
                ),
              ),
              if (hasActiveFilter)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: _clearFilters,
                    child: const Text('Limpiar filtros'),
                  ),
                ),
            ] else ...[
              for (final item in matches.take(_experienceLimit))
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: CommercialExperienceCard(
                    experience: item.experience,
                    place: item.place,
                    descriptionMaxLines: 3,
                    onTap: () => openCommercialPlace(context, item.place),
                  ),
                ),
              if (matches.length > _experienceLimit)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => setState(() => _experienceLimit += 6),
                    child: const Text('Ver más experiencias'),
                  ),
                ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _myCouponsCard() => NaturalCard(
    color: ViexPalette.ivory,
    child: Material(
      type: MaterialType.transparency,
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const ExcludeSemantics(
          child: Icon(
            Icons.confirmation_number_outlined,
            color: ViexPalette.blueDeep,
          ),
        ),
        title: const Text('Mis cupones'),
        subtitle: const Text(
          'Revisa tus recompensas obtenidas y códigos QR individuales.',
        ),
        trailing: const ExcludeSemantics(child: Icon(Icons.chevron_right)),
        onTap: () => context.push('/mis-cupones'),
      ),
    ),
  );

  Widget _couponSecondaryCard() => NaturalCard(
    color: ViexPalette.ivory,
    child: Material(
      type: MaterialType.transparency,
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const ExcludeSemantics(
          child: Icon(Icons.qr_code_scanner, color: ViexPalette.blueDeep),
        ),
        title: const Text('Consultar cupón'),
        subtitle: const Text('Consulta la vigencia de un cupón VIEX.'),
        trailing: const ExcludeSemantics(child: Icon(Icons.chevron_right)),
        onTap: () => context.push('/cupones/consultar'),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => NaturalScaffold(
    title: 'Explorar',
    active: 1,
    auth: widget.authController,
    body: ListenableBuilder(
      listenable: Listenable.merge([
        _auth,
        widget.catalog,
        widget.experiences,
        _gps,
      ]),
      builder: (context, _) {
        final demo = _demo;
        final live = _live;
        final searchEnabled = demo || live;
        final query = _search.text
            .trim()
            .replaceAll(RegExp(r'\s+'), ' ')
            .toLowerCase();
        final demoMatches = demoExperiences
            .where(
              (item) =>
                  (_state._category == null ||
                      item.category == _state._category) &&
                  '${item.title} ${item.description}'.toLowerCase().contains(
                    query,
                  ),
            )
            .toList();
        final categories = live
            ? _commercialCategories().toList(growable: false)
            : const <String>[];
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          children: [
            TextField(
              controller: _search,
              enabled: searchEnabled,
              onChanged: (text) => setState(() {
                _state._query = text;
                _limit = 8;
                _experienceLimit = 6;
              }),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: live
                    ? (widget.experiences != null
                          ? 'Buscar establecimientos y experiencias'
                          : 'Buscar establecimientos')
                    : 'Buscar lugares, experiencias…',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_search.text.isNotEmpty)
                      IconButton(
                        tooltip: 'Limpiar búsqueda',
                        onPressed: searchEnabled
                            ? () => setState(_clearSearch)
                            : null,
                        icon: const Icon(Icons.close),
                      ),
                    IconButton(
                      tooltip: 'Filtros',
                      onPressed: searchEnabled ? _filters : null,
                      icon: const Icon(Icons.filter_list),
                    ),
                  ],
                ),
              ),
            ),
            if (!searchEnabled)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
                child: Text(
                  _auth.isLoading
                      ? 'Comprobando sesión…'
                      : 'La búsqueda y los filtros estarán disponibles con el catálogo.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: ViexPalette.muted),
                ),
              ),
            if (live && categories.isNotEmpty) ...[
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      label: const Text('Todas'),
                      selected: _state._category == null,
                      onSelected: (_) => _selectCategory(null),
                    ),
                    for (final category in categories) ...[
                      const SizedBox(width: 8),
                      ChoiceChip(
                        avatar: ExcludeSemantics(
                          child: Icon(
                            commercialCategoryIcon(category),
                            size: 18,
                          ),
                        ),
                        label: Text(category),
                        selected:
                            commercialSearchKey(_state._category ?? '') ==
                            commercialSearchKey(category),
                        onSelected: (_) => _selectCategory(category),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (searchEnabled && _state._category != null) ...[
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: InputChip(
                  label: Text(_state._category!),
                  deleteButtonTooltipMessage: 'Quitar filtro',
                  onDeleted: () => setState(() {
                    _state._category = null;
                    _limit = 8;
                    _experienceLimit = 6;
                  }),
                ),
              ),
            ],
            const SizedBox(height: 14),
            if (live)
              _mapAccessCard(widget.catalog!)
            else
              NaturalMapCard(
                title: 'Mapa general',
                actionLabel: 'Expandir mapa',
                tooltip: 'Abrir mapa Mapbox',
                onOpen: () => context.push('/mapa?vista=general'),
              ),
            const SizedBox(height: 20),
            if (live)
              _unifiedCommercialCatalog()
            else ...[
              const NaturalSection(
                title: 'Lugares turísticos',
                child: NaturalCard(
                  child: Text('El catálogo de lugares aún no está disponible.'),
                ),
              ),
              const NaturalSection(
                title: 'Lugares por distancia',
                child: NaturalCard(
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.near_me_outlined),
                    title: Text('Sin ubicaciones verificadas'),
                    subtitle: Text(
                      'Las distancias estarán disponibles con un catálogo de lugares georreferenciados.',
                    ),
                  ),
                ),
              ),
            ],
            if (demo)
              NaturalSection(
                title: 'Experiencias',
                child: demoMatches.isEmpty
                    ? NaturalCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('No hay experiencias que coincidan.'),
                            TextButton(
                              onPressed: _clearFilters,
                              child: const Text('Restaurar catálogo'),
                            ),
                          ],
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Catálogo de demostración'),
                          const SizedBox(height: 8),
                          ExperienceStrip(experiences: demoMatches, wide: true),
                        ],
                      ),
              )
            else if (live && widget.experiences != null)
              _commercialExperiencesSection()
            else if (!live)
              const NaturalSection(
                title: 'Experiencias',
                child: NaturalCard(
                  child: Text(
                    'El catálogo de experiencias aún no está disponible.',
                  ),
                ),
              ),
            NaturalSection(
              title: 'Herramientas',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (live && widget.rewards != null) ...[
                    _myCouponsCard(),
                    const SizedBox(height: 10),
                  ],
                  _couponSecondaryCard(),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}
