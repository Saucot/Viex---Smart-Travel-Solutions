import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:viex/models/commercial_place.dart';
import 'package:viex/models/commercial_reward.dart';
import 'package:viex/views/widgets/reward_qr_code.dart';

import '../fixtures/commercial_catalog_fixture.dart';
import '../fixtures/commercial_reward_fixture.dart';

void main() {
  group('CommercialCoupon', () {
    test('parsea cupón válido, ignora codigo_qr y evalúa vigencia UTC', () {
      final row = couponRow(
        1,
        comercio: 1,
        title: '  Descuento cultural  ',
        description: '  Aplica en entradas generales.  ',
        startsAt: DateTime.utc(2026, 12, 1, 10),
        expiresAt: DateTime.utc(2026, 12, 10, 23, 59),
        requiresRiddle: true,
        redemptionLimit: 25,
      )..['codigo_qr'] = 'VIEX-GENERAL-NO-USAR';

      final coupon = CommercialCoupon.fromRow(row)!;
      expect(coupon.id, couponId(1));
      expect(coupon.comercioId, commercialId(1));
      expect(coupon.title, 'Descuento cultural');
      expect(coupon.description, 'Aplica en entradas generales.');
      expect(coupon.requiresRiddle, isTrue);
      expect(coupon.redemptionLimit, 25);

      expect(coupon.isNotStartedAt(DateTime.utc(2026, 12, 1, 9, 59)), isTrue);
      expect(coupon.isActiveAt(DateTime.utc(2026, 12, 5, 12)), isTrue);
      expect(coupon.isExpiredAt(DateTime.utc(2026, 12, 10, 23, 59)), isTrue);
    });

    test('rechaza filas con campos inválidos o faltantes', () {
      expect(
        CommercialCoupon.fromRow(couponRow(1, comercio: 1)..['id'] = 'bad'),
        isNull,
      );
      expect(
        CommercialCoupon.fromRow(
          couponRow(1, comercio: 1)..['comercio_id'] = 'bad',
        ),
        isNull,
      );
      expect(
        CommercialCoupon.fromRow(couponRow(1, comercio: 1, title: '  ')),
        isNull,
      );
      expect(
        CommercialCoupon.fromRow(
          couponRow(1, comercio: 1)..['fecha_inicio'] = 'no-fecha',
        ),
        isNull,
      );
      expect(
        CommercialCoupon.fromRow(
          couponRow(1, comercio: 1)..['requiere_acertijo'] = 'si',
        ),
        isNull,
      );
      expect(
        CommercialCoupon.fromRow(
          couponRow(1, comercio: 1, redemptionLimit: -1),
        ),
        isNull,
      );
    });
  });

  group('UserCoupon', () {
    test('exige token_canje UUID válido, nunca expone token en toString y distingue estados', () {
      final noToken = UserCoupon.fromRow(
        userCouponRow(1)..['token_canje'] = 'VIEX-12345',
      );
      expect(noToken, isNull);

      final available = userCouponFixture(
        1,
        coupon: 1,
        expiresAt: DateTime.utc(2026, 12, 20),
      );
      expect(available.tokenCanje, tokenId(1));
      expect(
        available.statusAt(DateTime.utc(2026, 12, 10)),
        UserCouponStatus.available,
      );
      expect(available.toString(), isNot(contains(tokenId(1))));

      final redeemed = userCouponFixture(
        2,
        coupon: 2,
        redeemedAt: DateTime.utc(2026, 12, 2),
        canjeado: true,
        estado: 'canjeado',
      );
      expect(
        redeemed.statusAt(DateTime.utc(2026, 12, 10)),
        UserCouponStatus.redeemed,
      );

      final expired = userCouponFixture(
        3,
        coupon: 3,
        expiresAt: DateTime.utc(2026, 12, 5),
      );
      expect(
        expired.statusAt(DateTime.utc(2026, 12, 5)),
        UserCouponStatus.expired,
      );
    });

    test(
      'separa adquisicion_id de cupon_id y rechaza títulos o campos malformados (H-10)',
      () {
        final separated = UserCoupon.fromRow(
          userCouponRow(5, coupon: 1, acquisition: 99),
        )!;
        expect(separated.couponId, couponId(1));
        expect(separated.acquisitionId, acquisitionId(99));
        expect(separated.recordId, acquisitionId(99));
        expect(separated.couponId, isNot(separated.acquisitionId));

        final acquisitionOnly = UserCoupon.fromRow(
          userCouponRow(6, coupon: null, acquisition: 77),
        )!;
        expect(acquisitionOnly.acquisitionId, acquisitionId(77));
        expect(acquisitionOnly.couponId, isNull);

        expect(
          UserCoupon.fromRow(userCouponRow(7, title: '   ')),
          isNull,
        );
        expect(
          UserCoupon.fromRow(userCouponRow(7)..['titulo'] = null),
          isNull,
        );
        expect(
          UserCoupon.fromRow(userCouponRow(7)..['cupon_id'] = 'bad-uuid'),
          isNull,
        );
        expect(
          UserCoupon.fromRow(userCouponRow(7)..['adquisicion_id'] = 'bad-uuid'),
          isNull,
        );
        expect(
          UserCoupon.fromRow(userCouponRow(7)..['comercio_id'] = 'bad-uuid'),
          isNull,
        );
        expect(
          UserCoupon.fromRow(userCouponRow(7)..['obtenido_at'] = 'no-fecha'),
          isNull,
        );
        expect(
          UserCoupon.fromRow(
            userCouponRow(7)..['fecha_expiracion'] = 'no-fecha',
          ),
          isNull,
        );
        expect(
          UserCoupon.fromRow(userCouponRow(7)..['canjeado_at'] = 'no-fecha'),
          isNull,
        );
        expect(
          UserCoupon.fromRow(
            userCouponRow(7, coupon: 1)..['adquisicion_id'] = couponId(1),
          ),
          isNull,
        );
        expect(
          UserCoupon.fromRow(
            userCouponRow(7)..['cupon_id'] = tokenId(7),
          ),
          isNull,
        );
        expect(
          UserCoupon.fromRow(
            userCouponRow(7)..['adquisicion_id'] = tokenId(7),
          ),
          isNull,
        );
      },
    );
  });

  group('CommercialPlace.confirmedPoint (H-08)', () {
    test('solo expone coordenadas confirmadas de domicilio y excluye legacy o ambiguo', () {
      final registered = CommercialPlace.fromRows(
        commercialRow(1, latitude: 25.54, longitude: -103.40),
        [commercialAddress(1, latitude: 25.541, longitude: -103.401)],
      )!;
      expect(registered.source, CommercialLocationSource.registered);
      expect(registered.hasConfirmedLocation, isTrue);
      expect(registered.confirmedPoint?.latitude, 25.541);

      final legacyOnly = CommercialPlace.fromRows(
        commercialRow(2, latitude: 25.54, longitude: -103.40),
        const [],
      )!;
      expect(legacyOnly.source, CommercialLocationSource.legacy);
      expect(legacyOnly.point, isNotNull);
      expect(legacyOnly.confirmedPoint, isNull);
      expect(legacyOnly.hasConfirmedLocation, isFalse);

      final ambiguous = CommercialPlace.fromRows(
        commercialRow(3, latitude: 25.54, longitude: -103.40),
        [
          commercialAddress(3, id: 1, latitude: 25.54, longitude: -103.40),
          commercialAddress(3, id: 2, latitude: 25.55, longitude: -103.41),
        ],
      )!;
      expect(ambiguous.source, CommercialLocationSource.ambiguous);
      expect(ambiguous.confirmedPoint, isNull);
      expect(ambiguous.hasConfirmedLocation, isFalse);
    });
  });

  group('CommercialRewardException', () {
    test('traduce los 12 errores remotos confirmados de Supabase', () {
      const expected = <String, CommercialRewardErrorCode>{
        'NO_AUTENTICADO': CommercialRewardErrorCode.noAutenticado,
        'PERFIL_NO_ENCONTRADO': CommercialRewardErrorCode.perfilNoEncontrado,
        'UBICACION_INVALIDA': CommercialRewardErrorCode.ubicacionInvalida,
        'PRECISION_INSUFICIENTE':
            CommercialRewardErrorCode.precisionInsuficiente,
        'UBICACION_OBSOLETA': CommercialRewardErrorCode.ubicacionObsoleta,
        'FUERA_DEL_RADIO': CommercialRewardErrorCode.fueraDelRadio,
        'CUPON_NO_DISPONIBLE': CommercialRewardErrorCode.cuponNoDisponible,
        'CUPON_AGOTADO': CommercialRewardErrorCode.cuponAgotado,
        'UBICACION_COMERCIAL_NO_DISPONIBLE':
            CommercialRewardErrorCode.ubicacionComercialNoDisponible,
        'ACERTIJO_NO_DISPONIBLE': CommercialRewardErrorCode.acertijoNoDisponible,
        'RESPUESTA_REQUERIDA': CommercialRewardErrorCode.respuestaRequerida,
        'RESPUESTA_INCORRECTA': CommercialRewardErrorCode.respuestaIncorrecta,
      };

      for (final entry in expected.entries) {
        final mapped = CommercialRewardException.fromPostgrest(
          PostgrestException(message: entry.key, code: 'P0001'),
        );
        expect(mapped.code, entry.value);
        expect(mapped.message, isNotEmpty);
        expect(mapped.message, isNot(contains(entry.key)));
      }
    });
  });

  group('QrCodeMatrix', () {
    test('codifica UUID individual de 36 bytes en versión 3 determinista con patrones buscadores', () {
      final token = tokenId(42);
      final matrix = QrCodeMatrix.encode(token);
      expect(matrix.version, 3);
      expect(matrix.size, 29);

      // Patrón buscador superior izquierdo (esquina 0,0 oscura y separador en 7).
      expect(matrix.moduleAt(0, 0), isTrue);
      expect(matrix.moduleAt(0, 6), isTrue);
      expect(matrix.moduleAt(1, 1), isFalse);
      expect(matrix.moduleAt(3, 3), isTrue);
      expect(matrix.moduleAt(7, 7), isFalse);

      // Módulo oscuro fijo (4 * version + 9, 8) = (21, 8).
      expect(matrix.moduleAt(21, 8), isTrue);

      final repeated = QrCodeMatrix.encode(token);
      expect(repeated.mask, matrix.mask);
      for (var r = 0; r < matrix.size; r++) {
        for (var c = 0; c < matrix.size; c++) {
          expect(repeated.moduleAt(r, c), matrix.moduleAt(r, c));
        }
      }
    });

    testWidgets(
      'RewardQrCodeWidget renderiza píxeles RGBA decodificables según ISO/IEC 18004 y recupera el UUID original exacto',
      (tester) async {
        final payloads = [
          tokenId(42),
          'a8f31c90-4b2e-4f19-9d02-7e61b50c3a14',
          // 60 bytes para ejercitar también desintercalado multi-bloque (V4).
          'viex-multi-block-0123456789abcdef-0123456789abcdef-v4-check',
        ];

        for (final expected in payloads) {
          final boundaryKey = GlobalKey();
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                backgroundColor: Colors.white,
                body: Center(
                  child: RepaintBoundary(
                    key: boundaryKey,
                    child: RewardQrCodeWidget(data: expected, size: 216),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final decoded = await tester.runAsync(() async {
            final boundary =
                boundaryKey.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final image = await boundary.toImage(pixelRatio: 2.0);
            try {
              final data = await image.toByteData(
                format: ui.ImageByteFormat.rawRgba,
              );
              return _decodeQrFromRgba(
                data!.buffer.asUint8List(),
                image.width,
                image.height,
              );
            } finally {
              image.dispose();
            }
          });

          expect(decoded, expected);
        }
      },
    );
  });
}

/// Decodificador QR ISO/IEC 18004 independiente sobre mapa de bits RGBA real.
/// Valida zona tranquila, patrones buscadores, sincronización, BCH(15,5),
/// síndromes Reed-Solomon GF(256) y decodificación Byte UTF-8.
String _decodeQrFromRgba(Uint8List rgba, int width, int height) {
  bool isDark(int x, int y) {
    final i = (y * width + x) * 4;
    final alpha = rgba[i + 3] / 255.0;
    // Compone sobre fondo blanco para que las esquinas transparentes del borde
    // redondeado no se interpreten como negro.
    final r = rgba[i] * alpha + 255 * (1 - alpha);
    final g = rgba[i + 1] * alpha + 255 * (1 - alpha);
    final b = rgba[i + 2] * alpha + 255 * (1 - alpha);
    final luminance = (r * 299 + g * 587 + b * 114) / 1000;
    return luminance < 128;
  }

  // El contenedor exterior tiene un borde gris claro (#D9E2EA, luminancia ~225 > 128),
  // por lo que únicamente los módulos oscuros del QR tienen luminancia < 128.
  var minX = width;
  var minY = height;
  var maxX = -1;
  var maxY = -1;
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      if (isDark(x, y)) {
        if (x < minX) minX = x;
        if (y < minY) minY = y;
        if (x > maxX) maxX = x;
        if (y > maxY) maxY = y;
      }
    }
  }
  expect(maxX, greaterThan(minX));
  expect(maxY, greaterThan(minY));

  // Mide el ancho del patrón buscador superior izquierdo sobre su borde superior.
  // Usa la primera fila donde el tramo oscuro desde minX cruza el bloque 7x1
  // (evitando bordes anti-aliased en minY).
  var finderWidth = 0;
  for (var dy = 0; dy < 5; dy++) {
    var run = 0;
    var x = minX;
    while (x <= maxX && !isDark(x, minY + dy) && x - minX < 4) {
      x++;
    }
    while (x <= maxX && isDark(x, minY + dy)) {
      run++;
      x++;
    }
    if (run > finderWidth) finderWidth = run;
  }
  final approxModule = finderWidth / 7.0;
  final symbolWidth = (maxX - minX + 1).toDouble();
  final rawModules = (symbolWidth / approxModule).round();
  final version = ((rawModules - 17) / 4).round();
  expect(
    version,
    inInclusiveRange(1, 6),
    reason:
        'img=${width}x$height box=($minX,$minY)-($maxX,$maxY) finder=$finderWidth',
  );
  final size = version * 4 + 17;

  // Compensa el solape anti-hairline de 0.25 px lógicos del pintor al centrar módulos.
  final stepX = (symbolWidth - 0.5) / size;
  final stepY = ((maxY - minY + 1) - 0.5) / size;

  // Verifica zona tranquila blanca alrededor de los 4 bordes del símbolo.
  final quietMargin = (approxModule * 3).floor();
  expect(minX, greaterThanOrEqualTo(quietMargin));
  expect(minY, greaterThanOrEqualTo(quietMargin));
  expect(width - 1 - maxX, greaterThanOrEqualTo(quietMargin));
  expect(height - 1 - maxY, greaterThanOrEqualTo(quietMargin));

  final grid = List.generate(
    size,
    (r) => List.generate(size, (c) {
      final sx = (minX + (c + 0.5) * stepX).round().clamp(0, width - 1);
      final sy = (minY + (r + 0.5) * stepY).round().clamp(0, height - 1);
      return isDark(sx, sy);
    }),
  );

  // Valida los 3 patrones buscadores 7x7 desde los píxeles muestreados.
  void checkFinder(int top, int left) {
    for (var dy = 0; dy < 7; dy++) {
      for (var dx = 0; dx < 7; dx++) {
        final expectedDark =
            dy == 0 ||
            dy == 6 ||
            dx == 0 ||
            dx == 6 ||
            (dy >= 2 && dy <= 4 && dx >= 2 && dx <= 4);
        expect(
          grid[top + dy][left + dx],
          expectedDark,
          reason: 'Buscador inválido en ($top+$dy, $left+$dx)',
        );
      }
    }
  }

  checkFinder(0, 0);
  checkFinder(0, size - 7);
  checkFinder(size - 7, 0);

  // Valida módulo oscuro fijo y patrones de sincronización.
  expect(grid[4 * version + 9][8], isTrue);
  for (var i = 8; i < size - 8; i++) {
    expect(grid[6][i], i.isEven);
    expect(grid[i][6], i.isEven);
  }

  // Lee y verifica ambas copias de información de formato BCH(15,5).
  var format1 = 0;
  for (var i = 0; i <= 5; i++) {
    if (grid[i][8]) format1 |= 1 << i;
  }
  if (grid[7][8]) format1 |= 1 << 6;
  if (grid[8][8]) format1 |= 1 << 7;
  if (grid[8][7]) format1 |= 1 << 8;
  for (var i = 9; i < 15; i++) {
    if (grid[8][14 - i]) format1 |= 1 << i;
  }

  var format2 = 0;
  for (var i = 0; i < 8; i++) {
    if (grid[8][size - 1 - i]) format2 |= 1 << i;
  }
  for (var i = 8; i < 15; i++) {
    if (grid[size - 15 + i][8]) format2 |= 1 << i;
  }

  expect(format1, format2);
  final unmaskedFormat = format1 ^ 0x5412;
  // Verifica síndrome BCH(15,5) == 0 con generador 0x537.
  var bch = unmaskedFormat;
  for (var bit = 14; bit >= 10; bit--) {
    if (((bch >> bit) & 1) != 0) {
      bch ^= 0x537 << (bit - 10);
    }
  }
  expect(bch, 0);
  final formatData = (unmaskedFormat >> 10) & 0x1F;
  final ecLevel = (formatData >> 3) & 0x03;
  expect(ecLevel, 0); // Nivel M = 00.
  final mask = formatData & 0x07;

  // Marca módulos funcionales para leer exclusivamente bits de datos/EC.
  final isFn = List.generate(size, (_) => List.filled(size, false));
  for (var r = 0; r < 9; r++) {
    for (var c = 0; c < 9; c++) {
      isFn[r][c] = true;
    }
  }
  for (var r = 0; r < 9; r++) {
    for (var c = size - 8; c < size; c++) {
      isFn[r][c] = true;
    }
  }
  for (var r = size - 8; r < size; r++) {
    for (var c = 0; c < 9; c++) {
      isFn[r][c] = true;
    }
  }
  for (var i = 8; i < size - 8; i++) {
    isFn[6][i] = true;
    isFn[i][6] = true;
  }
  if (version >= 2) {
    final center = size - 7;
    for (var dy = -2; dy <= 2; dy++) {
      for (var dx = -2; dx <= 2; dx++) {
        isFn[center + dy][center + dx] = true;
      }
    }
  }

  final bits = <int>[];
  for (var right = size - 1; right >= 1; right -= 2) {
    if (right == 6) right = 5;
    for (var vert = 0; vert < size; vert++) {
      final upward = ((right + 1) & 2) == 0;
      final row = upward ? size - 1 - vert : vert;
      for (var j = 0; j < 2; j++) {
        final col = right - j;
        if (isFn[row][col]) continue;
        final invert = switch (mask) {
          0 => (row + col) % 2 == 0,
          1 => row % 2 == 0,
          2 => col % 3 == 0,
          3 => (row + col) % 3 == 0,
          4 => ((row ~/ 2) + (col ~/ 3)) % 2 == 0,
          5 => ((row * col) % 2) + ((row * col) % 3) == 0,
          6 => (((row * col) % 2) + ((row * col) % 3)) % 2 == 0,
          7 => (((row + col) % 2) + ((row * col) % 3)) % 2 == 0,
          _ => false,
        };
        final module = grid[row][col] ^ invert;
        bits.add(module ? 1 : 0);
      }
    }
  }

  const specsM = <int, ({int blocks, int dataPerBlock, int ecPerBlock})>{
    1: (blocks: 1, dataPerBlock: 16, ecPerBlock: 10),
    2: (blocks: 1, dataPerBlock: 28, ecPerBlock: 16),
    3: (blocks: 1, dataPerBlock: 44, ecPerBlock: 26),
    4: (blocks: 2, dataPerBlock: 32, ecPerBlock: 18),
    5: (blocks: 2, dataPerBlock: 43, ecPerBlock: 24),
    6: (blocks: 4, dataPerBlock: 27, ecPerBlock: 16),
  };
  final spec = specsM[version]!;
  final totalCodewords =
      spec.blocks * (spec.dataPerBlock + spec.ecPerBlock);
  final codewords = Uint8List(totalCodewords);
  for (var i = 0; i < totalCodewords; i++) {
    var b = 0;
    for (var bit = 0; bit < 8; bit++) {
      b = (b << 1) | bits[i * 8 + bit];
    }
    codewords[i] = b;
  }

  // Desintercala bloques de datos y EC y comprueba síndrome RS == 0 en GF(256).
  int gfMul(int x, int y) {
    var z = 0;
    for (var i = 7; i >= 0; i--) {
      z = (z << 1) ^ ((z >> 7) * 0x11D);
      z ^= ((y >> i) & 1) * x;
    }
    return z;
  }

  final expTable = List<int>.filled(256, 1);
  var val = 1;
  for (var i = 0; i < 255; i++) {
    expTable[i] = val;
    val = gfMul(val, 2);
  }

  final dataBytes = <int>[];
  var cursor = 0;
  final dataBlocks = List.generate(
    spec.blocks,
    (_) => Uint8List(spec.dataPerBlock),
  );
  final ecBlocks = List.generate(spec.blocks, (_) => Uint8List(spec.ecPerBlock));
  for (var i = 0; i < spec.dataPerBlock; i++) {
    for (var b = 0; b < spec.blocks; b++) {
      dataBlocks[b][i] = codewords[cursor++];
    }
  }
  for (var i = 0; i < spec.ecPerBlock; i++) {
    for (var b = 0; b < spec.blocks; b++) {
      ecBlocks[b][i] = codewords[cursor++];
    }
  }
  for (var b = 0; b < spec.blocks; b++) {
    final fullBlock = [...dataBlocks[b], ...ecBlocks[b]];
    for (var rootIdx = 0; rootIdx < spec.ecPerBlock; rootIdx++) {
      final root = expTable[rootIdx];
      var eval = 0;
      for (final coeff in fullBlock) {
        eval = gfMul(eval, root) ^ coeff;
      }
      expect(eval, 0, reason: 'Síndrome RS distinto de cero en bloque $b');
    }
    dataBytes.addAll(dataBlocks[b]);
  }

  final dataBits = <int>[];
  for (final byte in dataBytes) {
    for (var bit = 7; bit >= 0; bit--) {
      dataBits.add((byte >> bit) & 1);
    }
  }
  int readBits(int start, int count) {
    var out = 0;
    for (var i = 0; i < count; i++) {
      out = (out << 1) | dataBits[start + i];
    }
    return out;
  }

  expect(readBits(0, 4), 0x4); // Modo Byte.
  final length = readBits(4, 8);
  final decodedBytes = <int>[
    for (var i = 0; i < length; i++) readBits(12 + i * 8, 8),
  ];
  return utf8.decode(decodedBytes);
}
