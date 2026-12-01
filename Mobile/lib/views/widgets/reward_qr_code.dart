import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/commercial_reward.dart';
import 'viex_ui.dart';

typedef _QrVersionSpec = ({
  int version,
  int totalDataCodewords,
  int blocks,
  int dataPerBlock,
  int ecPerBlock,
});

/// Generador QR ISO/IEC 18004 en Dart puro para modo Byte y corrección M.
/// Soporta versiones 1 a 6 (hasta 106 bytes UTF-8; un UUID usa versión 3).
class QrCodeMatrix {
  QrCodeMatrix._({
    required this.version,
    required this.size,
    required this.mask,
    required this._modules,
  });

  final int version;
  final int size;
  final int mask;
  final List<bool> _modules;

  bool moduleAt(int row, int col) => _modules[row * size + col];

  static const List<_QrVersionSpec> _versionsM = [
    (
      version: 1,
      totalDataCodewords: 16,
      blocks: 1,
      dataPerBlock: 16,
      ecPerBlock: 10,
    ),
    (
      version: 2,
      totalDataCodewords: 28,
      blocks: 1,
      dataPerBlock: 28,
      ecPerBlock: 16,
    ),
    (
      version: 3,
      totalDataCodewords: 44,
      blocks: 1,
      dataPerBlock: 44,
      ecPerBlock: 26,
    ),
    (
      version: 4,
      totalDataCodewords: 64,
      blocks: 2,
      dataPerBlock: 32,
      ecPerBlock: 18,
    ),
    (
      version: 5,
      totalDataCodewords: 86,
      blocks: 2,
      dataPerBlock: 43,
      ecPerBlock: 24,
    ),
    (
      version: 6,
      totalDataCodewords: 108,
      blocks: 4,
      dataPerBlock: 27,
      ecPerBlock: 16,
    ),
  ];

  static QrCodeMatrix encode(String text) {
    final bytes = utf8.encode(text);
    if (bytes.isEmpty) {
      throw ArgumentError('El contenido del QR no puede estar vacío.');
    }
    _QrVersionSpec? spec;
    for (final candidate in _versionsM) {
      // Modo Byte (4 bits) + longitud (8 bits) + terminador (hasta 4 bits).
      if (bytes.length * 8 + 12 <= candidate.totalDataCodewords * 8) {
        spec = candidate;
        break;
      }
    }
    if (spec == null) {
      throw ArgumentError(
        'El texto excede la capacidad máxima de 106 bytes del QR.',
      );
    }

    final dataCodewords = _buildDataCodewords(bytes, spec.totalDataCodewords);
    final interleaved = _buildFinalCodewords(dataCodewords, spec);
    final size = spec.version * 4 + 17;

    List<bool>? bestModules;
    var bestMask = 0;
    var bestPenalty = 1 << 30;

    for (var mask = 0; mask < 8; mask++) {
      final isFunction = List<bool>.filled(size * size, false);
      final modules = List<bool>.filled(size * size, false);
      _placeFunctionPatterns(spec.version, size, modules, isFunction);
      _placeCodewords(size, modules, isFunction, interleaved);
      _applyMask(size, modules, isFunction, mask);
      _placeFormatInfo(size, modules, mask);

      final penalty = _evaluatePenalty(size, modules);
      if (penalty < bestPenalty) {
        bestPenalty = penalty;
        bestMask = mask;
        bestModules = modules;
      }
    }

    return QrCodeMatrix._(
      version: spec.version,
      size: size,
      mask: bestMask,
      modules: List<bool>.unmodifiable(bestModules!),
    );
  }

  static Uint8List _buildDataCodewords(List<int> bytes, int capacity) {
    final bits = <int>[];
    void appendBits(int value, int count) {
      for (var i = count - 1; i >= 0; i--) {
        bits.add((value >> i) & 1);
      }
    }

    appendBits(0x4, 4); // Modo Byte.
    appendBits(bytes.length, 8);
    for (final b in bytes) {
      appendBits(b, 8);
    }

    final totalBits = capacity * 8;
    final terminator = (totalBits - bits.length).clamp(0, 4);
    appendBits(0, terminator);
    while (bits.length % 8 != 0) {
      bits.add(0);
    }

    final out = Uint8List(capacity);
    var offset = 0;
    for (var i = 0; i < bits.length; i += 8) {
      var value = 0;
      for (var j = 0; j < 8; j++) {
        value = (value << 1) | bits[i + j];
      }
      out[offset++] = value;
    }

    const pads = [0xEC, 0x11];
    var padIndex = 0;
    while (offset < capacity) {
      out[offset++] = pads[padIndex % 2];
      padIndex++;
    }
    return out;
  }

  static Uint8List _buildFinalCodewords(
    Uint8List data,
    _QrVersionSpec spec,
  ) {
    final dataBlocks = <Uint8List>[];
    final ecBlocks = <Uint8List>[];
    final generator = _reedSolomonGenerator(spec.ecPerBlock);

    for (var b = 0; b < spec.blocks; b++) {
      final start = b * spec.dataPerBlock;
      final block = Uint8List.sublistView(data, start, start + spec.dataPerBlock);
      dataBlocks.add(block);
      ecBlocks.add(_reedSolomonRemainder(block, generator));
    }

    final out = Uint8List(
      spec.blocks * (spec.dataPerBlock + spec.ecPerBlock),
    );
    var index = 0;
    for (var i = 0; i < spec.dataPerBlock; i++) {
      for (final block in dataBlocks) {
        out[index++] = block[i];
      }
    }
    for (var i = 0; i < spec.ecPerBlock; i++) {
      for (final block in ecBlocks) {
        out[index++] = block[i];
      }
    }
    return out;
  }

  static Uint8List _reedSolomonGenerator(int degree) {
    var result = Uint8List(degree);
    result[degree - 1] = 1;
    var root = 1;
    for (var i = 0; i < degree; i++) {
      for (var j = 0; j < degree; j++) {
        result[j] = _gfMultiply(result[j], root);
        if (j + 1 < degree) {
          result[j] ^= result[j + 1];
        }
      }
      root = _gfMultiply(root, 0x02);
    }
    return result;
  }

  static Uint8List _reedSolomonRemainder(Uint8List data, Uint8List generator) {
    final result = Uint8List(generator.length);
    for (final b in data) {
      final factor = b ^ result[0];
      for (var i = 0; i < result.length - 1; i++) {
        result[i] = result[i + 1];
      }
      result[result.length - 1] = 0;
      for (var i = 0; i < generator.length; i++) {
        result[i] ^= _gfMultiply(generator[i], factor);
      }
    }
    return result;
  }

  static int _gfMultiply(int x, int y) {
    var z = 0;
    for (var i = 7; i >= 0; i--) {
      z = (z << 1) ^ ((z >> 7) * 0x11D);
      z ^= ((y >> i) & 1) * x;
    }
    return z;
  }

  static void _placeFunctionPatterns(
    int version,
    int size,
    List<bool> modules,
    List<bool> isFunction,
  ) {
    void setFn(int r, int c, bool dark) {
      if (r < 0 || r >= size || c < 0 || c >= size) return;
      final idx = r * size + c;
      modules[idx] = dark;
      isFunction[idx] = true;
    }

    void drawFinder(int top, int left) {
      for (var dy = -1; dy <= 7; dy++) {
        for (var dx = -1; dx <= 7; dx++) {
          final dark =
              dy >= 0 &&
              dy <= 6 &&
              dx >= 0 &&
              dx <= 6 &&
              (dy == 0 ||
                  dy == 6 ||
                  dx == 0 ||
                  dx == 6 ||
                  (dy >= 2 && dy <= 4 && dx >= 2 && dx <= 4));
          setFn(top + dy, left + dx, dark);
        }
      }
    }

    drawFinder(0, 0);
    drawFinder(0, size - 7);
    drawFinder(size - 7, 0);

    // Patrón de alineación (V2..V6 tienen un único patrón en (size - 7, size - 7)).
    if (version >= 2) {
      final center = size - 7;
      for (var dy = -2; dy <= 2; dy++) {
        for (var dx = -2; dx <= 2; dx++) {
          final dist = dy.abs() > dx.abs() ? dy.abs() : dx.abs();
          setFn(center + dy, center + dx, dist != 1);
        }
      }
    }

    // Patrones de sincronización.
    for (var i = 8; i < size - 8; i++) {
      setFn(6, i, i.isEven);
      setFn(i, 6, i.isEven);
    }

    // Módulo oscuro fijo.
    setFn(4 * version + 9, 8, true);

    // Reserva área de formato (se rellena después de la máscara).
    for (var i = 0; i <= 8; i++) {
      if (i != 6) {
        setFn(8, i, false);
        setFn(i, 8, false);
      }
    }
    for (var i = 0; i < 8; i++) {
      setFn(8, size - 1 - i, false);
      if (i < 7) setFn(size - 1 - i, 8, false);
    }
  }

  static void _placeCodewords(
    int size,
    List<bool> modules,
    List<bool> isFunction,
    Uint8List codewords,
  ) {
    var bitIndex = 0;
    final totalBits = codewords.length * 8;
    for (var right = size - 1; right >= 1; right -= 2) {
      if (right == 6) right = 5;
      for (var vert = 0; vert < size; vert++) {
        final upward = ((right + 1) & 2) == 0;
        final row = upward ? size - 1 - vert : vert;
        for (var j = 0; j < 2; j++) {
          final col = right - j;
          final idx = row * size + col;
          if (isFunction[idx]) continue;
          var dark = false;
          if (bitIndex < totalBits) {
            final byte = codewords[bitIndex >> 3];
            dark = ((byte >> (7 - (bitIndex & 7))) & 1) == 1;
            bitIndex++;
          }
          modules[idx] = dark;
        }
      }
    }
  }

  static void _applyMask(
    int size,
    List<bool> modules,
    List<bool> isFunction,
    int mask,
  ) {
    for (var r = 0; r < size; r++) {
      for (var c = 0; c < size; c++) {
        final idx = r * size + c;
        if (isFunction[idx]) continue;
        final invert = switch (mask) {
          0 => (r + c) % 2 == 0,
          1 => r % 2 == 0,
          2 => c % 3 == 0,
          3 => (r + c) % 3 == 0,
          4 => ((r ~/ 2) + (c ~/ 3)) % 2 == 0,
          5 => ((r * c) % 2) + ((r * c) % 3) == 0,
          6 => (((r * c) % 2) + ((r * c) % 3)) % 2 == 0,
          7 => (((r + c) % 2) + ((r * c) % 3)) % 2 == 0,
          _ => false,
        };
        if (invert) modules[idx] = !modules[idx];
      }
    }
  }

  static void _placeFormatInfo(int size, List<bool> modules, int mask) {
    // Nivel M corresponde a los bits `00`.
    final data = mask & 0x07;
    var rem = data;
    for (var i = 0; i < 10; i++) {
      rem = (rem << 1) ^ (((rem >> 9) & 1) * 0x537);
    }
    final bits = ((data << 10) | rem) ^ 0x5412;

    for (var i = 0; i <= 5; i++) {
      modules[i * size + 8] = ((bits >> i) & 1) == 1;
    }
    modules[7 * size + 8] = ((bits >> 6) & 1) == 1;
    modules[8 * size + 8] = ((bits >> 7) & 1) == 1;
    modules[8 * size + 7] = ((bits >> 8) & 1) == 1;
    for (var i = 9; i < 15; i++) {
      modules[8 * size + (14 - i)] = ((bits >> i) & 1) == 1;
    }

    for (var i = 0; i < 8; i++) {
      modules[8 * size + (size - 1 - i)] = ((bits >> i) & 1) == 1;
    }
    for (var i = 8; i < 15; i++) {
      modules[(size - 15 + i) * size + 8] = ((bits >> i) & 1) == 1;
    }
  }

  static int _evaluatePenalty(int size, List<bool> modules) {
    var penalty = 0;

    // Regla 1: corridas horizontales y verticales de >= 5 módulos iguales.
    for (var r = 0; r < size; r++) {
      var runColor = false;
      var runLen = 0;
      for (var c = 0; c < size; c++) {
        final color = modules[r * size + c];
        if (color == runColor) {
          runLen++;
          if (runLen == 5) {
            penalty += 3;
          } else if (runLen > 5) {
            penalty += 1;
          }
        } else {
          runColor = color;
          runLen = 1;
        }
      }
    }
    for (var c = 0; c < size; c++) {
      var runColor = false;
      var runLen = 0;
      for (var r = 0; r < size; r++) {
        final color = modules[r * size + c];
        if (color == runColor) {
          runLen++;
          if (runLen == 5) {
            penalty += 3;
          } else if (runLen > 5) {
            penalty += 1;
          }
        } else {
          runColor = color;
          runLen = 1;
        }
      }
    }

    // Regla 2: bloques 2x2 del mismo color.
    for (var r = 0; r < size - 1; r++) {
      for (var c = 0; c < size - 1; c++) {
        final color = modules[r * size + c];
        if (color == modules[r * size + c + 1] &&
            color == modules[(r + 1) * size + c] &&
            color == modules[(r + 1) * size + c + 1]) {
          penalty += 3;
        }
      }
    }

    // Regla 3: patrones tipo buscador 1:1:3:1:1 con 4 blancos antes o después.
    int countFinderPatterns(bool Function(int) at) {
      var count = 0;
      var history = 0;
      for (var i = 0; i < size; i++) {
        history = ((history << 1) | (at(i) ? 1 : 0)) & 0x7FF;
        if (i >= 10 && (history == 0x5D0 || history == 0x05D)) {
          count++;
        }
      }
      return count * 40;
    }

    for (var r = 0; r < size; r++) {
      penalty += countFinderPatterns((c) => modules[r * size + c]);
    }
    for (var c = 0; c < size; c++) {
      penalty += countFinderPatterns((r) => modules[r * size + c]);
    }

    // Regla 4: proporción de módulos oscuros respecto a 50%.
    var darkCount = 0;
    for (final m in modules) {
      if (m) darkCount++;
    }
    final total = size * size;
    final k = ((darkCount * 20 - total * 10).abs()) ~/ total;
    penalty += k * 10;

    return penalty;
  }
}

class RewardQrCodeWidget extends StatelessWidget {
  const RewardQrCodeWidget({
    super.key,
    required this.data,
    this.size = 200,
    this.semanticLabel = 'Código QR individual de canje',
  });

  final String data;
  final double size;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final matrix = QrCodeMatrix.encode(data);
    return Semantics(
      label: semanticLabel,
      child: Container(
        width: size,
        height: size,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: ViexPalette.lightGrey),
        ),
        child: CustomPaint(
          painter: _QrPainter(matrix),
          size: Size.square(size - 16),
        ),
      ),
    );
  }
}

class _QrPainter extends CustomPainter {
  const _QrPainter(this.matrix);

  final QrCodeMatrix matrix;

  @override
  void paint(Canvas canvas, Size size) {
    const quietZone = 4;
    final totalModules = matrix.size + quietZone * 2;
    final side = size.shortestSide;
    final moduleSize = side / totalModules;
    final offsetX = (size.width - side) / 2;
    final offsetY = (size.height - side) / 2;

    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = Colors.white,
    );

    final darkPaint = Paint()..color = Colors.black;
    for (var r = 0; r < matrix.size; r++) {
      for (var c = 0; c < matrix.size; c++) {
        if (!matrix.moduleAt(r, c)) continue;
        final left = offsetX + (c + quietZone) * moduleSize;
        final top = offsetY + (r + quietZone) * moduleSize;
        canvas.drawRect(
          Rect.fromLTWH(left, top, moduleSize + 0.25, moduleSize + 0.25),
          darkPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrPainter oldDelegate) =>
      oldDelegate.matrix != matrix;
}

Future<void> showRewardQrSheet(
  BuildContext context, {
  required String tokenCanje,
  required String title,
  String? commerceName,
  DateTime? expiresAt,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => _RewardQrSheetContent(
      tokenCanje: tokenCanje,
      title: title,
      commerceName: commerceName,
      expiresAt: expiresAt,
    ),
  );
}

class _RewardQrSheetContent extends StatefulWidget {
  const _RewardQrSheetContent({
    required this.tokenCanje,
    required this.title,
    this.commerceName,
    this.expiresAt,
  });

  final String tokenCanje;
  final String title;
  final String? commerceName;
  final DateTime? expiresAt;

  @override
  State<_RewardQrSheetContent> createState() => _RewardQrSheetContentState();
}

class _RewardQrSheetContentState extends State<_RewardQrSheetContent> {
  bool _copied = false;

  Future<void> _copyToken() async {
    try {
      await Clipboard.setData(ClipboardData(text: widget.tokenCanje));
      if (!mounted) return;
      setState(() => _copied = true);
    } on PlatformException {
      // Sin acción si el portapapeles no está disponible.
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final localizations = MaterialLocalizations.of(context);
    final expiresAt = widget.expiresAt;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Tu código QR de canje',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Cerrar',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(widget.title, style: theme.textTheme.titleMedium),
            if (widget.commerceName case final name?)
              Text(
                name,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: ViexPalette.muted,
                ),
              ),
            if (expiresAt != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Vence el ${localizations.formatMediumDate(expiresAt.toLocal())}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: ViexPalette.muted,
                  ),
                ),
              ),
            const SizedBox(height: 16),
            Center(
              child: RewardQrCodeWidget(
                data: widget.tokenCanje,
                size: 216,
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Presenta este código QR individual al comercio para registrar tu canje.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            DecoratedBox(
              decoration: BoxDecoration(
                color: ViexPalette.ivory,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: ViexPalette.lightGrey),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: SelectableText(
                  widget.tokenCanje,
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
              onPressed: _copyToken,
              icon: Icon(_copied ? Icons.check : Icons.copy_outlined),
              label: Text(_copied ? 'Código copiado' : 'Copiar código'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Formatea un estado de cupón de usuario en etiqueta legible para UI.
String userCouponStatusLabel(UserCouponStatus status) => switch (status) {
  UserCouponStatus.available => 'Obtenido · Disponible',
  UserCouponStatus.redeemed => 'Canjeado',
  UserCouponStatus.expired => 'Vencido',
};
