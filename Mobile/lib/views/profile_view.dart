import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../controllers/auth_controller.dart';
import '../controllers/profile_color_controller.dart';
import '../models/user_profile.dart';
import 'widgets/viex_ui.dart';

extension on ProfileHeaderColor {
  (String, Color) get swatch => switch (this) {
    ProfileHeaderColor.sky => ('Celeste VIEX', ViexPalette.sky),
    ProfileHeaderColor.lavender => ('Lavanda', const Color(0xFFE5DDF5)),
    ProfileHeaderColor.mint => ('Menta', const Color(0xFFDCEFE1)),
    ProfileHeaderColor.sand => ('Arena', const Color(0xFFFBEACB)),
    ProfileHeaderColor.rose => ('Rosa', const Color(0xFFF8DCE5)),
    ProfileHeaderColor.pearl => ('Gris perla', const Color(0xFFE5E8EC)),
  };
}

class ProfileView extends StatefulWidget {
  const ProfileView({
    super.key,
    required this.authController,
    required this.colors,
    this.openColors = false,
  });

  final AuthController authController;
  final ProfileColorController colors;
  final bool openColors;

  @override
  State<ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends State<ProfileView> {
  AuthController get _auth => widget.authController;
  bool _colorRequestUsed = false;

  UserProfile? get _confirmedProfile => _auth.confirmedProfile;

  bool get _isGuest =>
      !_auth.isLoading &&
      _auth.status == AuthStatus.unauthenticated &&
      _auth.user == null;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: ViexPalette.ivory,
    appBar: AppBar(
      backgroundColor: ViexPalette.ivory,
      leading: IconButton(
        tooltip: 'Volver',
        icon: const Icon(Icons.arrow_back),
        onPressed: () =>
            context.canPop() ? context.pop() : context.go('/inicio'),
      ),
    ),
    body: SafeArea(
      bottom: false,
      child: ListenableBuilder(listenable: _auth, builder: _buildContent),
    ),
  );

  Widget _buildContent(BuildContext context, Widget? child) {
    final profile = _confirmedProfile;
    final canChooseColor = profile != null || _isGuest;
    return FutureBuilder<void>(
      key: ValueKey((canChooseColor, profile?.authId)),
      future: canChooseColor ? widget.colors.load(profile?.authId) : null,
      builder: (context, _) => _buildProfile(context, profile, canChooseColor),
    );
  }

  Widget _buildProfile(
    BuildContext context,
    UserProfile? profile,
    bool canChooseColor,
  ) {
    final accountId = profile?.authId;
    final color = canChooseColor
        ? widget.colors.colorFor(accountId)
        : ProfileHeaderColor.sky;
    final name = profile?.fullName ?? '';
    final profileEmail = profile?.email.trim() ?? '';
    final email = profileEmail.isNotEmpty
        ? profileEmail
        : (profile == null ? '' : _auth.user?.email?.trim() ?? '');

    return ListView(
      children: [
        _ProfileHeader(
          name: name,
          initials: profile?.initials ?? '',
          email: email,
          color: color.swatch.$2,
          colorSelector: canChooseColor
              ? _ProfileColorMenu(
                  key: ValueKey(accountId),
                  selected: color,
                  onReady: widget.openColors && !_colorRequestUsed
                      ? () {
                          if (_colorRequestUsed) return false;
                          _colorRequestUsed = true;
                          return true;
                        }
                      : null,
                  onSelect: (choice) {
                    final current = _confirmedProfile;
                    if (current?.authId == accountId &&
                        (current != null || _isGuest)) {
                      setState(() {
                        unawaited(widget.colors.select(accountId, choice));
                      });
                    }
                  },
                )
              : null,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Mi cuenta',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              if (profile != null) ...[
                _AccountRow(
                  icon: Icons.person_outline,
                  label: 'Nombre',
                  value: name.isEmpty ? 'No disponible' : name,
                ),
                const Divider(height: 1, color: ViexPalette.lightGrey),
                _AccountRow(
                  icon: Icons.email_outlined,
                  label: 'Correo electrónico',
                  value: email.isEmpty ? 'No disponible' : email,
                ),
              ] else if (_auth.isLoading) ...[
                const Center(child: CircularProgressIndicator()),
                const SizedBox(height: 12),
                const Text('Comprobando sesión…', textAlign: TextAlign.center),
              ] else ...[
                Text(
                  _auth.message ??
                      (_isGuest
                          ? 'Inicia sesión para ver los datos de tu cuenta.'
                          : 'No pudimos confirmar tu perfil.'),
                ),
                if (_auth.user == null) ...[
                  const SizedBox(height: 20),
                  FilledButton.tonal(
                    onPressed: () => context.push('/iniciar-sesion'),
                    child: const Text('Iniciar sesión'),
                  ),
                ] else if (_auth.canRetryProfile) ...[
                  const SizedBox(height: 20),
                  FilledButton.tonal(
                    onPressed: _auth.retryProfile,
                    child: const Text('Reintentar consulta del perfil'),
                  ),
                ],
              ],
              if (!_auth.isLoading && _auth.user != null) ...[
                const SizedBox(height: 24),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: ViexPalette.blue,
                    side: const BorderSide(color: ViexPalette.blue),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    minimumSize: const Size(0, 52),
                  ),
                  onPressed: _auth.signOut,
                  icon: const Icon(Icons.logout),
                  label: const Text('Cerrar sesión'),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({
    required this.name,
    required this.initials,
    required this.email,
    required this.color,
    required this.colorSelector,
  });

  final String name;
  final String initials;
  final String email;
  final Color color;
  final Widget? colorSelector;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return DecoratedBox(
      key: const ValueKey('profile-header'),
      decoration: BoxDecoration(
        color: color,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Mi perfil',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                ?colorSelector,
              ],
            ),
            const SizedBox(height: 20),
            CircleAvatar(
              radius: 53,
              backgroundColor: Colors.white,
              child: CircleAvatar(
                key: const ValueKey('profile-avatar'),
                radius: 49,
                backgroundColor: color,
                foregroundColor: ViexPalette.blue,
                child: initials.isEmpty
                    ? const Icon(Icons.person_outline, size: 42)
                    : Padding(
                        padding: const EdgeInsets.all(10),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            initials,
                            style: theme.textTheme.headlineMedium?.copyWith(
                              color: ViexPalette.blueDeep,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
              ),
            ),
            if (name.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                name,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
            ],
            if (email.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                email,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ProfileColorMenu extends StatefulWidget {
  const _ProfileColorMenu({
    super.key,
    required this.selected,
    required this.onSelect,
    this.onReady,
  });

  final ProfileHeaderColor selected;
  final ValueChanged<ProfileHeaderColor> onSelect;
  final bool Function()? onReady;

  @override
  State<_ProfileColorMenu> createState() => _ProfileColorMenuState();
}

class _ProfileColorMenuState extends State<_ProfileColorMenu> {
  static const _panelWidth = 180.0;
  final _menu = MenuController();

  @override
  void initState() {
    super.initState();
    if (widget.onReady != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.onReady?.call() == true) _menu.open();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = ProfileHeaderColor.values;

    return MenuAnchor(
      controller: _menu,
      consumeOutsideTap: true,
      alignmentOffset: const Offset(-_panelWidth, 6),
      style: const MenuStyle(
        alignment: Alignment.bottomRight,
        backgroundColor: WidgetStatePropertyAll(Colors.white),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(16)),
          ),
        ),
        padding: WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 8)),
      ),
      menuChildren: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: SizedBox(
            width: _panelWidth - 24,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Color del encabezado',
                  style: Theme.of(context).textTheme.titleSmall,
                  textAlign: TextAlign.center,
                ),
                for (final row in [colors.take(3), colors.skip(3)])
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (final color in row)
                        IconButton(
                          tooltip: color.swatch.$1,
                          isSelected: color == widget.selected,
                          onPressed: () {
                            _menu.close();
                            widget.onSelect(color);
                          },
                          icon: SizedBox.square(
                            dimension: 32,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: color.swatch.$2,
                                shape: BoxShape.circle,
                                border: color == widget.selected
                                    ? Border.all(
                                        color: ViexPalette.blue,
                                        width: 2,
                                      )
                                    : null,
                              ),
                              child: color == widget.selected
                                  ? const Icon(
                                      Icons.check,
                                      color: ViexPalette.blue,
                                      size: 20,
                                    )
                                  : null,
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
      builder: (context, controller, child) => IconButton.filledTonal(
        tooltip: 'Personalizar color del encabezado',
        style: IconButton.styleFrom(
          foregroundColor: ViexPalette.blue,
          backgroundColor: Colors.white.withValues(alpha: 0.65),
        ),
        icon: const Icon(Icons.brush_outlined),
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: ProfileHeaderColor.sky.swatch.$2,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: ViexPalette.blue),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(value, style: theme.textTheme.bodyLarge),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
