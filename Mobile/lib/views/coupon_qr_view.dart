import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../controllers/auth_controller.dart';
import '../controllers/coupon_qr_controller.dart';
import '../controllers/qr_capture_controller.dart';
import '../models/coupon_validation.dart';
import '../services/coupon_qr_service.dart';
import 'widgets/viex_ui.dart';

final couponQrRouteObserver = RouteObserver<ModalRoute<dynamic>>();

/// Figma 188:9892, 188:10335, 188:10364 y 188:10394.
class CouponQrView extends StatefulWidget {
  const CouponQrView({
    super.key,
    required this.authController,
    required this.couponService,
    this.scannerController,
    this.previewBuilder,
    this.onExit,
  });

  final AuthController authController;
  final CouponQrService couponService;
  final MobileScannerController? scannerController;
  final Widget Function(BuildContext, MobileScannerController)? previewBuilder;
  final VoidCallback? onExit;

  @override
  State<CouponQrView> createState() => _CouponQrViewState();
}

class _CouponQrViewState extends State<CouponQrView>
    with WidgetsBindingObserver, RouteAware, SingleTickerProviderStateMixin {
  static const _navy = Color(0xFF07121E);
  static const _blue = ViexPalette.blue;
  static const _ink = ViexPalette.ink;
  static const _secondary = ViexPalette.muted;
  static const _hint = ViexPalette.muted;
  static const _disabled = Color(0xFFE5E7EB);
  static const _grid = DecorationImage(
    image: AssetImage('assets/figma/qr_dot.png'),
    repeat: ImageRepeat.repeat,
    alignment: Alignment.topLeft,
    scale: 3,
  );

  late final _coupon = CouponQrController(
    authController: widget.authController,
    couponService: widget.couponService,
  );
  late final _capture = QrCaptureController(
    authController: widget.authController,
    scannerController: widget.scannerController,
  );
  late final _progress = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  final _text = TextEditingController();
  ModalRoute<dynamic>? _route;
  bool _manual = false;
  bool _foreground = true;
  bool _routeVisible = true;
  bool _leaving = false;
  bool _startScheduled = false;
  late bool _previewMounted = _editing;
  int _inputVersion = 0;
  String? _submittedCode;

  bool get _visible =>
      mounted &&
      !_leaving &&
      _foreground &&
      _routeVisible &&
      (_route?.isCurrent ?? true);
  bool get _editing => _coupon.status == CouponQrStatus.initial;
  bool get _shouldScan =>
      _visible && !_manual && _editing && _coupon.canValidate;

  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    _coupon.addListener(_onCouponChanged);
    _capture.addListener(_onCaptureChanged);
    _scheduleCamera();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route == _route) return;
    couponQrRouteObserver.unsubscribe(this);
    _route = route;
    if (route != null) couponQrRouteObserver.subscribe(this, route);
  }

  void _refresh() {
    if (!mounted || _leaving) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_leaving) setState(() {});
      });
    } else {
      setState(() {});
    }
  }

  void _scheduleCamera({bool retry = false}) {
    if (!_shouldScan || _startScheduled) return;
    if (_capture.status != QrCaptureStatus.idle &&
        !(retry && _capture.status == QrCaptureStatus.error)) {
      return;
    }
    _startScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startScheduled = false;
      if (_shouldScan &&
          (_capture.status == QrCaptureStatus.idle ||
              (retry && _capture.status == QrCaptureStatus.error))) {
        unawaited(_capture.start());
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _onCaptureChanged() {
    if (_leaving) return;
    if (_capture.status == QrCaptureStatus.captured) {
      final code = _capture.capturedText;
      if (_shouldScan && code != null) {
        _submit(code);
      } else {
        unawaited(_capture.stop());
      }
    }
    _refresh();
    _scheduleCamera();
  }

  void _onCouponChanged() {
    if (_leaving) return;
    final status = _coupon.status;
    if (status == CouponQrStatus.initial && !_manual) _previewMounted = true;
    if (status == CouponQrStatus.signedOut ||
        status == CouponQrStatus.profileMissing) {
      ++_inputVersion;
      _text.clear();
      _submittedCode = null;
    }
    if (status == CouponQrStatus.loading) {
      if (!_progress.isAnimating) _progress.repeat();
    } else {
      _progress.stop();
    }
    _refresh();
    _scheduleCamera();
  }

  void _submit(String code) {
    if (!_visible || !_editing || !_coupon.canValidate || code.trim().isEmpty) {
      return;
    }
    ++_inputVersion;
    _submittedCode = code.trim();
    FocusScope.of(context).unfocus();
    unawaited(_coupon.validate(code: code));
  }

  void _selectMode(bool manual) {
    if (!_visible || !_editing || _manual == manual) return;
    ++_inputVersion;
    setState(() => _manual = manual);
    if (manual) {
      unawaited(_capture.stop());
    } else {
      _previewMounted = true;
      FocusScope.of(context).unfocus();
      _scheduleCamera();
    }
  }

  Future<void> _paste() async {
    final version = ++_inputVersion;
    final ClipboardData? data;
    try {
      data = await Clipboard.getData(Clipboard.kTextPlain);
    } on PlatformException {
      return;
    }
    if (!_visible || !_manual || !_editing || version != _inputVersion) return;
    final value = data?.text;
    if (value == null) return;
    setState(
      () => _text.value = TextEditingValue(
        text: value,
        selection: TextSelection.collapsed(offset: value.length),
      ),
    );
  }

  void _newQuery() {
    if (!_visible || !_coupon.canValidate) return;
    ++_inputVersion;
    _text.clear();
    _submittedCode = null;
    unawaited(_capture.stop());
    _coupon.reset();
  }

  void _leave() {
    if (_leaving) return;
    _leaving = true;
    ++_inputVersion;
    unawaited(_capture.stop());
    _coupon.reset();
  }

  @override
  void didPushNext() {
    _routeVisible = false;
    ++_inputVersion;
    unawaited(_capture.stop());
  }

  @override
  void didPopNext() {
    _routeVisible = true;
    _scheduleCamera();
  }

  @override
  void didPop() => _leave();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) {
      _scheduleCamera();
      return;
    }
    ++_inputVersion;
    // El diálogo nativo puede provocar inactive mientras se solicita permiso.
    if (state == AppLifecycleState.inactive &&
        _capture.status == QrCaptureStatus.starting &&
        !_capture.camera.value.hasCameraPermission) {
      return;
    }
    if (_capture.status == QrCaptureStatus.starting ||
        _capture.status == QrCaptureStatus.scanning ||
        _capture.status == QrCaptureStatus.stopping) {
      unawaited(_capture.stop());
    }
  }

  @override
  void dispose() {
    _leaving = true;
    couponQrRouteObserver.unsubscribe(this);
    WidgetsBinding.instance.removeObserver(this);
    _capture.removeListener(_onCaptureChanged);
    _coupon.removeListener(_onCouponChanged);
    _capture.dispose();
    _coupon.dispose();
    _text.dispose();
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final camera = !_manual && _editing;
    final loading = _coupon.isLoading;
    final padding = MediaQuery.paddingOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: _navy,
        body: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: DecoratedBox(
                decoration: BoxDecoration(image: camera ? _grid : null),
                child: Column(
                  children: [
                    SizedBox(height: math.max(55, padding.top + 12)),
                    _header(camera),
                    if (_previewMounted)
                      Visibility(
                        visible: camera,
                        maintainState: true,
                        child: _preview(),
                      ),
                    if (loading)
                      const Padding(
                        padding: EdgeInsets.fromLTRB(24, 75, 24, 76),
                        child: Text(
                          'Consulta de código en curso',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white, fontSize: 18),
                        ),
                      )
                    else if (!camera)
                      const SizedBox(height: 47),
                  ],
                ),
              ),
            ),
            SliverFillRemaining(
              hasScrollBody: false,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(38)),
                ),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(30, 24, 30, 36 + padding.bottom),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _methods(),
                      if (loading)
                        _loading()
                      else if (_editing) ...[
                        if (_manual) _manualForm() else _cameraForm(),
                      ] else
                        _status(),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(bool camera) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(
      children: [
        IconButton(
          tooltip: 'Volver',
          onPressed: () {
            final navigator = Navigator.of(context);
            if (navigator.canPop()) {
              _leave();
              navigator.pop();
            } else if (widget.onExit != null) {
              _leave();
              widget.onExit!();
            }
          },
          icon: _asset('back', 24),
        ),
        const Expanded(
          child: Text(
            'Consultar cupón',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        if (camera)
          ListenableBuilder(
            listenable: _capture.camera,
            builder: (context, _) {
              final torch = _capture.camera.value.torchState;
              return IconButton(
                tooltip: torch == TorchState.on
                    ? 'Apagar linterna'
                    : 'Encender linterna',
                onPressed:
                    !_shouldScan ||
                        _capture.status != QrCaptureStatus.scanning ||
                        torch == TorchState.unavailable
                    ? null
                    : _toggleTorch,
                icon: _asset('torch', 24),
              );
            },
          )
        else
          const SizedBox(width: 48),
      ],
    ),
  );

  Future<void> _toggleTorch() async {
    try {
      await _capture.camera.toggleTorch();
    } on MobileScannerException {
      if (mounted && _visible) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo cambiar la linterna.')),
        );
      }
    }
  }

  Widget _preview() => LayoutBuilder(
    builder: (context, constraints) {
      final width = math.min(274.0, constraints.maxWidth * (274 / 430));
      return Column(
        children: [
          const SizedBox(height: 17),
          SizedBox.square(
            dimension: width,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                IgnorePointer(
                  child: OverflowBox(
                    maxWidth: width * (279 / 274),
                    maxHeight: width * (279 / 274),
                    child: _asset('frame', width * (279 / 274)),
                  ),
                ),
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        color: Color(0xFF182C43),
                        image: _grid,
                      ),
                      child:
                          widget.previewBuilder?.call(
                            context,
                            _capture.camera,
                          ) ??
                          MobileScanner(
                            controller: _capture.camera,
                            useAppLifecycleState: false,
                            placeholderBuilder: (_) => const SizedBox.expand(),
                            errorBuilder: (_, _) => const SizedBox.expand(),
                          ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 45, 24, 41),
            child: Text(
              'Apunta la cámara al código QR',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 21,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      );
    },
  );

  Widget _methods() => Center(
    child: Opacity(
      opacity: _editing ? 1 : 0.45,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 280),
        child: Row(
          children: [
            for (final manual in [false, true]) ...[
              if (manual) const SizedBox(width: 8),
              Expanded(
                child: Semantics(
                  selected: manual == _manual,
                  child: OutlinedButton(
                    onPressed: _editing ? () => _selectMode(manual) : null,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 8,
                      ),
                      backgroundColor: manual == _manual ? _blue : Colors.white,
                      disabledBackgroundColor: manual == _manual
                          ? _blue
                          : Colors.white,
                      foregroundColor: manual == _manual ? Colors.white : _blue,
                      disabledForegroundColor: manual == _manual
                          ? Colors.white
                          : _blue,
                      side: const BorderSide(color: _blue),
                      shape: const StadiumBorder(),
                      textStyle: const TextStyle(
                        fontFamily: 'Roboto',
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: Text(
                      manual ? 'Manual' : 'Cámara',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );

  Widget _cameraForm() {
    final error = _capture.status == QrCaptureStatus.error;
    final ready = _capture.status == QrCaptureStatus.scanning;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 56),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (ready) ...[_asset('status', 8), const SizedBox(width: 8)],
            Flexible(
              child: Text(
                error
                    ? (_capture.errorCode ==
                              MobileScannerErrorCode.permissionDenied
                          ? 'Permiso de cámara denegado'
                          : 'Cámara no disponible')
                    : ready
                    ? 'Cámara lista para escanear'
                    : 'Preparando cámara…',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: _secondary,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        _title('Escanea tu cupón'),
        const SizedBox(height: 20),
        _description(
          error
              ? 'Revisa el permiso de cámara o ingresa el código manualmente.'
              : 'Coloca el código QR dentro del marco. La lectura se realiza automáticamente.',
        ),
        const SizedBox(height: 20),
        _action(
          'Ingresar código manualmente',
          () => _selectMode(true),
          outlined: true,
        ),
        if (error)
          _link('Reintentar cámara', () => _scheduleCamera(retry: true)),
      ],
    );
  }

  Widget _manualForm() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(height: _text.text.trim().isEmpty ? 59 : 76),
      _title('Ingresa el código del cupón'),
      const SizedBox(height: 16),
      _description(
        'Escribe o pega el código que recibiste para consultar su estado.',
      ),
      const SizedBox(height: 28),
      const Text(
        'Código del cupón',
        style: TextStyle(
          color: _ink,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _text,
        textInputAction: TextInputAction.done,
        onChanged: (_) {
          ++_inputVersion;
          setState(() {});
        },
        onSubmitted: _submit,
        style: const TextStyle(color: _ink, fontSize: 18),
        cursorColor: _blue,
        decoration: InputDecoration(
          hintText: 'Escribe o pega tu código',
          hintStyle: const TextStyle(color: _hint, fontSize: 18),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 18,
          ),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(
              color: _text.text.trim().isEmpty
                  ? const Color(0xFFCBD1DA)
                  : _blue,
              width: _text.text.trim().isEmpty ? 1 : 2,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: _blue, width: 2),
          ),
          suffixIcon: _link('Pegar', _paste, fontSize: 16),
        ),
      ),
      const SizedBox(height: 12),
      const Text(
        'Copia el código tal como aparece en tu cupón.',
        style: TextStyle(color: _secondary, fontSize: 16, height: 1.4),
      ),
      const SizedBox(height: 28),
      _action(
        'Consultar cupón',
        _text.text.trim().isEmpty ? null : () => _submit(_text.text),
      ),
      const SizedBox(height: 12),
      _link('Volver a Cámara', () => _selectMode(false)),
    ],
  );

  Widget _loading() => Semantics(
    liveRegion: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 64),
        Center(
          child: RotationTransition(
            turns: _progress,
            child: _asset('progress', 80),
          ),
        ),
        const SizedBox(height: 24),
        _title('Validando cupón…'),
        const SizedBox(height: 24),
        _description(
          'Espera un momento mientras comprobamos el estado de tu cupón.',
        ),
        const SizedBox(height: 24),
        DecoratedBox(
          decoration: BoxDecoration(
            color: ViexPalette.ivory,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'CÓDIGO DEL CUPÓN',
                  style: TextStyle(
                    color: _hint,
                    fontSize: 14,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _submittedCode ?? '',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 20,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        _action('Validando…', null),
      ],
    ),
  );

  Widget _status() {
    final result = _coupon.result;
    final title = switch (result?.status) {
      CouponValidationStatus.valid => 'Cupón válido',
      CouponValidationStatus.invalid => 'Cupón inválido',
      CouponValidationStatus.expired => 'Cupón expirado',
      CouponValidationStatus.inactive => 'Cupón inactivo',
      CouponValidationStatus.alreadyUsed => 'Cupón ya utilizado',
      null =>
        _coupon.status == CouponQrStatus.error
            ? 'No se pudo consultar el cupón'
            : 'Consulta no disponible',
    };
    final details = switch (_coupon.status) {
      CouponQrStatus.signedOut => 'Inicia sesión para consultar un cupón.',
      CouponQrStatus.profileMissing =>
        'Necesitas un perfil para consultar un cupón.',
      _ => _coupon.message ?? result?.message,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 44),
        Semantics(liveRegion: true, child: _title(title)),
        if (result?.isValid == true) ...[
          if (result?.title case final String title) _description(title),
          if (result?.description case final String description)
            _description(description),
          if (result?.expiresAt case final DateTime expiration)
            _description(
              'Vence el ${MaterialLocalizations.of(context).formatMediumDate(expiration.toLocal())}',
            ),
        ],
        if (details != null) ...[
          const SizedBox(height: 16),
          _description(details),
        ],
        if (_coupon.canValidate) ...[
          const SizedBox(height: 28),
          _action('Nueva consulta', _newQuery),
          if (_coupon.canRetry)
            _link('Reintentar', () {
              if (_visible) unawaited(_coupon.retry());
            }),
        ],
      ],
    );
  }

  static Widget _asset(String name, double size) => Image.asset(
    'assets/figma/qr_$name.png',
    width: size,
    height: size,
    excludeFromSemantics: true,
  );

  static Widget _title(String text) => Text(
    text,
    textAlign: TextAlign.center,
    style: const TextStyle(
      color: _ink,
      fontSize: 30,
      fontWeight: FontWeight.bold,
      height: 1.2,
    ),
  );

  static Widget _description(String text) => Text(
    text,
    textAlign: TextAlign.center,
    style: const TextStyle(color: _secondary, fontSize: 18, height: 1.45),
  );

  static Widget _link(
    String text,
    VoidCallback onPressed, {
    double fontSize = 18,
  }) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      foregroundColor: _blue,
      minimumSize: const Size(0, 44),
      textStyle: TextStyle(
        fontFamily: 'Roboto',
        fontSize: fontSize,
        fontWeight: FontWeight.bold,
      ),
    ),
    child: Text(text, textAlign: TextAlign.center),
  );

  static Widget _action(
    String text,
    VoidCallback? onPressed, {
    bool outlined = false,
  }) => FilledButton(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      backgroundColor: outlined ? Colors.white : _blue,
      foregroundColor: outlined ? _blue : Colors.white,
      disabledBackgroundColor: _disabled,
      disabledForegroundColor: const Color(0xFF929BA9),
      minimumSize: const Size(0, 62),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      side: outlined ? const BorderSide(color: _blue) : BorderSide.none,
      textStyle: const TextStyle(
        fontFamily: 'Roboto',
        fontSize: 20,
        fontWeight: FontWeight.bold,
      ),
    ),
    child: Text(text, textAlign: TextAlign.center),
  );
}
