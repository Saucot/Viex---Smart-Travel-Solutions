import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../controllers/auth_controller.dart';
import 'viex_ui.dart';

ThemeData naturalTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: ViexPalette.blue,
    primary: ViexPalette.blue,
    onPrimary: Colors.white,
    primaryContainer: ViexPalette.sky,
    onPrimaryContainer: ViexPalette.blueDeep,
    secondary: ViexPalette.blueDeep,
    onSecondary: Colors.white,
    secondaryContainer: ViexPalette.sand,
    onSecondaryContainer: ViexPalette.blueDeep,
    surface: Colors.white,
    onSurface: ViexPalette.ink,
    onSurfaceVariant: ViexPalette.muted,
    outline: ViexPalette.controlOutline,
    outlineVariant: ViexPalette.lightGrey,
    error: ViexPalette.error,
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(18));
  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  return base.copyWith(
    scaffoldBackgroundColor: Colors.white,
    textTheme: base.textTheme.copyWith(
      headlineMedium: base.textTheme.headlineMedium?.copyWith(
        fontWeight: FontWeight.w600,
      ),
      titleLarge: base.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w600,
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: const StadiumBorder(),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: ViexPalette.blueDeep,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: ViexPalette.blueDeep),
    ),
    cardTheme: CardThemeData(
      color: ViexPalette.sand,
      elevation: 0,
      shape: shape,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: ViexPalette.ivory,
      selectedColor: ViexPalette.sand,
      side: BorderSide.none,
      shape: const StadiumBorder(),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: ViexPalette.ivory,
      hintStyle: const TextStyle(color: ViexPalette.muted),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: ViexPalette.ivory,
      indicatorColor: ViexPalette.sky,
      surfaceTintColor: Colors.transparent,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? ViexPalette.blue
              : ViexPalette.muted,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 11,
          color: states.contains(WidgetState.selected)
              ? ViexPalette.blue
              : ViexPalette.muted,
        ),
      ),
    ),
    drawerTheme: const DrawerThemeData(
      backgroundColor: ViexPalette.ivory,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(28)),
      ),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: ViexPalette.blue,
      linearTrackColor: ViexPalette.sand,
      circularTrackColor: ViexPalette.sand,
    ),
  );
}

String profileInitials(String name) {
  final words = name.trim().split(RegExp(r'\s+', unicode: true));
  if (words.first.isEmpty) return '';
  return (words.length == 1
          ? words.first.characters.first
          : '${words.first.characters.first}${words.last.characters.first}')
      .toUpperCase();
}

class AccountAvatar extends StatelessWidget {
  const AccountAvatar({super.key, required this.name, this.radius = 20});
  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final initials = profileInitials(name);
    return CircleAvatar(
      radius: radius,
      backgroundColor: ViexPalette.blue,
      foregroundColor: Colors.white,
      child: initials.isEmpty
          ? const Icon(Icons.person)
          : Padding(
              padding: const EdgeInsets.all(6),
              child: FittedBox(
                child: Text(initials, style: TextStyle(fontSize: radius * .8)),
              ),
            ),
    );
  }
}

class NaturalScaffold extends StatelessWidget {
  const NaturalScaffold({
    super.key,
    required this.title,
    required this.active,
    required this.auth,
    required this.body,
    this.headerAction,
  });
  final String title;
  final int active;
  final AuthController auth;
  final Widget body;
  final Widget? headerAction;

  @override
  Widget build(BuildContext context) => Scaffold(
    drawer: _AccountDrawer(auth: auth),
    bottomNavigationBar: ViexBottomNav(active: active),
    body: SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 16, 10),
            child: Row(
              children: [
                Builder(
                  builder: (context) => ListenableBuilder(
                    listenable: auth,
                    builder: (_, _) => IconButton(
                      tooltip: 'Abrir menú de cuenta',
                      onPressed: Scaffold.of(context).openDrawer,
                      icon: AccountAvatar(
                        name: auth.confirmedProfile?.name ?? '',
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                ?headerAction,
              ],
            ),
          ),
          Expanded(child: body),
        ],
      ),
    ),
  );
}

class _AccountDrawer extends StatelessWidget {
  const _AccountDrawer({required this.auth});
  final AuthController auth;

  void _open(BuildContext context, String path) {
    Scaffold.of(context).closeDrawer();
    context.push(path);
  }

  @override
  Widget build(BuildContext context) => Drawer(
    semanticLabel: 'Menú de cuenta',
    child: SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: IntrinsicHeight(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
                child: ListenableBuilder(
                  listenable: auth,
                  builder: (context, _) {
                    final profile = auth.confirmedProfile;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: IconButton(
                            tooltip: 'Cerrar menú de cuenta',
                            onPressed: Scaffold.of(context).closeDrawer,
                            icon: const Icon(Icons.close),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Center(
                          child: AccountAvatar(
                            name: profile?.name ?? '',
                            radius: 44,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          profile?.name ??
                              (auth.isLoading
                                  ? 'Comprobando sesión…'
                                  : switch (auth.status) {
                                      AuthStatus.unauthenticated => 'Invitado',
                                      AuthStatus.error =>
                                        'Sesión no disponible',
                                      _ => 'Perfil no disponible',
                                    }),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        if (profile != null)
                          Text(profile.email, textAlign: TextAlign.center),
                        const SizedBox(height: 24),
                        ListTile(
                          leading: const Icon(Icons.person_outline),
                          title: const Text('Información de cuenta'),
                          onTap: () => _open(context, '/perfil'),
                        ),
                        ListTile(
                          leading: const Icon(Icons.palette_outlined),
                          title: const Text('Personalización cromática'),
                          onTap:
                              !auth.isLoading &&
                                  (profile != null ||
                                      auth.status == AuthStatus.unauthenticated)
                              ? () => _open(context, '/perfil?color=1')
                              : null,
                        ),
                        const Divider(),
                        const Spacer(),
                        if (auth.user != null)
                          ListTile(
                            textColor: Theme.of(context).colorScheme.error,
                            iconColor: Theme.of(context).colorScheme.error,
                            leading: const Icon(Icons.logout),
                            title: const Text('Cerrar sesión'),
                            onTap: () async {
                              Scaffold.of(context).closeDrawer();
                              await auth.signOut();
                            },
                          )
                        else if (!auth.isLoading)
                          ListTile(
                            leading: const Icon(Icons.login),
                            title: const Text('Iniciar sesión'),
                            onTap: () => _open(context, '/iniciar-sesion'),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class NaturalCard extends StatelessWidget {
  const NaturalCard({
    super.key,
    required this.child,
    this.color = ViexPalette.ivory,
    this.padding = const EdgeInsets.all(16),
  });
  final Widget child;
  final Color color;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Padding(padding: padding, child: child),
  );
}

class NaturalSection extends StatelessWidget {
  const NaturalSection({
    super.key,
    required this.title,
    required this.child,
    this.action,
  });
  final String title;
  final Widget child;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            ?action,
          ],
        ),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );
}

class NaturalMapCard extends StatelessWidget {
  const NaturalMapCard({
    super.key,
    required this.title,
    required this.actionLabel,
    required this.onOpen,
    this.tooltip,
  });
  final String title;
  final String actionLabel;
  final VoidCallback onOpen;
  final String? tooltip;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(20),
    child: CustomPaint(
      painter: const _IllustratedMap(),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            NaturalCard(
              color: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleMedium),
                  const Text('Vista ilustrativa'),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Tooltip(
                message: tooltip ?? actionLabel,
                child: FilledButton.icon(
                  onPressed: onOpen,
                  icon: const Icon(Icons.open_in_full),
                  label: Text(actionLabel),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _IllustratedMap extends CustomPainter {
  const _IllustratedMap();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.drawRect(Offset.zero & size, Paint()..color = ViexPalette.sand);
    canvas.drawOval(
      Rect.fromLTWH(-w * .25, -h * .6, w * .85, h * 1.65),
      Paint()..color = const Color(0xFFD8E3CF),
    );
    canvas.drawOval(
      Rect.fromLTWH(w * .63, h * .46, w * .5, h),
      Paint()..color = ViexPalette.cyan.withValues(alpha: .18),
    );
    final roads = Paint()
      ..color = Colors.white.withValues(alpha: .8)
      ..strokeWidth = 3;
    for (var i = 0; i < 5; i++) {
      canvas.drawLine(
        Offset(w * (i / 5 - .18), 0),
        Offset(w * (i / 5 + .25), h),
        roads,
      );
    }
    canvas.drawLine(Offset(0, h * .72), Offset(w, h * .36), roads);
    canvas.drawLine(Offset(0, h * .45), Offset(w, h * .09), roads);
  }

  @override
  bool shouldRepaint(covariant _IllustratedMap oldDelegate) => false;
}
