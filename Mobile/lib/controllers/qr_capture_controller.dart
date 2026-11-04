import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'auth_controller.dart';

enum QrCaptureStatus {
  signedOut,
  idle,
  starting,
  scanning,
  stopping,
  captured,
  error,
}

/// Coordina la cámara, no interpreta el texto ni valida cupones por HTTP.
/// El futuro host adjunta [camera] a MobileScanner con useAppLifecycleState=false,
/// llama start solo cuando está visible y stop al salir, cubrirse o pausarse.
class QrCaptureController extends ChangeNotifier {
  QrCaptureController({
    required AuthController authController,
    MobileScannerController? scannerController,
  }) : _auth = authController,
       camera =
           scannerController ??
           MobileScannerController(
             autoStart: false,
             formats: const [BarcodeFormat.qrCode],
           ) {
    if (camera.autoStart || camera.returnImage) {
      throw ArgumentError(
        'Se requiere cámara sin arranque automático ni imágenes.',
      );
    }
    camera.addListener(_onCameraChanged);
    _auth.addListener(_onAuthChanged);
    _onAuthChanged();
  }

  final AuthController _auth;

  /// Se transfiere la propiedad de la cámara a este coordinador; Auth es ajeno.
  final MobileScannerController camera;
  StreamSubscription<BarcodeCapture>? _subscription;
  Future<void> _operations = Future.value();
  Future<void> _release = Future.value();
  QrCaptureStatus _status = QrCaptureStatus.signedOut;
  String? _text;
  MobileScannerErrorCode? _errorCode;
  String? _authId;
  String? _profileId;
  int _generation = 0;
  int _notificationDepth = 0;
  bool _disposed = false;

  QrCaptureStatus get status => _status;

  /// Texto exacto, solo en memoria. No es necesariamente codigo_qr del Backend.
  String? get capturedText => _text;
  MobileScannerErrorCode? get errorCode => _errorCode;
  bool get canStart =>
      !_disposed &&
      _sessionReady &&
      _status != QrCaptureStatus.starting &&
      _status != QrCaptureStatus.scanning &&
      _status != QrCaptureStatus.stopping;

  bool get _sessionReady =>
      _auth.status == AuthStatus.authenticated &&
      _authId != null &&
      _profileId != null &&
      _auth.user?.id == _authId &&
      _auth.profile?.id == _profileId &&
      _auth.profile?.authId == _authId;
  bool _sameGeneration(int generation) =>
      !_disposed && generation == _generation;
  bool _current(int generation) => _sameGeneration(generation) && _sessionReady;

  /// Espera operaciones solicitadas y su limpieza; no arranca la cámara.
  Future<void> get settled async {
    while (true) {
      final pending = _operations;
      await pending;
      await _release;
      if (identical(pending, _operations)) return;
    }
  }

  Future<void> _enqueue(Future<void> Function() action) {
    _operations = _operations.then((_) => action()).catchError((Object _) {
      // Cada operación informa su error seguro; no propagar datos del plugin.
    });
    return _operations;
  }

  Future<void> _stopNative() async {
    final subscription = _subscription;
    _subscription = null;
    await subscription?.cancel();
    if (!_disposed) await camera.stop();
  }

  void _queueStop(int generation) {
    _enqueue(() async {
      try {
        await _stopNative();
      } catch (_) {
        if (_sameGeneration(generation)) {
          _text = null;
          _errorCode = MobileScannerErrorCode.genericError;
          _status = QrCaptureStatus.error;
          notifyListeners();
        }
      }
    });
  }

  void _onAuthChanged() {
    if (_disposed) return;
    final user = _auth.user;
    final profile = _auth.profile;
    final ready =
        _auth.status == AuthStatus.authenticated &&
        user != null &&
        profile != null &&
        profile.authId == user.id;
    final nextAuth = ready ? user.id : null;
    final nextProfile = ready ? profile.id : null;
    if (ready && nextAuth == _authId && nextProfile == _profileId) return;
    final wasActive =
        _status == QrCaptureStatus.starting ||
        _status == QrCaptureStatus.scanning ||
        _status == QrCaptureStatus.stopping;
    final generation = ++_generation;
    _authId = nextAuth;
    _profileId = nextProfile;
    _text = null;
    _errorCode = null;
    _status = ready ? QrCaptureStatus.idle : QrCaptureStatus.signedOut;
    if (wasActive) _queueStop(generation);
    notifyListeners();
  }

  Future<void> start() => _beginStart(restart: false);

  /// Rearma explícitamente la captura, incluso si el texto vuelve a ser el mismo.
  Future<void> restart() => _beginStart(restart: true);

  Future<void> _beginStart({required bool restart}) {
    if (_disposed || !_sessionReady || (!restart && !canStart)) return settled;
    final generation = ++_generation;
    _text = null;
    _errorCode = null;
    _status = QrCaptureStatus.starting;
    final pending = _enqueue(() async {
      if (!_current(generation)) return;
      try {
        await _stopNative();
        if (!_current(generation)) return;
        _subscription = camera.barcodes.listen(
          (capture) => _onCapture(capture, generation),
          onError: (Object _, StackTrace _) =>
              _fail(generation, MobileScannerErrorCode.genericError),
        );
        await camera.start();
        if (!_current(generation)) {
          await _stopNative();
          return;
        }
        // start puede resolver normalmente dejando un error en value.
        final error = camera.value.error;
        if (error != null || !camera.value.isRunning) {
          _fail(
            generation,
            error?.errorCode ?? MobileScannerErrorCode.genericError,
          );
          return;
        }
        _status = QrCaptureStatus.scanning;
        notifyListeners();
      } on MobileScannerException catch (error) {
        _fail(generation, error.errorCode);
      } catch (_) {
        _fail(generation, MobileScannerErrorCode.genericError);
      }
    });
    // Los listeners pueden cancelar antes de que la operación encolada arranque.
    notifyListeners();
    return pending;
  }

  void _fail(int generation, MobileScannerErrorCode code) {
    if (!_current(generation)) return;
    final next = ++_generation;
    _text = null;
    _errorCode = code;
    _status = QrCaptureStatus.error;
    _queueStop(next);
    notifyListeners();
  }

  void _onCameraChanged() {
    if (_disposed || _status != QrCaptureStatus.scanning) return;
    final value = camera.value;
    if (value.error != null || !value.isRunning) {
      _fail(
        _generation,
        value.error?.errorCode ?? MobileScannerErrorCode.genericError,
      );
    }
  }

  void _onCapture(BarcodeCapture capture, int generation) {
    if (!_current(generation) || _status != QrCaptureStatus.scanning) return;
    final texts = <String>{};
    for (final barcode in capture.barcodes) {
      final text = barcode.rawValue;
      if (barcode.format == BarcodeFormat.qrCode &&
          text != null &&
          text.trim().isNotEmpty) {
        texts.add(text);
      }
    }
    // No elegir arbitrariamente entre varios QR diferentes del mismo fotograma.
    if (texts.length != 1) return;
    final text = texts.single;
    _status = QrCaptureStatus.stopping;
    _enqueue(() async {
      try {
        await _stopNative();
        // La limpieza puede disparar logout, cierre o un nuevo escaneo.
        if (!_current(generation)) return;
        _text = text;
        _status = QrCaptureStatus.captured;
        notifyListeners();
      } catch (_) {
        _fail(generation, MobileScannerErrorCode.genericError);
      }
    });
    // Bloqueo síncrono de duplicados, antes del primer await de limpieza.
    notifyListeners();
  }

  Future<void> stop() {
    if (_disposed) return settled;
    final generation = ++_generation;
    _text = null;
    _errorCode = null;
    _status = _sessionReady ? QrCaptureStatus.idle : QrCaptureStatus.signedOut;
    _queueStop(generation);
    notifyListeners();
    return settled;
  }

  @override
  void notifyListeners() {
    if (_disposed) return;
    _notificationDepth++;
    try {
      super.notifyListeners();
    } finally {
      _notificationDepth--;
      if (_disposed && _notificationDepth == 0) super.dispose();
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    ++_generation;
    _auth.removeListener(_onAuthChanged);
    camera.removeListener(_onCameraChanged);
    _text = null;
    _errorCode = null;
    _status = QrCaptureStatus.idle;
    final subscription = _subscription;
    _subscription = null;
    // El SDK sabe liberar un inicio pendiente; no esperar a la cola para disponer.
    _release = Future.wait<void>([
      Future.sync(camera.dispose),
      if (subscription != null) Future.sync(subscription.cancel),
    ]).then<void>((_) {}).catchError((Object _) {});
    if (_notificationDepth == 0) super.dispose();
  }
}
