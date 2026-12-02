import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'controllers/budget_controller.dart';
import 'controllers/commercial_catalog_controller.dart';
import 'controllers/commercial_catalog_lifecycle_binding.dart';
import 'controllers/commercial_experience_controller.dart';
import 'controllers/commercial_rewards_controller.dart';
import 'controllers/gps_controller.dart';
import 'controllers/mission_controller.dart';
import 'models/tourist_mission.dart';
import 'services/gps_mission_location_verifier.dart';
import 'services/reward_location_verifier.dart';
import 'views/mission_list_view.dart';
import 'views/mission_location_view.dart';
import 'views/mission_natural_views.dart';
import 'views/mission_riddle_view.dart';
import 'views/mission_completed_view.dart';
import 'views/my_coupons_view.dart';
import 'views/reward_claim_view.dart';
import 'views/widgets/mission_ui.dart';
import 'controllers/auth_controller.dart';
import 'controllers/itinerary_controller.dart';
import 'controllers/itinerary_map_controller.dart';
import 'controllers/profile_color_controller.dart';
import 'services/itinerary_service.dart';
import 'services/device_location_service.dart';
import 'services/budget_optimizer_service.dart';
import 'services/coupon_qr_service.dart';
import 'services/commercial_catalog_service.dart';
import 'services/commercial_experience_service.dart';
import 'services/commercial_reward_service.dart';
import 'services/supabase_auth_config.dart';
import 'services/supabase_auth_service.dart';
import 'views/budget_view.dart';
import 'views/coupon_qr_view.dart';
import 'views/commercial_catalog_view.dart';
import 'views/commercial_map_view.dart';
import 'views/experience_detail_view.dart';
import 'views/explore_view.dart';
import 'views/home_view.dart';
import 'views/itinerary_draft_view.dart';
import 'views/itineraries_view.dart';
import 'views/gps_view.dart';
import 'views/map_view.dart';
import 'views/profile_view.dart';
import 'views/sign_in_view.dart';
import 'views/sign_up_view.dart';
import 'views/welcome_view.dart';
import 'views/widgets/natural_ui.dart';

const _mapboxAccessToken = String.fromEnvironment('ACCESS_TOKEN');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Se conserva el requisito de token público de Mapbox de la rama base.
  if (_mapboxAccessToken.trim().isEmpty) {
    throw StateError(
      'Falta el token público de Mapbox. Inicia la aplicación con '
      '--dart-define=ACCESS_TOKEN=<TOKEN_PUBLICO>.',
    );
  }
  MapboxOptions.setAccessToken(_mapboxAccessToken);
  final config = SupabaseAuthConfig.fromEnvironment();
  final authService = await initializeViexAuth(config);
  final itineraryService = authService is SupabaseAuthService
      ? SupabaseItineraryService(
          supabaseClient: Supabase.instance.client,
          authService: authService,
        )
      : const UnavailableItineraryService();
  final optimizerService = authService is SupabaseAuthService
      ? BudgetOptimizerService.forProject(config)
      : null;
  runApp(
    MyApp(
      authService: authService,
      itineraryService: itineraryService,
      optimizerService: optimizerService,
      catalogService: authService is SupabaseAuthService
          ? SupabaseCommercialCatalogService(Supabase.instance.client)
          : null,
      experienceService: authService is SupabaseAuthService
          ? SupabaseCommercialExperienceService(Supabase.instance.client)
          : null,
      rewardService: authService is SupabaseAuthService
          ? SupabaseCommercialRewardService(Supabase.instance.client)
          : null,
      couponQrService: authService is SupabaseAuthService
          ? CouponQrService(config: config, authService: authService)
          : null,
    ),
  );
}

GoRouter buildViexRouter({
  required BudgetController budgetController,
  required AuthController authController,
  required ItineraryController itineraryController,
  ItineraryMapController? mapController,
  MapCanvasBuilder? mapCanvasBuilder,
  CommercialCatalogController? catalog,
  CommercialExperienceController? experiences,
  CommercialRewardsController? rewards,
  DeviceLocationService? proximityService,
  NativeMapBuilder? commercialMapBuilder,
  @visibleForTesting NativeMapBuilder? itineraryMapBuilder,
  @visibleForTesting CommercialMarkerImageBuilder? commercialMarkerImageBuilder,
  @visibleForTesting DateTime Function()? clock,
  DeviceLocationService? locationService,
  MissionController? missionController,
  CouponQrService? couponQrService,
  ProfileColorController? profileColors,
}) => GoRouter(
  refreshListenable: missionController,
  observers: [
    homeRouteObserver,
    gpsRouteObserver,
    missionRouteObserver,
    couponQrRouteObserver,
    commercialDetailRouteObserver,
    rewardClaimRouteObserver,
    myCouponsRouteObserver,
  ],
  initialLocation: '/bienvenida',
  routes: [
    GoRoute(
      path: '/bienvenida',
      builder: (_, _) => WelcomeView(auth: authController),
    ),
    GoRoute(
      path: '/registro',
      builder: (_, state) =>
          SignUpView(auth: authController, returnToSignIn: state.extra == true),
    ),
    GoRoute(
      path: '/iniciar-sesion',
      builder: (_, _) => SignInView(controller: authController),
    ),
    GoRoute(
      path: '/inicio',
      builder: (_, _) => HomeView(
        authController: authController,
        itineraries: itineraryController,
        missions: missionController,
        catalog: catalog,
        rewards: rewards,
      ),
    ),
    GoRoute(
      path: '/cupones/consultar',
      builder: (context, _) => couponQrService == null
          ? Scaffold(
              appBar: AppBar(title: const Text('Consultar cupón')),
              body: const Center(
                child: Text('La consulta no está disponible.'),
              ),
            )
          : CouponQrView(
              authController: authController,
              couponService: couponQrService,
              onExit: () =>
                  context.canPop() ? context.pop() : context.go('/explorar'),
            ),
    ),
    GoRoute(
      path: '/gps',
      builder: (_, _) => GpsView(service: locationService),
    ),
    GoRoute(
      path: '/misiones',
      redirect: (_, _) => missionController == null ? '/inicio' : null,
      builder: (_, _) => MissionListView(
        controller: missionController!,
        auth: authController,
        catalog: catalog,
        rewards: rewards,
      ),
    ),
    GoRoute(
      path: '/misiones/progreso',
      builder: (_, _) => MissionProgressView(
        controller: missionController,
        auth: authController,
        rewards: rewards,
      ),
    ),
    GoRoute(
      path: '/misiones/acertijo-del-dia',
      builder: (_, _) => ListenableBuilder(
        listenable: authController,
        builder: (_, _) => DailyRiddleView(
          key: ValueKey((authController.status, authController.user?.id)),
          isDemo:
              authController.status == AuthStatus.unauthenticated &&
              !authController.isLoading &&
              authController.user == null,
        ),
      ),
    ),
    GoRoute(
      path: '/misiones/:missionId/detalle',
      redirect: (_, state) =>
          missionController?.selectedMission?.id ==
              state.pathParameters['missionId']
          ? null
          : '/misiones',
      builder: (_, _) => MissionDetailView(controller: missionController!),
    ),
    GoRoute(
      path: '/misiones/:missionId/ubicacion',
      redirect: (_, state) => _missionRedirect(missionController, state),
      builder: (_, state) => MissionLocationView(
        key: ValueKey(state.pathParameters['missionId']),
        controller: missionController!,
      ),
    ),
    GoRoute(
      path: '/misiones/:missionId/acertijo',
      redirect: (_, state) => _missionRedirect(
        missionController,
        state,
        requiredStage: MissionStage.riddleUnlocked,
      ),
      builder: (_, state) => MissionRiddleView(
        key: ValueKey(state.pathParameters['missionId']),
        controller: missionController!,
      ),
    ),
    GoRoute(
      path: '/misiones/:missionId/completada',
      redirect: (_, state) => _missionRedirect(
        missionController,
        state,
        requiredStage: MissionStage.completed,
      ),
      builder: (_, state) => MissionCompletedView(
        key: ValueKey(state.pathParameters['missionId']),
        controller: missionController!,
      ),
    ),
    _exploreRoute(
      authController,
      catalog,
      experiences,
      rewards,
      proximityService,
      clock: clock,
    ),
    GoRoute(
      path: '/mis-cupones',
      builder: (_, _) => MyCouponsView(
        authController: authController,
        rewards: rewards,
        catalog: catalog,
        now: clock,
      ),
    ),
    if (catalog != null && rewards != null)
      GoRoute(
        path: '/comercio/:id/recompensa/:cuponId',
        builder: (_, state) => RewardClaimView(
          comercioId: state.pathParameters['id']!,
          couponId: state.pathParameters['cuponId']!,
          catalog: catalog,
          rewards: rewards,
          now: clock,
        ),
      ),
    if (catalog != null)
      GoRoute(
        path: '/comercio/:id',
        builder: (_, state) {
          final extra = state.extra;
          final distance = extra is CommercialDetailExtra
              ? extra.distance
              : extra is CommercialDistance
              ? extra
              : null;
          final fromMap = extra is CommercialDetailExtra && extra.fromMap;
          return CommercialDetailView(
            id: state.pathParameters['id']!,
            catalog: catalog,
            experiences: experiences,
            rewards: rewards,
            distance: distance,
            fromMap: fromMap,
            now: clock,
          );
        },
      ),
    GoRoute(
      path: '/itinerarios',
      builder: (_, state) => ItinerariesView(
        key: ValueKey(state.uri.queryParameters['ver']),
        focusItineraryId: state.uri.queryParameters['ver'],
        mapController: mapController,
        controller: itineraryController,
        authController: authController,
        catalog: catalog,
      ),
    ),
    GoRoute(
      path: '/itinerarios/crear',
      builder: (_, _) => ListenableBuilder(
        listenable: authController,
        builder: (_, _) => ItineraryDraftView(
          key: ValueKey((
            authController.status,
            authController.sessionRevision,
          )),
          controller: itineraryController,
          isDemo:
              authController.status == AuthStatus.unauthenticated &&
              !authController.isLoading &&
              authController.user == null,
        ),
      ),
    ),
    _profileRoute(authController, profileColors ?? ProfileColorController()),
    GoRoute(
      path: '/presupuesto',
      builder: (_, state) {
        final itineraryId = state.uri.queryParameters['viaje'];
        if (itineraryId == null) {
          return BudgetView(
            controller: budgetController,
            itineraryController: itineraryController,
          );
        }
        return ListenableBuilder(
          listenable: itineraryController,
          builder: (_, _) => BudgetView(
            key: ValueKey((
              authController.sessionRevision,
              itineraryController.selected?.id,
            )),
            controller: budgetController,
            itineraryController: itineraryController,
            contextItineraryId: itineraryId,
          ),
        );
      },
    ),
    GoRoute(
      path: '/experiencia/:id',
      builder: (_, state) => ExperienceDetailView(
        experienceId: state.pathParameters['id']!,
        auth: authController,
      ),
    ),
    GoRoute(
      path: '/mapa',
      builder: (_, state) {
        final general = state.uri.queryParameters['vista'] == 'general';
        return Scaffold(
          appBar: AppBar(title: Text(general ? 'Mapa general' : 'Mapa VIEX')),
          body: general && catalog != null
              ? CommercialMapView(
                  catalog: catalog,
                  focusId: state.uri.queryParameters['comercio'],
                  nativeMapBuilder: commercialMapBuilder,
                  markerImageBuilder: commercialMarkerImageBuilder,
                  proximityService: proximityService,
                  now: clock,
                )
              : MapView(
                  controller: general ? null : mapController,
                  mapCanvasBuilder: mapCanvasBuilder,
                  nativeMapBuilder: itineraryMapBuilder,
                  general: general,
                  originalOnly:
                      state.uri.queryParameters['vista'] == 'itinerario',
                  expectedItineraryId: state.uri.queryParameters['viaje'],
                ),
        );
      },
    ),
  ],
);

GoRoute _exploreRoute(
  AuthController auth,
  CommercialCatalogController? catalog,
  CommercialExperienceController? experiences,
  CommercialRewardsController? rewards,
  DeviceLocationService? proximityService, {
  DateTime Function()? clock,
}) {
  final search = ExploreSearchState();
  return GoRoute(
    path: '/explorar',
    builder: (_, _) => ExploreView(
      authController: auth,
      search: search,
      catalog: catalog,
      experiences: experiences,
      rewards: rewards,
      proximityService: proximityService,
      now: clock,
    ),
  );
}

GoRoute _profileRoute(
  AuthController authController,
  ProfileColorController colors,
) => GoRoute(
  path: '/perfil',
  builder: (_, state) => ProfileView(
    authController: authController,
    colors: colors,
    openColors: state.uri.queryParameters['color'] == '1',
  ),
);

String? _missionRedirect(
  MissionController? controller,
  GoRouterState state, {
  MissionStage? requiredStage,
}) {
  if (controller == null) return '/inicio';
  final id = state.pathParameters['missionId'];
  if (id == null || controller.selectedMission?.id != id) return '/misiones';
  if (controller.stage == MissionStage.completed) {
    return requiredStage == MissionStage.completed
        ? null
        : missionCompletedPath(id);
  }
  if (requiredStage != null && controller.stage != requiredStage) {
    return controller.stage == MissionStage.riddleUnlocked
        ? missionRiddlePath(id)
        : missionLocationPath(id);
  }
  return null;
}

class MyApp extends StatefulWidget {
  const MyApp({
    super.key,
    this.authService = const UnavailableAuthService(),
    this.itineraryService = const UnavailableItineraryService(),
    this.optimizerService,
    this.couponQrService,
    this.locationService,
    this.itineraryLocationService,
    this.missionLocationService,
    this.rewardLocationService,
    this.missionCatalog,
    this.catalogService,
    this.experienceService,
    this.rewardService,
    @visibleForTesting this.clock,
  });

  final AuthService authService;
  final ItineraryService itineraryService;
  final BudgetOptimizerService? optimizerService;
  final CouponQrService? couponQrService;
  final DeviceLocationService? locationService;
  final DeviceLocationService? itineraryLocationService;
  final DeviceLocationService? missionLocationService;
  final DeviceLocationService? rewardLocationService;
  final Iterable<TouristMission>? missionCatalog;
  final CommercialCatalogService? catalogService;
  final CommercialExperienceService? experienceService;
  final CommercialRewardService? rewardService;
  @visibleForTesting
  final DateTime Function()? clock;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late final _itineraryGps = GpsController(
    widget.itineraryLocationService ??
        widget.locationService ??
        GeolocatorDeviceLocationService(),
  );
  late final _missionGps = GpsController(
    widget.missionLocationService ?? GeolocatorDeviceLocationService(),
  );
  late final _missionVerifier = GpsMissionLocationVerifier(
    gpsController: _missionGps,
  );
  late final _missionController = MissionController(
    authController: _authController,
    missions: widget.missionCatalog,
    locationVerifier: _missionVerifier,
  );
  late final _budgetController = BudgetController(
    optimizerService: widget.optimizerService,
    accessTokenProvider: widget.optimizerService == null
        ? null
        : _simulationToken,
    refreshAccessTokenProvider: widget.optimizerService == null
        ? null
        : () => _simulationToken(forceRefresh: true),
  );
  late final _authController = AuthController(widget.authService);
  late final _catalog = widget.catalogService == null
      ? null
      : CommercialCatalogController(_authController, widget.catalogService!);
  late final _experiences = widget.experienceService == null
      ? null
      : CommercialExperienceController(
          _authController,
          widget.experienceService!,
          catalog: _catalog,
        );
  late final _rewardGps = widget.rewardService == null
      ? null
      : GpsController(
          widget.rewardLocationService ??
              widget.locationService ??
              GeolocatorDeviceLocationService(),
        );
  late final _rewardLocationVerifier = _rewardGps == null
      ? null
      : RewardLocationVerifier(
          gpsController: _rewardGps,
          now: widget.clock,
        );
  late final _rewards = widget.rewardService == null
      ? null
      : CommercialRewardsController(
          _authController,
          widget.rewardService!,
          _rewardLocationVerifier!,
          catalog: _catalog,
          clock: widget.clock,
        );
  CommercialCatalogLifecycleBinding? _catalogLifecycle;
  late final _itineraryController = ItineraryController(
    authController: _authController,
    budgetController: _budgetController,
    itineraryService: widget.itineraryService,
    gpsController: _itineraryGps,
    clock: widget.clock,
  );
  late final GoRouter _router = buildViexRouter(
    budgetController: _budgetController,
    authController: _authController,
    itineraryController: _itineraryController,
    mapController: _mapController,
    locationService: widget.locationService,
    catalog: _catalog,
    experiences: _experiences,
    rewards: _rewards,
    missionController: _missionController,
    couponQrService: widget.couponQrService,
    clock: widget.clock,
  );
  late final _mapController = ItineraryMapController(
    itineraries: _itineraryController,
    budget: _budgetController,
    catalog: _catalog,
    experiences: _experiences,
  );

  Future<String?> _simulationToken({bool forceRefresh = false}) async {
    if (!_itineraryController.canSimulate) return null;
    final token = await _authController.validAccessToken(
      forceRefresh: forceRefresh,
    );
    return _itineraryController.canSimulate ? token : null;
  }

  @override
  void initState() {
    super.initState();
    final catalog = _catalog;
    if (catalog != null) {
      _catalogLifecycle = CommercialCatalogLifecycleBinding(
        catalog,
        rewards: _rewards,
      );
    }
  }

  @override
  void dispose() {
    _catalogLifecycle?.dispose();
    _router.dispose();
    _missionController.dispose();
    _missionVerifier.dispose();
    _missionGps.dispose();
    _mapController.dispose();
    _itineraryController.dispose();
    _itineraryGps.dispose();
    _budgetController.dispose();
    widget.optimizerService?.close();
    widget.couponQrService?.close();
    _rewards?.dispose();
    _rewardLocationVerifier?.dispose();
    _rewardGps?.dispose();
    _experiences?.dispose();
    _catalog?.dispose();
    _authController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'VIEX',
      debugShowCheckedModeBanner: false,
      routerConfig: _router,
      theme: naturalTheme(),
    );
  }
}
