import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'controllers/budget_controller.dart';
import 'controllers/gps_controller.dart';
import 'controllers/mission_controller.dart';
import 'models/tourist_mission.dart';
import 'services/gps_mission_location_verifier.dart';
import 'views/mission_list_view.dart';
import 'views/mission_location_view.dart';
import 'views/mission_riddle_view.dart';
import 'views/mission_completed_view.dart';
import 'views/widgets/mission_ui.dart';
import 'controllers/auth_controller.dart';
import 'controllers/itinerary_controller.dart';
import 'controllers/itinerary_map_controller.dart';
import 'controllers/profile_color_controller.dart';
import 'services/itinerary_service.dart';
import 'services/device_location_service.dart';
import 'services/budget_optimizer_service.dart';
import 'services/coupon_qr_service.dart';
import 'services/supabase_auth_config.dart';
import 'services/supabase_auth_service.dart';
import 'views/budget_view.dart';
import 'views/coupon_qr_view.dart';
import 'views/experience_detail_view.dart';
import 'views/explore_view.dart';
import 'views/home_view.dart';
import 'views/itineraries_view.dart';
import 'views/gps_view.dart';
import 'views/map_view.dart';
import 'views/profile_view.dart';
import 'views/sign_in_view.dart';
import 'views/sign_up_view.dart';
import 'views/welcome_view.dart';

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
  DeviceLocationService? locationService,
  MissionController? missionController,
  CouponQrService? couponQrService,
  ProfileColorController? profileColors,
}) => GoRouter(
  refreshListenable: missionController,
  observers: [gpsRouteObserver, missionRouteObserver, couponQrRouteObserver],
  initialLocation: '/bienvenida',
  routes: [
    GoRoute(path: '/bienvenida', builder: (_, _) => const WelcomeView()),
    GoRoute(path: '/registro', builder: (_, _) => const SignUpView()),
    GoRoute(
      path: '/iniciar-sesion',
      builder: (_, _) => SignInView(controller: authController),
    ),
    GoRoute(
      path: '/inicio',
      builder: (_, _) => HomeView(authController: authController),
    ),
    GoRoute(
      path: '/cupones/consultar',
      builder: (context, _) => couponQrService == null
          ? Scaffold(
              appBar: AppBar(title: const Text('Consultar cupón')),
              body: const Center(child: Text('La consulta no está disponible.')),
            )
          : CouponQrView(
              authController: authController,
              couponService: couponQrService,
              onExit: () => context.go('/inicio'),
            ),
    ),
    GoRoute(
      path: '/gps',
      builder: (_, _) => GpsView(service: locationService),
    ),
    GoRoute(
      path: '/misiones',
      redirect: (_, _) => missionController == null ? '/inicio' : null,
      builder: (_, _) => MissionListView(controller: missionController!),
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
    GoRoute(path: '/explorar', builder: (_, _) => const ExploreView()),
    GoRoute(
      path: '/itinerarios',
      builder: (_, _) => ItinerariesView(
        controller: itineraryController,
        authController: authController,
      ),
    ),
    _profileRoute(authController, profileColors ?? ProfileColorController()),
    GoRoute(
      path: '/presupuesto',
      builder: (_, _) => BudgetView(
        controller: budgetController,
        itineraryController: itineraryController,
      ),
    ),
    GoRoute(
      path: '/experiencia/:id',
      builder: (_, state) =>
          ExperienceDetailView(experienceId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/mapa',
      builder: (_, _) => Scaffold(
        appBar: AppBar(title: const Text('Mapa VIEX')),
        body: MapView(
          controller: mapController,
          mapCanvasBuilder: mapCanvasBuilder,
        ),
      ),
    ),
  ],
);

GoRoute _profileRoute(
  AuthController authController,
  ProfileColorController colors,
) => GoRoute(
  path: '/perfil',
  builder: (_, _) =>
      ProfileView(authController: authController, colors: colors),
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
    this.missionLocationService,
    this.missionCatalog,
  });

  final AuthService authService;
  final ItineraryService itineraryService;
  final BudgetOptimizerService? optimizerService;
  final CouponQrService? couponQrService;
  final DeviceLocationService? locationService;
  final DeviceLocationService? missionLocationService;
  final Iterable<TouristMission>? missionCatalog;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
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
  late final _itineraryController = ItineraryController(
    authController: _authController,
    budgetController: _budgetController,
    itineraryService: widget.itineraryService,
  );
  late final GoRouter _router = buildViexRouter(
    budgetController: _budgetController,
    authController: _authController,
    itineraryController: _itineraryController,
    mapController: _mapController,
    locationService: widget.locationService,
    missionController: _missionController,
    couponQrService: widget.couponQrService,
  );
  late final _mapController = ItineraryMapController(
    itineraries: _itineraryController,
    budget: _budgetController,
  );

  Future<String?> _simulationToken({bool forceRefresh = false}) async {
    if (!_itineraryController.canSimulate) return null;
    final token = await _authController.validAccessToken(
      forceRefresh: forceRefresh,
    );
    return _itineraryController.canSimulate ? token : null;
  }

  @override
  void dispose() {
    _router.dispose();
    _missionController.dispose();
    _missionVerifier.dispose();
    _missionGps.dispose();
    _mapController.dispose();
    _itineraryController.dispose();
    _budgetController.dispose();
    widget.optimizerService?.close();
    widget.couponQrService?.close();
    _authController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'VIEX',
      debugShowCheckedModeBanner: false,
      routerConfig: _router,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0176A9)),
        scaffoldBackgroundColor: Colors.white,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
        ),
      ),
    );
  }
}
