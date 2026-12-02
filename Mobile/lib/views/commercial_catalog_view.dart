import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../controllers/commercial_catalog_controller.dart';
import '../controllers/commercial_experience_controller.dart';
import '../controllers/commercial_rewards_controller.dart';
import '../models/commercial_experience.dart';
import '../models/commercial_place.dart';
import '../models/commercial_reward.dart';
import 'widgets/natural_ui.dart';
import 'widgets/reward_qr_code.dart';
import 'widgets/viex_ui.dart';

final commercialDetailRouteObserver = RouteObserver<ModalRoute<dynamic>>();

typedef CommercialDistance = ({
  double meters,
  double horizontalAccuracy,
  bool approximate,
  DateTime timestamp,
  int revision,
  CommercialPoint point,
});

typedef CommercialDetailExtra = ({
  CommercialDistance? distance,
  bool fromMap,
});

void openCommercialPlace(
  BuildContext context,
  CommercialPlace place, {
  CommercialDistance? distance,
  bool fromMap = false,
}) {
  context.push(
    '/comercio/${place.id}',
    extra: (distance: distance, fromMap: fromMap),
  );
}

enum CommercialCategoryVisual {
  culture,
  iceCream,
  cafe,
  nightlife,
  gastronomy,
  lodging,
  nature,
  shopping,
  entertainment,
  other,
}

CommercialCategoryVisual classifyCommercialCategory(String? category) {
  final key = commercialSearchKey(category ?? '');
  if (key.isEmpty) return CommercialCategoryVisual.other;
  if (RegExp(
    r'museo|cultur|galeri|historic|patrimoni|centro cultural|\barte\b|artistic',
  ).hasMatch(key)) {
    return CommercialCategoryVisual.culture;
  }
  if (RegExp(
    r'helad|neveri|paleteri|nieve|postre|reposteri|pasteler|panader|churrer|dulcer',
  ).hasMatch(key)) {
    return CommercialCategoryVisual.iceCream;
  }
  if (RegExp(r'cafe|cafeter|espresso|teteri|\bte\b').hasMatch(key)) {
    return CommercialCategoryVisual.cafe;
  }
  if (RegExp(
    r'nocturn|\bbar\b|bares|cantina|cervecer|\bpub\b|antro|mezcaler|vinotec|coctel|lounge',
  ).hasMatch(key)) {
    return CommercialCategoryVisual.nightlife;
  }
  if (RegExp(
    r'restaur|gastronom|comida|cocina|taquer|marisc|asador|cortes|fonda|antojit|pizzer|hamburgues|loncher|bistro|buffet|alimento|gordit|birri',
  ).hasMatch(key)) {
    return CommercialCategoryVisual.gastronomy;
  }
  if (RegExp(
    r'hotel|hosped|alojam|posada|hostal|cabana|motel|resort|estancia|quinta',
  ).hasMatch(key)) {
    return CommercialCategoryVisual.lodging;
  }
  if (RegExp(
    r'naturalez|parque|ecotur|sender|reserva|jardin|mirador|bosque|canon|desierto|duna|aire libre',
  ).hasMatch(key)) {
    return CommercialCategoryVisual.nature;
  }
  if (RegExp(
    r'compra|tienda|artesan|souvenir|mercado|plaza comercial|boutique|regalo|bazar|comercio',
  ).hasMatch(key)) {
    return CommercialCategoryVisual.shopping;
  }
  if (RegExp(
    r'entretenim|cine|teatro|diversion|espectacul|recrea|boliche|juego|evento|feria',
  ).hasMatch(key)) {
    return CommercialCategoryVisual.entertainment;
  }
  return CommercialCategoryVisual.other;
}

String? commercialCategoryGroupKey(String? category) {
  final visual = classifyCommercialCategory(category);
  if (visual != CommercialCategoryVisual.other) return visual.name;
  final raw = commercialSearchKey(category ?? '');
  return raw.isEmpty ? null : 'raw:$raw';
}

IconData commercialCategoryIcon(String? category) =>
    switch (classifyCommercialCategory(category)) {
      CommercialCategoryVisual.culture => Icons.museum_outlined,
      CommercialCategoryVisual.iceCream => Icons.icecream_outlined,
      CommercialCategoryVisual.cafe => Icons.coffee_outlined,
      CommercialCategoryVisual.nightlife => Icons.nightlife_outlined,
      CommercialCategoryVisual.gastronomy => Icons.restaurant_outlined,
      CommercialCategoryVisual.lodging => Icons.bed_outlined,
      CommercialCategoryVisual.nature => Icons.park_outlined,
      CommercialCategoryVisual.shopping => Icons.shopping_bag_outlined,
      CommercialCategoryVisual.entertainment => Icons.theater_comedy_outlined,
      CommercialCategoryVisual.other => Icons.storefront_outlined,
    };

class CommercialRow extends StatelessWidget {
  const CommercialRow({
    super.key,
    required this.place,
    this.distance,
    this.fromMap = false,
    this.showLocationHint = false,
    this.showUnavailableLocation = false,
  });
  final CommercialPlace place;
  final CommercialDistance? distance;
  final bool fromMap;
  final bool showLocationHint;
  final bool showUnavailableLocation;

  @override
  Widget build(BuildContext context) {
    final labels = [
      ?place.category,
      if (showLocationHint && place.publicLocationHint != null)
        place.publicLocationHint!,
      if (distance case final sample?)
        '${commercialDistanceLabel(sample.meters)} aprox. en línea recta'
      else if (showUnavailableLocation && place.point == null)
        'Sin ubicación disponible',
    ];
    return Material(
      type: MaterialType.transparency,
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: ExcludeSemantics(
          child: Icon(commercialCategoryIcon(place.category)),
        ),
        title: Text(place.name),
        subtitle: labels.isEmpty ? null : Text(labels.join(' · ')),
        trailing: const ExcludeSemantics(child: Icon(Icons.chevron_right)),
        onTap: () => openCommercialPlace(
          context,
          place,
          distance: distance,
          fromMap: fromMap,
        ),
      ),
    );
  }
}

class CommercialCatalogFeedback extends StatelessWidget {
  const CommercialCatalogFeedback({
    super.key,
    required this.catalog,
    this.showEmpty = true,
  });
  final CommercialCatalogController catalog;
  final bool showEmpty;

  @override
  Widget build(BuildContext context) {
    if (catalog.loading) {
      return const LinearProgressIndicator(
        semanticsLabel: 'Consultando catálogo comercial',
      );
    }
    if (catalog.error case final error?) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Semantics(
          liveRegion: true,
          child: NaturalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(error),
                if (catalog.loaded)
                  const Text('Se conserva la última consulta disponible.'),
                TextButton(
                  onPressed: catalog.refresh,
                  child: const Text('Reintentar'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (showEmpty && catalog.loaded && catalog.places.isEmpty) {
      return Semantics(
        liveRegion: true,
        child: const Text(
          'No hay establecimientos disponibles para esta cuenta.',
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

class CommercialExperienceCard extends StatelessWidget {
  const CommercialExperienceCard({
    super.key,
    required this.experience,
    this.place,
    this.descriptionMaxLines,
    this.onTap,
  });

  final CommercialExperience experience;
  final CommercialPlace? place;
  final int? descriptionMaxLines;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mutedStyle = theme.textTheme.bodySmall?.copyWith(
      color: ViexPalette.muted,
    );
    final placeLabel = place == null
        ? null
        : place!.category == null
        ? place!.name
        : '${place!.name} · ${place!.category}';
    final content = Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(experience.title, style: theme.textTheme.titleMedium),
          if (placeLabel != null) ...[
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(
                      commercialCategoryIcon(place!.category),
                      size: 16,
                      color: ViexPalette.blueDeep,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(child: Text(placeLabel, style: mutedStyle)),
              ],
            ),
          ],
          if (experience.description.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              experience.description,
              maxLines: descriptionMaxLines,
              overflow: descriptionMaxLines == null
                  ? null
                  : TextOverflow.ellipsis,
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: ViexPalette.sky,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  child: Text(
                    experience.isFree
                        ? 'Costo estimado: Gratuito'
                        : 'Costo estimado: ${experience.costLabel}',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: ViexPalette.blueDeep,
                    ),
                  ),
                ),
              ),
              if (onTap != null)
                Text(
                  'Ver establecimiento',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: ViexPalette.blueDeep,
                  ),
                ),
            ],
          ),
        ],
      ),
    );

    return NaturalCard(
      color: ViexPalette.ivory,
      padding: EdgeInsets.zero,
      child: onTap == null
          ? content
          : Material(
              type: MaterialType.transparency,
              borderRadius: BorderRadius.circular(20),
              clipBehavior: Clip.antiAlias,
              child: InkWell(onTap: onTap, child: content),
            ),
    );
  }
}

class CommercialDetailView extends StatefulWidget {
  const CommercialDetailView({
    super.key,
    required this.catalog,
    required this.id,
    this.experiences,
    this.rewards,
    this.distance,
    this.fromMap = false,
    this.now,
  });
  final CommercialCatalogController catalog;
  final String id;
  final CommercialExperienceController? experiences;
  final CommercialRewardsController? rewards;
  final CommercialDistance? distance;
  final bool fromMap;
  final DateTime Function()? now;

  @override
  State<CommercialDetailView> createState() => _CommercialDetailViewState();
}

class _CommercialDetailViewState extends State<CommercialDetailView>
    with RouteAware {
  Timer? _expiry;
  bool _expired = false;
  ModalRoute<dynamic>? _route;
  bool _experienceLoadScheduled = false;
  bool _rewardsLoadScheduled = false;
  bool _catalogRevalidateScheduled = false;
  bool _returnRefreshScheduled = false;

  DateTime _nowUtc() => (widget.now ?? DateTime.now)().toUtc();

  @override
  void initState() {
    super.initState();
    _scheduleExpiry();
    _scheduleCatalogRevalidate();
    _scheduleExperienceLoad();
    _scheduleRewardsLoad();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route == _route) return;
    commercialDetailRouteObserver.unsubscribe(this);
    _route = route;
    if (route != null) commercialDetailRouteObserver.subscribe(this, route);
  }

  @override
  void didPopNext() {
    _scheduleReturnRefresh();
  }

  void _scheduleCatalogRevalidate() {
    if (_catalogRevalidateScheduled || !widget.catalog.available) return;
    _catalogRevalidateScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _catalogRevalidateScheduled = false;
      if (!mounted || !(_route?.isCurrent ?? true)) return;
      if (widget.catalog.available) {
        unawaited(widget.catalog.revalidate());
      }
    });
  }

  void _scheduleReturnRefresh() {
    if (_returnRefreshScheduled) return;
    _returnRefreshScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _returnRefreshScheduled = false;
      if (!mounted || !(_route?.isCurrent ?? true)) return;
      unawaited(_refreshOnReturn(forceCatalog: false));
    });
  }

  Future<void> _refreshOnReturn({required bool forceCatalog}) async {
    final catalog = widget.catalog;
    final experiences = widget.experiences;
    final rewards = widget.rewards;
    final beforeSync = catalog.syncRevision;
    if (catalog.available) {
      await catalog.revalidate(force: forceCatalog);
    }
    if (!mounted || !(_route?.isCurrent ?? true)) return;
    if (catalog.available && catalog.find(widget.id) == null) return;
    if (catalog.syncRevision == beforeSync) {
      if (experiences != null && !experiences.placeLoading) {
        unawaited(experiences.loadForPlace(widget.id, force: true));
      }
      if (rewards != null && !rewards.placeLoading) {
        unawaited(rewards.loadForPlace(widget.id, force: true));
      }
    }
    if (rewards != null) {
      unawaited(
        forceCatalog
            ? rewards.refreshMyCoupons(force: true)
            : rewards.revalidateMyCoupons(),
      );
    }
  }

  @override
  void didUpdateWidget(covariant CommercialDetailView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.distance != widget.distance || oldWidget.now != widget.now) {
      _scheduleExpiry();
    }
    if (oldWidget.id != widget.id ||
        oldWidget.experiences != widget.experiences ||
        oldWidget.rewards != widget.rewards ||
        oldWidget.catalog != widget.catalog) {
      if (oldWidget.experiences != null && oldWidget.id != widget.id) {
        oldWidget.experiences!.clearPlaceSilentlyIfMatches(oldWidget.id);
      }
      if (oldWidget.rewards != null && oldWidget.id != widget.id) {
        oldWidget.rewards!.clearPlaceSilentlyIfMatches(oldWidget.id);
      }
      _scheduleExperienceLoad();
      _scheduleRewardsLoad();
    }
  }

  void _scheduleExperienceLoad() {
    final experiences = widget.experiences;
    if (_experienceLoadScheduled || experiences == null) return;
    if (!widget.catalog.available || widget.catalog.find(widget.id) == null) {
      return;
    }
    if (experiences.activeComercioId == widget.id) return;
    _experienceLoadScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _experienceLoadScheduled = false;
      if (!mounted || !(_route?.isCurrent ?? true)) return;
      final currentExperiences = widget.experiences;
      if (currentExperiences == null ||
          !widget.catalog.available ||
          widget.catalog.find(widget.id) == null) {
        return;
      }
      unawaited(currentExperiences.loadForPlace(widget.id));
    });
  }

  void _scheduleRewardsLoad() {
    final rewards = widget.rewards;
    if (_rewardsLoadScheduled || rewards == null) return;
    if (!widget.catalog.available || widget.catalog.find(widget.id) == null) {
      return;
    }
    if (rewards.activeComercioId == widget.id) return;
    _rewardsLoadScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _rewardsLoadScheduled = false;
      if (!mounted || !(_route?.isCurrent ?? true)) return;
      final currentRewards = widget.rewards;
      if (currentRewards == null ||
          !widget.catalog.available ||
          widget.catalog.find(widget.id) == null) {
        return;
      }
      unawaited(currentRewards.loadForPlace(widget.id));
    });
  }

  void _scheduleExpiry() {
    _expiry?.cancel();
    _expiry = null;
    final distance = widget.distance;
    if (distance == null) {
      _expired = false;
      return;
    }
    final now = _nowUtc();
    final age = now.difference(distance.timestamp);
    if (age.isNegative || age >= commercialPositionMaxAge) {
      _expired = true;
      return;
    }
    _expired = false;
    final remaining = distance.timestamp
        .add(commercialPositionMaxAge)
        .difference(now);
    _expiry = Timer(remaining, _onExpiry);
  }

  void _onExpiry() {
    if (!mounted) return;
    final distance = widget.distance;
    if (distance == null) return;
    final remaining = distance.timestamp
        .add(commercialPositionMaxAge)
        .difference(_nowUtc());
    if (remaining > Duration.zero) {
      _expiry = Timer(remaining, _onExpiry);
      return;
    }
    setState(() => _expired = true);
  }

  void _openMap(BuildContext context) {
    if (widget.fromMap && context.canPop()) {
      context.pop();
      return;
    }
    final target = Uri(
      path: '/mapa',
      queryParameters: {'vista': 'general', 'comercio': widget.id},
    ).toString();
    if (widget.fromMap) {
      context.go(target);
    } else {
      context.push(target);
    }
  }

  @override
  void dispose() {
    commercialDetailRouteObserver.unsubscribe(this);
    widget.experiences?.clearPlaceSilentlyIfMatches(widget.id);
    widget.rewards?.clearPlaceSilentlyIfMatches(widget.id);
    _expiry?.cancel();
    super.dispose();
  }

  Widget _buildExperiencesSection(CommercialExperienceController experiences) {
    final isForThisPlace = experiences.activeComercioId == widget.id;
    final items = isForThisPlace
        ? experiences.placeExperiences
        : const <CommercialExperience>[];
    final isLoading = !isForThisPlace || experiences.placeLoading;
    final error = isForThisPlace ? experiences.placeError : null;
    final loaded = isForThisPlace && experiences.placeLoaded;

    return NaturalSection(
      title: 'Experiencias',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isLoading)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: LinearProgressIndicator(
                semanticsLabel: 'Consultando experiencias del establecimiento',
              ),
            ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Semantics(
                liveRegion: true,
                child: NaturalCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(error),
                      if (loaded && items.isNotEmpty)
                        const Text(
                          'Se conserva la última consulta disponible.',
                        ),
                      TextButton(
                        onPressed: () =>
                            experiences.loadForPlace(widget.id, force: true),
                        child: const Text('Reintentar'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (!isLoading && error == null && loaded && items.isEmpty)
            Semantics(
              liveRegion: true,
              child: const NaturalCard(
                child: Text(
                  'Este establecimiento aún no tiene experiencias publicadas.',
                ),
              ),
            ),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            CommercialExperienceCard(experience: items[i]),
          ],
        ],
      ),
    );
  }

  Widget _buildRewardsSection(
    CommercialPlace place,
    CommercialRewardsController rewards,
  ) {
    final isForThisPlace = rewards.activeComercioId == widget.id;
    final items = isForThisPlace
        ? rewards.placeCoupons
        : const <CommercialCoupon>[];
    final isLoading = !isForThisPlace || rewards.placeLoading;
    final error = isForThisPlace ? rewards.placeError : null;
    final loaded = isForThisPlace && rewards.placeLoaded;
    final nowUtc = _nowUtc();

    return NaturalSection(
      title: 'Cupones y recompensas',
      action: TextButton(
        onPressed: () => context.push('/mis-cupones'),
        child: const Text('Mis cupones'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isLoading)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: LinearProgressIndicator(
                semanticsLabel: 'Consultando cupones del establecimiento',
              ),
            ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Semantics(
                liveRegion: true,
                child: NaturalCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(error),
                      if (loaded && items.isNotEmpty)
                        const Text(
                          'Se conserva la última consulta disponible.',
                        ),
                      TextButton(
                        onPressed: () =>
                            rewards.loadForPlace(widget.id, force: true),
                        child: const Text('Reintentar'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (!isLoading && error == null && loaded && items.isEmpty)
            Semantics(
              liveRegion: true,
              child: const NaturalCard(
                child: Text(
                  'Este establecimiento no tiene cupones disponibles por ahora.',
                ),
              ),
            ),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            _CommercialCouponCard(
              place: place,
              coupon: items[i],
              owned: rewards.ownedCouponFor(items[i].id),
              nowUtc: nowUtc,
              unconfirmed: rewards.myCouponsError != null,
              onRetryMyCoupons: rewards.myCouponsLoading
                  ? null
                  : () => unawaited(rewards.refreshMyCoupons(force: true)),
              onOpenClaim: () =>
                  context.push('/comercio/${place.id}/recompensa/${items[i].id}'),
              onQrSheetClosed: () =>
                  unawaited(rewards.refreshMyCoupons(force: true)),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Establecimiento'),
      actions: [
        if (widget.catalog.available)
          IconButton(
            tooltip: 'Actualizar establecimiento',
            onPressed: () => unawaited(_refreshOnReturn(forceCatalog: true)),
            icon: const Icon(Icons.refresh),
          ),
      ],
    ),
    body: SafeArea(
      top: false,
      child: ListenableBuilder(
        listenable: Listenable.merge([
          widget.catalog,
          widget.experiences,
          widget.rewards,
        ]),
        builder: (context, _) {
          final catalog = widget.catalog;
          final experiences = widget.experiences;
          final rewards = widget.rewards;
          final place = catalog.available ? catalog.find(widget.id) : null;
          if (place != null &&
              experiences != null &&
              experiences.activeComercioId != widget.id) {
            _scheduleExperienceLoad();
          }
          if (place != null &&
              rewards != null &&
              rewards.activeComercioId != widget.id) {
            _scheduleRewardsLoad();
          }
          final sample = widget.distance;
          final age = sample == null
              ? null
              : _nowUtc().difference(sample.timestamp);
          final mutedStyle = Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: ViexPalette.muted);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (catalog.available)
                CommercialCatalogFeedback(catalog: catalog, showEmpty: false),
              if (place != null) ...[
                NaturalCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ExcludeSemantics(
                        child: Icon(
                          commercialCategoryIcon(place.category),
                          size: 36,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        place.name,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      if (place.category case final category?) Text(category),
                      const SizedBox(height: 12),
                      if (place.description case final description?) ...[
                        Text(description),
                        const SizedBox(height: 12),
                      ],
                      Text(place.address ?? 'Dirección pública no disponible'),
                      const SizedBox(height: 4),
                      Text(place.locationLabel, style: mutedStyle),
                      if (!_expired &&
                          sample != null &&
                          place.point == sample.point &&
                          sample.revision == catalog.sessionRevision &&
                          age != null &&
                          !age.isNegative &&
                          age < commercialPositionMaxAge) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Distancia: ${commercialDistanceLabel(sample.meters)} aprox. en línea recta',
                        ),
                        Text(
                          'Precisión informada: ±${commercialDistanceLabel(sample.horizontalAccuracy)}.',
                          style: mutedStyle,
                        ),
                        if (sample.approximate)
                          Text(
                            'Android compartió tu ubicación aproximada.',
                            style: mutedStyle,
                          ),
                      ],
                      if (place.point != null) ...[
                        const SizedBox(height: 8),
                        TextButton.icon(
                          icon: const Icon(Icons.map_outlined),
                          label: Text(
                            widget.fromMap ? 'Volver al mapa' : 'Ver en mapa',
                          ),
                          onPressed: () => _openMap(context),
                        ),
                      ],
                    ],
                  ),
                ),
                if (experiences != null) ...[
                  const SizedBox(height: 20),
                  _buildExperiencesSection(experiences),
                ],
                if (rewards != null) ...[
                  const SizedBox(height: 20),
                  _buildRewardsSection(place, rewards),
                ],
              ] else if (!catalog.available ||
                  (!catalog.loading && catalog.error == null))
                const Text(
                  'El establecimiento no está disponible en esta sesión.',
                ),
            ],
          );
        },
      ),
    ),
  );
}

class _CommercialCouponCard extends StatelessWidget {
  const _CommercialCouponCard({
    required this.place,
    required this.coupon,
    required this.owned,
    required this.nowUtc,
    required this.onOpenClaim,
    this.unconfirmed = false,
    this.onRetryMyCoupons,
    this.onQrSheetClosed,
  });

  final CommercialPlace place;
  final CommercialCoupon coupon;
  final UserCoupon? owned;
  final DateTime nowUtc;
  final VoidCallback onOpenClaim;
  final bool unconfirmed;
  final VoidCallback? onRetryMyCoupons;
  final VoidCallback? onQrSheetClosed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final loc = MaterialLocalizations.of(context);
    final mutedStyle = theme.textTheme.bodySmall?.copyWith(
      color: ViexPalette.muted,
    );
    final ownedStatus = owned?.statusAt(nowUtc);
    final expired =
        ownedStatus == UserCouponStatus.expired ||
        (ownedStatus == null && coupon.isExpiredAt(nowUtc));
    final notStarted = ownedStatus == null && coupon.isNotStartedAt(nowUtc);
    final redeemed = ownedStatus == UserCouponStatus.redeemed;
    final obtainedAvailable = ownedStatus == UserCouponStatus.available;
    final showUnconfirmed = obtainedAvailable && unconfirmed;

    final statusLabel = showUnconfirmed
        ? 'Estado sin confirmar'
        : switch (ownedStatus) {
            UserCouponStatus.available => 'Obtenido · Disponible',
            UserCouponStatus.redeemed => 'Canjeado',
            UserCouponStatus.expired => 'Vencido',
            null =>
              expired
                  ? 'Vencido'
                  : notStarted
                  ? 'Próximamente'
                  : 'Disponible',
          };
    final (badgeBg, badgeFg) = showUnconfirmed
        ? (ViexPalette.lightGrey, ViexPalette.warning)
        : switch (ownedStatus) {
            UserCouponStatus.available => (ViexPalette.sky, ViexPalette.success),
            UserCouponStatus.redeemed => (ViexPalette.sand, ViexPalette.blueDeep),
            UserCouponStatus.expired => (ViexPalette.lightGrey, ViexPalette.muted),
            null =>
              expired || notStarted
                  ? (ViexPalette.lightGrey, ViexPalette.muted)
                  : (ViexPalette.sand, ViexPalette.blueDeep),
          };

    final start = loc.formatMediumDate(coupon.startsAt.toLocal());
    final exp = coupon.expiresAt;
    final validityText = exp == null
        ? 'Vigente desde $start'
        : 'Vigente del $start al ${loc.formatMediumDate(exp.toLocal())}';

    return NaturalCard(
      color: ViexPalette.ivory,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  child: Text(
                    statusLabel,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: badgeFg,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  child: Text(
                    coupon.requiresRiddle ? 'Requiere acertijo' : 'Sin acertijo',
                    style: theme.textTheme.labelMedium,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(coupon.title, style: theme.textTheme.titleMedium),
          if (coupon.description case final description?) ...[
            const SizedBox(height: 6),
            Text(description),
          ],
          const SizedBox(height: 8),
          Text(validityText, style: mutedStyle),
          if (coupon.redemptionLimit case final limit?)
            Text('Límite de canjes: $limit', style: mutedStyle),
          if (obtainedAvailable && owned != null && !showUnconfirmed) ...[
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: () async {
                await showRewardQrSheet(
                  context,
                  tokenCanje: owned!.tokenCanje,
                  title: coupon.title,
                  commerceName: place.name,
                  expiresAt: owned!.expiresAt ?? coupon.expiresAt,
                );
                if (context.mounted) {
                  onQrSheetClosed?.call();
                }
              },
              icon: const Icon(Icons.qr_code_2),
              label: const Text('Ver mi QR'),
            ),
          ] else if (showUnconfirmed) ...[
            const SizedBox(height: 10),
            Text(
              'No se pudo confirmar si este cupón sigue disponible. Reintenta antes de mostrar el QR.',
              style: mutedStyle,
            ),
            TextButton(
              onPressed: onRetryMyCoupons,
              child: const Text('Reintentar actualización'),
            ),
          ] else if (!redeemed && !expired && !notStarted) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onOpenClaim,
              icon: Icon(
                coupon.requiresRiddle
                    ? Icons.quiz_outlined
                    : Icons.redeem_outlined,
              ),
              label: Text(
                coupon.requiresRiddle
                    ? 'Desbloquear acertijo'
                    : 'Obtener cupón',
              ),
            ),
          ],
        ],
      ),
    );
  }
}
