import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'controllers/budget_controller.dart';
import 'controllers/auth_controller.dart';
import 'controllers/itinerary_controller.dart';
import 'controllers/itinerary_map_controller.dart';
import 'services/itinerary_service.dart';
import 'services/device_location_service.dart';
import 'services/budget_optimizer_service.dart';
import 'services/supabase_auth_config.dart';
import 'services/supabase_auth_service.dart';
import 'views/budget_view.dart';
import 'views/experience_detail_view.dart';
import 'views/explore_view.dart';
import 'views/home_view.dart';
import 'views/gps_view.dart';
import 'views/map_view.dart';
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
}) => GoRouter(
  observers: [gpsRouteObserver],
  initialLocation: '/bienvenida',
  routes: [
    GoRoute(path: '/bienvenida', builder: (_, _) => const WelcomeView()),
    GoRoute(path: '/registro', builder: (_, _) => const SignUpView()),
    GoRoute(
      path: '/iniciar-sesion',
      builder: (_, _) => SignInView(controller: authController),
    ),
    GoRoute(path: '/inicio', builder: (_, _) => const HomeView()),
    GoRoute(path: '/gps', builder: (_, _) => GpsView(service: locationService)),
    GoRoute(path: '/explorar', builder: (_, _) => const ExploreView()),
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

class MyApp extends StatefulWidget {
  const MyApp({
    super.key,
    this.authService = const UnavailableAuthService(),
    this.itineraryService = const UnavailableItineraryService(),
    this.optimizerService,
    this.locationService,
  });

  final AuthService authService;
  final ItineraryService itineraryService;
  final BudgetOptimizerService? optimizerService;
  final DeviceLocationService? locationService;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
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
    _mapController.dispose();
    _itineraryController.dispose();
    _budgetController.dispose();
    widget.optimizerService?.close();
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
