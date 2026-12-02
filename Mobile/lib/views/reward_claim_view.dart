import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../controllers/commercial_catalog_controller.dart';
import '../controllers/commercial_rewards_controller.dart';
import '../models/commercial_place.dart';
import '../models/commercial_reward.dart';
import 'widgets/natural_ui.dart';
import 'widgets/reward_qr_code.dart';
import 'widgets/viex_ui.dart';

final rewardClaimRouteObserver = RouteObserver<ModalRoute<dynamic>>();

class RewardClaimView extends StatefulWidget {
  const RewardClaimView({
    super.key,
    required this.comercioId,
    required this.couponId,
    required this.catalog,
    required this.rewards,
    this.now,
  });

  final String comercioId;
  final String couponId;
  final CommercialCatalogController catalog;
  final CommercialRewardsController rewards;
  final DateTime Function()? now;

  @override
  State<RewardClaimView> createState() => _RewardClaimViewState();
}

class _RewardClaimViewState extends State<RewardClaimView> with RouteAware {
  final _answerController = TextEditingController();
  ModalRoute<dynamic>? _route;
  bool _syncScheduled = false;
  bool _pendingForceCoupons = false;
  bool _copied = false;
  late int _lastSessionRevision = widget.rewards.sessionRevision;
  late String _lastCouponId = widget.couponId;

  DateTime _nowUtc() => (widget.now ?? DateTime.now)().toUtc();

  @override
  void initState() {
    super.initState();
    widget.rewards.addListener(_onRewardsChanged);
    _scheduleSync();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route == _route) return;
    rewardClaimRouteObserver.unsubscribe(this);
    _route = route;
    if (route != null) rewardClaimRouteObserver.subscribe(this, route);
  }

  @override
  void didUpdateWidget(covariant RewardClaimView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rewards != widget.rewards) {
      oldWidget.rewards.removeListener(_onRewardsChanged);
      widget.rewards.addListener(_onRewardsChanged);
    }
    if (oldWidget.comercioId != widget.comercioId ||
        oldWidget.couponId != widget.couponId ||
        oldWidget.rewards != widget.rewards) {
      _copied = false;
      _answerController.clear();
      _lastCouponId = widget.couponId;
      _lastSessionRevision = widget.rewards.sessionRevision;
      _scheduleSync();
    }
  }

  void _onRewardsChanged() {
    if (!mounted) return;
    if (_lastSessionRevision != widget.rewards.sessionRevision ||
        _lastCouponId != widget.couponId) {
      _lastSessionRevision = widget.rewards.sessionRevision;
      _lastCouponId = widget.couponId;
      _copied = false;
      _answerController.clear();
    }
  }

  void _scheduleSync({bool forceCoupons = false}) {
    if (forceCoupons) _pendingForceCoupons = true;
    if (_syncScheduled) return;
    _syncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncScheduled = false;
      final force = _pendingForceCoupons;
      _pendingForceCoupons = false;
      if (!mounted || !(_route?.isCurrent ?? true)) return;
      if (widget.catalog.available) {
        unawaited(widget.catalog.revalidate());
      }
      final place = widget.catalog.available
          ? widget.catalog.find(widget.comercioId)
          : null;
      if (place == null) return;
      if ((force || widget.rewards.activeComercioId != widget.comercioId) &&
          !widget.rewards.placeLoading) {
        unawaited(widget.rewards.loadForPlace(widget.comercioId, force: force));
      }
      if (widget.rewards.available) {
        unawaited(widget.rewards.revalidateMyCoupons(force: force));
      }
      final coupon = widget.rewards.placeCoupons
          .where((item) => item.id == widget.couponId)
          .firstOrNull;
      if (coupon != null) {
        widget.rewards.prepareClaim(comercioId: place.id, coupon: coupon);
      }
    });
  }

  @override
  void didPushNext() {
    widget.rewards.cancelActiveClaim(notify: false);
  }

  @override
  void didPopNext() {
    _scheduleSync(forceCoupons: true);
  }

  @override
  void dispose() {
    rewardClaimRouteObserver.unsubscribe(this);
    widget.rewards.removeListener(_onRewardsChanged);
    if (widget.rewards.claimCouponId == widget.couponId) {
      widget.rewards.cancelActiveClaim(notify: false);
    }
    _answerController.dispose();
    super.dispose();
  }

  Future<void> _copyToken(String token) async {
    try {
      await Clipboard.setData(ClipboardData(text: token));
      if (!mounted) return;
      setState(() => _copied = true);
    } on PlatformException {
      // Sin acción si el portapapeles no está disponible.
    }
  }

  String _formatValidity(BuildContext context, CommercialCoupon coupon) {
    final loc = MaterialLocalizations.of(context);
    final start = loc.formatMediumDate(coupon.startsAt.toLocal());
    final exp = coupon.expiresAt;
    if (exp == null) return 'Vigente desde $start';
    return 'Vigente del $start al ${loc.formatMediumDate(exp.toLocal())}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Recompensa comercial')),
      body: SafeArea(
        top: false,
        child: ListenableBuilder(
          listenable: Listenable.merge([widget.catalog, widget.rewards]),
          builder: (context, _) {
            final catalog = widget.catalog;
            final rewards = widget.rewards;

            if (!rewards.available) {
              return _messageView(
                'Inicia sesión para consultar y obtener recompensas comerciales.',
              );
            }

            if (catalog.loaded && catalog.find(widget.comercioId) == null) {
              return _messageView(
                'El establecimiento ya no está disponible en esta sesión.',
              );
            }

            final place = catalog.find(widget.comercioId);
            if (place == null) {
              if (catalog.loading) {
                return const Padding(
                  padding: EdgeInsets.all(20),
                  child: LinearProgressIndicator(
                    semanticsLabel: 'Consultando establecimiento',
                  ),
                );
              }
              return _messageView(
                'El establecimiento no está disponible en esta sesión.',
              );
            }

            final isForThisPlace = rewards.activeComercioId == place.id;
            final coupon = isForThisPlace
                ? rewards.placeCoupons
                      .where((item) => item.id == widget.couponId)
                      .firstOrNull
                : null;

            if (coupon == null) {
              if (!isForThisPlace || rewards.placeLoading) {
                if (!isForThisPlace) _scheduleSync();
                return const Padding(
                  padding: EdgeInsets.all(20),
                  child: LinearProgressIndicator(
                    semanticsLabel: 'Consultando cupón disponible',
                  ),
                );
              }
              if (rewards.placeError case final error?) {
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    NaturalCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(error),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: () =>
                                rewards.loadForPlace(place.id, force: true),
                            child: const Text('Reintentar'),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              }
              final specificError =
                  rewards.claimComercioId == place.id &&
                      rewards.claimCouponId == widget.couponId
                  ? rewards.claimError
                  : null;
              return _messageView(
                specificError ??
                    'El cupón solicitado no está disponible en este momento.',
              );
            }

            if (rewards.claimCouponId != coupon.id ||
                rewards.claimComercioId != place.id) {
              _scheduleSync();
            }

            return _buildContent(context, place, coupon, rewards);
          },
        ),
      ),
    );
  }

  Widget _messageView(String text) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      Semantics(
        liveRegion: true,
        child: NaturalCard(child: Text(text)),
      ),
    ],
  );

  Widget _buildContent(
    BuildContext context,
    CommercialPlace place,
    CommercialCoupon coupon,
    CommercialRewardsController rewards,
  ) {
    final theme = Theme.of(context);
    final nowUtc = _nowUtc();
    final owned = rewards.ownedCouponFor(coupon.id);
    final ownedStatus = owned?.statusAt(nowUtc);
    final isExpired =
        ownedStatus == UserCouponStatus.expired || coupon.isExpiredAt(nowUtc);
    final isThisClaim =
        rewards.claimComercioId == place.id &&
        rewards.claimCouponId == coupon.id;
    final step = isThisClaim ? rewards.claimStep : RewardClaimStep.idle;
    final unconfirmedOwned =
        rewards.myCouponsError != null &&
        !rewards.claimRefreshMyCouponsWarning &&
        ownedStatus == UserCouponStatus.available;
    final token =
        ownedStatus == UserCouponStatus.redeemed || isExpired || unconfirmedOwned
        ? null
        : (isThisClaim && step == RewardClaimStep.claimed
                  ? rewards.claimedToken
                  : null) ??
              (ownedStatus == UserCouponStatus.available
                  ? owned?.tokenCanje
                  : null);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        NaturalCard(
          color: ViexPalette.sand,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(place.name, style: theme.textTheme.labelLarge),
              const SizedBox(height: 4),
              Text(coupon.title, style: theme.textTheme.headlineSmall),
              if (coupon.description case final description?) ...[
                const SizedBox(height: 8),
                Text(description),
              ],
              const SizedBox(height: 10),
              Text(
                _formatValidity(context, coupon),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: ViexPalette.muted,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _Badge(
                    label: coupon.requiresRiddle
                        ? 'Requiere acertijo'
                        : 'Sin acertijo',
                  ),
                  if (coupon.redemptionLimit case final limit?)
                    _Badge(label: 'Límite: $limit canjes'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (ownedStatus == UserCouponStatus.redeemed) ...[
          NaturalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Cupón canjeado', style: theme.textTheme.titleMedium),
                const SizedBox(height: 6),
                const Text(
                  'Este cupón ya fue canjeado en el establecimiento.',
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => context.push('/mis-cupones'),
                  child: const Text('Ver Mis cupones'),
                ),
              ],
            ),
          ),
        ] else if (isExpired) ...[
          const NaturalCard(
            child: Text('Este cupón ya venció y no puede obtenerse.'),
          ),
        ] else if (unconfirmedOwned) ...[
          Semantics(
            liveRegion: true,
            child: NaturalCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Estado sin confirmar', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 6),
                  const Text(
                    'No se pudo confirmar con el servidor si este cupón sigue disponible para canje.',
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: rewards.myCouponsLoading
                        ? null
                        : () => rewards.refreshMyCoupons(force: true),
                    child: const Text('Reintentar actualización'),
                  ),
                ],
              ),
            ),
          ),
        ] else if (token != null) ...[
          _buildClaimedSection(context, token, rewards),
        ] else if (coupon.isNotStartedAt(nowUtc)) ...[
          const NaturalCard(
            child: Text('Esta promoción aún no inicia su vigencia.'),
          ),
        ] else ...[
          _buildAcquisitionSection(context, place, coupon, rewards, step),
        ],
      ],
    );
  }

  Widget _buildClaimedSection(
    BuildContext context,
    String token,
    CommercialRewardsController rewards,
  ) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NaturalCard(
          color: ViexPalette.ivory,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const ExcludeSemantics(
                    child: Icon(
                      Icons.check_circle_outline,
                      color: ViexPalette.success,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        'Cupón obtenido',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: ViexPalette.success,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Center(child: RewardQrCodeWidget(data: token, size: 210)),
              const SizedBox(height: 12),
              const Text(
                'Presenta este código QR individual al comercio para registrar tu canje.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: ViexPalette.lightGrey),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: SelectableText(
                    token,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => _copyToken(token),
                icon: Icon(_copied ? Icons.check : Icons.copy_outlined),
                label: Text(_copied ? 'Código copiado' : 'Copiar código'),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: () => context.push('/mis-cupones'),
                icon: const Icon(Icons.confirmation_number_outlined),
                label: const Text('Ver Mis cupones'),
              ),
            ],
          ),
        ),
        if (rewards.claimRefreshMyCouponsWarning) ...[
          const SizedBox(height: 12),
          NaturalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Tu cupón fue emitido, pero no se pudo actualizar Mis cupones automáticamente.',
                ),
                TextButton(
                  onPressed: rewards.myCouponsLoading
                      ? null
                      : () => rewards.refreshMyCoupons(force: true),
                  child: const Text('Reintentar actualización'),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildAcquisitionSection(
    BuildContext context,
    CommercialPlace place,
    CommercialCoupon coupon,
    CommercialRewardsController rewards,
    RewardClaimStep step,
  ) {
    final theme = Theme.of(context);
    final busy = rewards.isClaimBusy;
    final busyLabel = switch (step) {
      RewardClaimStep.verifyingLocationForRiddle =>
        'Verificando tu ubicación actual…',
      RewardClaimStep.loadingRiddle => 'Consultando acertijo…',
      RewardClaimStep.verifyingLocationForClaim =>
        'Revalidando tu ubicación actual…',
      RewardClaimStep.claiming => 'Obteniendo tu cupón…',
      _ => null,
    };
    final riddleQuestion = rewards.claimCouponId == coupon.id
        ? rewards.riddleQuestion
        : null;
    final showRiddleForm =
        coupon.requiresRiddle &&
        riddleQuestion != null &&
        (step == RewardClaimStep.riddleReady ||
            step == RewardClaimStep.verifyingLocationForClaim ||
            step == RewardClaimStep.claiming);
    final riddleResolvedAsNull =
        coupon.requiresRiddle &&
        riddleQuestion == null &&
        step == RewardClaimStep.riddleReady;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NaturalCard(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ExcludeSemantics(
                child: Icon(
                  Icons.my_location_outlined,
                  color: ViexPalette.blueDeep,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  !place.hasConfirmedLocation
                      ? 'Este establecimiento no cuenta con una ubicación confirmada para validar recompensas.'
                      : 'Debes encontrarte a menos de 100 m del establecimiento con ubicación precisa (máximo 50 m de incertidumbre).',
                ),
              ),
            ],
          ),
        ),
        if (busyLabel != null) ...[
          const SizedBox(height: 14),
          const LinearProgressIndicator(),
          const SizedBox(height: 8),
          Semantics(liveRegion: true, child: Text(busyLabel)),
        ],
        if (rewards.claimCouponId == coupon.id &&
            rewards.claimError != null) ...[
          const SizedBox(height: 14),
          Semantics(
            liveRegion: true,
            child: NaturalCard(
              color: ViexPalette.ivory,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    rewards.claimError!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                  if (rewards.claimCanOpenSettings) ...[
                    const SizedBox(height: 6),
                    TextButton(
                      onPressed: busy ? null : rewards.openLocationSettings,
                      child: const Text('Abrir ajustes'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        if (showRiddleForm) ...[
          NaturalCard(
            color: ViexPalette.sky,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Acertijo del comercio', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                Text(riddleQuestion, style: theme.textTheme.bodyLarge),
              ],
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _answerController,
            enabled: !busy,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) {
              if (!busy) {
                unawaited(
                  rewards.claimCoupon(
                    place: place,
                    coupon: coupon,
                    answer: _answerController.text,
                  ),
                );
              }
            },
            decoration: const InputDecoration(
              labelText: 'Tu respuesta',
              hintText: 'Escribe la respuesta del acertijo',
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Tu ubicación se verificará nuevamente al enviar la respuesta.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: ViexPalette.muted,
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: busy
                ? null
                : () {
                    FocusScope.of(context).unfocus();
                    unawaited(
                      rewards.claimCoupon(
                        place: place,
                        coupon: coupon,
                        answer: _answerController.text,
                      ),
                    );
                  },
            icon: const Icon(Icons.redeem_outlined),
            label: const Text('Enviar respuesta y obtener cupón'),
          ),
        ] else if (coupon.requiresRiddle && !riddleResolvedAsNull) ...[
          FilledButton.icon(
            onPressed: busy
                ? null
                : () => rewards.unlockRiddle(place: place, coupon: coupon),
            icon: const Icon(Icons.quiz_outlined),
            label: const Text('Verificar ubicación y ver acertijo'),
          ),
        ] else ...[
          FilledButton.icon(
            onPressed: busy
                ? null
                : () => rewards.claimCoupon(place: place, coupon: coupon),
            icon: const Icon(Icons.redeem_outlined),
            label: const Text('Obtener cupón'),
          ),
        ],
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Text(label, style: Theme.of(context).textTheme.labelMedium),
    ),
  );
}
