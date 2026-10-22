import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import 'controllers/budget_controller.dart';
import 'views/budget_view.dart';
import 'views/experience_detail_view.dart';
import 'views/explore_view.dart';
import 'views/home_view.dart';
import 'views/map_view.dart';
import 'views/sign_in_view.dart';
import 'views/sign_up_view.dart';
import 'views/welcome_view.dart';

const _mapboxAccessToken = String.fromEnvironment('ACCESS_TOKEN');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Se conserva el requisito de token público de Mapbox de la rama base.
  if (_mapboxAccessToken.trim().isEmpty) {
    throw StateError(
      'Falta el token público de Mapbox. Inicia la aplicación con '
      '--dart-define=ACCESS_TOKEN=<TOKEN_PUBLICO>.',
    );
  }
  MapboxOptions.setAccessToken(_mapboxAccessToken);
  runApp(const MyApp());
}

GoRouter buildViexRouter({required BudgetController budgetController}) =>
    GoRouter(
      initialLocation: '/bienvenida',
      routes: [
        GoRoute(path: '/bienvenida', builder: (_, _) => const WelcomeView()),
        GoRoute(path: '/registro', builder: (_, _) => const SignUpView()),
        GoRoute(path: '/iniciar-sesion', builder: (_, _) => const SignInView()),
        GoRoute(path: '/inicio', builder: (_, _) => const HomeView()),
        GoRoute(path: '/explorar', builder: (_, _) => const ExploreView()),
        GoRoute(
          path: '/presupuesto',
          builder: (_, _) => BudgetView(controller: budgetController),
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
            body: const MapView(),
          ),
        ),
      ],
    );

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _budgetController = BudgetController();
  late final GoRouter _router = buildViexRouter(
    budgetController: _budgetController,
  );

  @override
  void dispose() {
    _router.dispose();
    _budgetController.dispose();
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
