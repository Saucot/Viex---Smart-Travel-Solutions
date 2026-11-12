import 'dart:async';

import 'package:mobile_scanner/mobile_scanner.dart';

/// Conserva callbacks cancelados para reproducir entregas tardías del plugin.
class CaptureStream extends Stream<BarcodeCapture> {
  final events = StreamController<BarcodeCapture>.broadcast(sync: true);
  final callbacks = <void Function(BarcodeCapture)>[];

  @override
  StreamSubscription<BarcodeCapture> listen(
    void Function(BarcodeCapture)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    if (onData != null) callbacks.add(onData);
    return events.stream.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }
}

/// Doble de las APIs públicas 7.5.0; nunca invoca la cámara nativa.
class FakeScanner extends MobileScannerController {
  FakeScanner({super.autoStart = false, super.returnImage = false});
  final captures = CaptureStream();
  int starts = 0;
  int stops = 0;
  int disposals = 0;
  int activeStarts = 0;
  int maximumStarts = 0;
  bool closed = false;
  Completer<void>? startGate;
  Completer<void>? stopGate;
  Object? startFailure;
  Object? stopFailure;
  MobileScannerErrorCode? startStateError;
  void Function()? afterStop;

  @override
  Stream<BarcodeCapture> get barcodes => captures;

  @override
  Future<void> start({
    CameraFacing? cameraDirection,
    CameraLensType? cameraLensType,
  }) async {
    starts++;
    activeStarts++;
    if (activeStarts > maximumStarts) maximumStarts = activeStarts;
    try {
      await startGate?.future;
      if (closed) return;
      if (startFailure != null) throw startFailure!;
      value = value.copyWith(
        isInitialized: true,
        isRunning: startStateError == null,
        error: startStateError == null
            ? null
            : MobileScannerException(errorCode: startStateError!),
      );
    } finally {
      activeStarts--;
    }
  }

  @override
  Future<void> stop() async {
    stops++;
    await stopGate?.future;
    if (closed) return;
    if (stopFailure != null) throw stopFailure!;
    value = value.copyWith(isRunning: false);
    afterStop?.call();
  }

  void emit(BarcodeCapture capture) => captures.events.add(capture);
  void late(int index, BarcodeCapture capture) =>
      captures.callbacks[index](capture);

  // El super libera recursos nativos: este doble no posee ninguno.
  @override
  // ignore: must_call_super
  Future<void> dispose() async {
    if (closed) return;
    closed = true;
    disposals++;
    await captures.events.close();
    // No llamar super.dispose: liberaría una cámara nativa inexistente.
  }
}

BarcodeCapture qr(String? text) => BarcodeCapture(
  barcodes: [Barcode(format: BarcodeFormat.qrCode, rawValue: text)],
);
