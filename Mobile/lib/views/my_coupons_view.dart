import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../controllers/auth_controller.dart';
import '../controllers/commercial_catalog_controller.dart';
import '../controllers/commercial_rewards_controller.dart';
import '../models/commercial_reward.dart';
import 'widgets/natural_ui.dart';
import 'widgets/reward_qr_code.dart';
import 'widgets/viex_ui.dart';

enum _CouponFilter { all, available, redeemed, expired }

final myCouponsRouteObserver = RouteObserver<ModalRoute<dynamic>>();

class MyCouponsView extends StatefulWidget {
  const MyCouponsView({
    super.key,
    required this.authController,
    this.rewards,
    this.catalog,
    this.now,
  });

  final AuthController authController;
  final CommercialRewardsController? rewards;
  final CommercialCatalogController? catalog;
  final DateTime Function()? now;

  @override
  State<MyCouponsView> createState() => _MyCouponsViewState();
}

class _MyCouponsViewState extends State<MyCouponsView> with RouteAware {
  _CouponFilter _filter = _CouponFilter.all;
  bool _loadScheduled = false;
  ModalRoute<dynamic>? _route;

  DateTime _nowUtc() => (widget.now ?? DateTime.now)().toUtc();

  @override
  void initState() {
    super.initState();
    _scheduleLoad();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route == _route) return;
    myCouponsRouteObserver.unsubscribe(this);
    _route = route;
    if (route != null) myCouponsRouteObserver.subscribe(this, route);
  }

  @override
  void didPopNext() {
    _scheduleLoad();
  }

  @override
  void didUpdateWidget(covariant MyCouponsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rewards != widget.rewards) {
      _scheduleLoad();
    }
  }

  void _scheduleLoad() {
    final rewards = widget.rewards;
    if (_loadScheduled ||
        rewards == null ||
        !rewards.available ||
        rewards.myCouponsLoading) {
      return;
    }
    _loadScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadScheduled = false;
      if (!mounted || !(_route?.isCurrent ?? true)) return;
      final current = widget.rewards;
      if (current != null &&
          current.available &&
          !current.myCouponsLoading) {
        unawaited(current.refreshMyCoupons(force: true));
      }
    });
  }

  @override
  void dispose() {
    myCouponsRouteObserver.unsubscribe(this);
    super.dispose();
  }

  String? _commerceName(UserCoupon coupon) {
    if (coupon.comercioName case final name?) return name;
    final comercioId = coupon.comercioId;
    if (comercioId == null || widget.catalog == null || !widget.catalog!.available) {
      return null;
    }
    return widget.catalog!.find(comercioId)?.name;
  }

  @override
  Widget build(BuildContext context) {
    final auth = widget.authController;
    final rewards = widget.rewards;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mis cupones'),
        actions: [
          if (rewards != null && rewards.available)
            IconButton(
              tooltip: 'Actualizar cupones',
              onPressed: rewards.myCouponsLoading
                  ? null
                  : () => rewards.refreshMyCoupons(force: true),
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListenableBuilder(
          listenable: Listenable.merge([auth, rewards, widget.catalog]),
          builder: (context, _) {
            if (auth.isLoading) {
              return const Padding(
                padding: EdgeInsets.all(20),
                child: LinearProgressIndicator(
                  semanticsLabel: 'Comprobando sesión',
                ),
              );
            }
            final guest =
                auth.status == AuthStatus.unauthenticated && auth.user == null;
            if (guest) {
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  NaturalCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Inicia sesión para consultar los cupones y QR que hayas obtenido.',
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: () => context.push('/iniciar-sesion'),
                          child: const Text('Iniciar sesión'),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            }
            if (auth.confirmedProfile == null || rewards == null) {
              return ListView(
                padding: const EdgeInsets.all(16),
                children: const [
                  NaturalCard(
                    child: Text(
                      'Tu perfil no está disponible para consultar cupones en esta sesión.',
                    ),
                  ),
                ],
              );
            }

            final nowUtc = _nowUtc();
            final allCoupons = rewards.effectiveMyCoupons;
            final filtered = allCoupons.where((item) {
              final status = item.statusAt(nowUtc);
              return switch (_filter) {
                _CouponFilter.all => true,
                _CouponFilter.available => status == UserCouponStatus.available,
                _CouponFilter.redeemed => status == UserCouponStatus.redeemed,
                _CouponFilter.expired => status == UserCouponStatus.expired,
              };
            }).toList(growable: false);

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (rewards.myCouponsLoading)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: LinearProgressIndicator(
                      semanticsLabel: 'Consultando Mis cupones',
                    ),
                  ),
                if (rewards.myCouponsError case final error?)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Semantics(
                      liveRegion: true,
                      child: NaturalCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(error),
                            if (allCoupons.isNotEmpty)
                              const Text(
                                'No se pudo confirmar el estado actual con el servidor. La información mostrada puede estar desactualizada.',
                              ),
                            TextButton(
                              onPressed: () =>
                                  rewards.refreshMyCoupons(force: true),
                              child: const Text('Reintentar'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (allCoupons.isNotEmpty) ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      ChoiceChip(
                        label: const Text('Todos'),
                        selected: _filter == _CouponFilter.all,
                        onSelected: (_) =>
                            setState(() => _filter = _CouponFilter.all),
                      ),
                      ChoiceChip(
                        label: const Text('Disponibles'),
                        selected: _filter == _CouponFilter.available,
                        onSelected: (_) =>
                            setState(() => _filter = _CouponFilter.available),
                      ),
                      ChoiceChip(
                        label: const Text('Canjeados'),
                        selected: _filter == _CouponFilter.redeemed,
                        onSelected: (_) =>
                            setState(() => _filter = _CouponFilter.redeemed),
                      ),
                      ChoiceChip(
                        label: const Text('Vencidos'),
                        selected: _filter == _CouponFilter.expired,
                        onSelected: (_) =>
                            setState(() => _filter = _CouponFilter.expired),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                if (!rewards.myCouponsLoading &&
                    rewards.myCouponsError == null &&
                    allCoupons.isEmpty)
                  NaturalCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Aún no has obtenido cupones comerciales. Explora establecimientos cercanos para desbloquear recompensas.',
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: () => context.go('/explorar'),
                          child: const Text('Explorar establecimientos'),
                        ),
                      ],
                    ),
                  )
                else if (allCoupons.isNotEmpty && filtered.isEmpty)
                  const NaturalCard(
                    child: Text('No hay cupones con el filtro seleccionado.'),
                  )
                else
                  for (var i = 0; i < filtered.length; i++) ...[
                    if (i > 0) const SizedBox(height: 12),
                    _UserCouponCard(
                      coupon: filtered[i],
                      commerceName: _commerceName(filtered[i]),
                      status: filtered[i].statusAt(nowUtc),
                      unconfirmed: rewards.myCouponsError != null,
                      onQrSheetClosed: _scheduleLoad,
                    ),
                  ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _UserCouponCard extends StatelessWidget {
  const _UserCouponCard({
    required this.coupon,
    required this.commerceName,
    required this.status,
    this.unconfirmed = false,
    this.onQrSheetClosed,
  });

  final UserCoupon coupon;
  final String? commerceName;
  final UserCouponStatus status;
  final bool unconfirmed;
  final VoidCallback? onQrSheetClosed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final localizations = MaterialLocalizations.of(context);
    final mutedStyle = theme.textTheme.bodySmall?.copyWith(
      color: ViexPalette.muted,
    );
    final showUnconfirmed = unconfirmed && status == UserCouponStatus.available;
    final (badgeColor, badgeTextColor) = showUnconfirmed
        ? (ViexPalette.lightGrey, ViexPalette.warning)
        : switch (status) {
            UserCouponStatus.available => (
              ViexPalette.sky,
              ViexPalette.success,
            ),
            UserCouponStatus.redeemed => (
              ViexPalette.sand,
              ViexPalette.blueDeep,
            ),
            UserCouponStatus.expired => (
              ViexPalette.lightGrey,
              ViexPalette.muted,
            ),
          };
    final badgeText = showUnconfirmed
        ? 'Estado sin confirmar'
        : userCouponStatusLabel(status);

    return NaturalCard(
      color: ViexPalette.ivory,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: badgeColor,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: Text(
                badgeText,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: badgeTextColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(coupon.title, style: theme.textTheme.titleMedium),
          if (commerceName case final name?) ...[
            const SizedBox(height: 2),
            Text(name, style: mutedStyle),
          ],
          if (coupon.description case final description?) ...[
            const SizedBox(height: 6),
            Text(description),
          ],
          if (coupon.obtainedAt case final obtainedAt?) ...[
            const SizedBox(height: 6),
            Text(
              'Obtenido el ${localizations.formatMediumDate(obtainedAt.toLocal())}',
              style: mutedStyle,
            ),
          ],
          if (coupon.redeemedAt case final redeemedAt?) ...[
            const SizedBox(height: 2),
            Text(
              'Canjeado el ${localizations.formatMediumDate(redeemedAt.toLocal())}',
              style: mutedStyle,
            ),
          ] else if (coupon.expiresAt case final expiresAt?) ...[
            const SizedBox(height: 2),
            Text(
              status == UserCouponStatus.expired
                  ? 'Venció el ${localizations.formatMediumDate(expiresAt.toLocal())}'
                  : 'Vence el ${localizations.formatMediumDate(expiresAt.toLocal())}',
              style: mutedStyle,
            ),
          ],
          if (status == UserCouponStatus.available && !unconfirmed) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () async {
                await showRewardQrSheet(
                  context,
                  tokenCanje: coupon.tokenCanje,
                  title: coupon.title,
                  commerceName: commerceName,
                  expiresAt: coupon.expiresAt,
                );
                if (context.mounted) {
                  onQrSheetClosed?.call();
                }
              },
              icon: const Icon(Icons.qr_code_2),
              label: const Text('Mostrar QR de canje'),
            ),
          ] else if (showUnconfirmed) ...[
            const SizedBox(height: 8),
            Text(
              'Actualiza tus cupones para confirmar su disponibilidad antes de mostrar el QR.',
              style: mutedStyle,
            ),
          ],
        ],
      ),
    );
  }
}
