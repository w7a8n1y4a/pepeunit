import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/account/avatar_image.dart';
import 'package:pepeunit_client/account/icon_file.dart';
import 'package:pepeunit_client/locale/failure.dart';

import 'support/avatar.dart';

Future<ui.Rect?> _unexpectedCrop(ui.Image image) async =>
    fail('Crop requested for ${image.width} × ${image.height}');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final (format, source) in [
    ('PNG', pngAvatar),
    ('JPEG', jpegAvatar),
    ('WebP lossy', lossyWebpAvatar),
    ('WebP lossless', losslessWebpAvatar),
    ('WebP extended with alpha', transparentWebpAvatar),
  ]) {
    test(
      '192 × 192 $format becomes a PNG without opening the cropper',
      () async {
        final bytes = base64Decode(source);
        final result = (await loadAvatar(
          () async => bytes,
          selectCrop: _unexpectedCrop,
        ))!;
        if (source == pngAvatar) expect(result, same(bytes));
        expect(iconProblem(result), isNull);
        final pixels = await _rgba(result);
        if (source == transparentWebpAvatar) {
          expect(pixels[3], 0);
        } else {
          expect(pixels.first, greaterThan(150));
        }
        expect(pixels[pixels.length - 2], greaterThan(150));
        expect(pixels.last, 255);
      },
    );
  }

  for (final (format, source) in [
    ('PNG', widePngAvatar),
    ('JPEG', wideJpegAvatar),
    ('WebP', wideWebpAvatar),
  ]) {
    test(
      'a wide $format uses the selected square in original pixels',
      () async {
        final bytes = base64Decode(source);
        for (final left in [0.0, 64.0]) {
          late ui.Image borrowed;
          final result = await loadAvatar(
            () async => bytes,
            selectCrop: (image) async {
              borrowed = image;
              expect((image.width, image.height), (256, 192));
              expect(image.debugDisposed, isFalse);
              return ui.Rect.fromLTWH(left, 0, 192, 192);
            },
          );
          expect(borrowed.debugDisposed, isTrue);
          expect(iconProblem(result!), isNull);
          final pixels = await _rgba(result);
          final middle = (iconSide * (iconSide ~/ 2) + iconSide ~/ 2) * 4;
          expect(pixels[middle + (left == 0 ? 0 : 2)], greaterThan(150));
        }
      },
    );
  }

  test(
    'an 8192-pixel-wide source keeps transparency at the right edge',
    () async {
      const width = 8192;
      final pixels = Uint8List(width * iconSide * 4);
      pixels.setAll(pixels.length - 4, [0, 0, 255, 255]);
      final result = await loadAvatar(
        () => _rawPng(width, iconSide, pixels),
        selectCrop: (image) async => const ui.Rect.fromLTWH(8000, 0, 192, 192),
      );
      final cropped = await _rgba(result!);
      expect(cropped[3], 0);
      expect(cropped.sublist(cropped.length - 4), [0, 0, 255, 255]);
    },
  );

  test('a rotated JPEG uses the decoded portrait coordinates', () async {
    final jpeg = base64Decode(wideJpegAvatar);
    final rotated = Uint8List.fromList([
      ...jpeg.take(2),
      // APP1 EXIF orientation 6, rotated 90 degrees clockwise.
      0xff, 0xe1, 0, 34, ...ascii.encode('Exif\x00\x00II'),
      42, 0, 8, 0, 0, 0, 1, 0, 18, 1, 3, 0, 1, 0, 0, 0, 6, 0, 0, 0, 0, 0, 0, 0,
      ...jpeg.skip(2),
    ]);
    final result = await loadAvatar(
      () async => rotated,
      selectCrop: (image) async {
        expect((image.width, image.height), (192, 256));
        return const ui.Rect.fromLTWH(0, 64, 192, 192);
      },
    );
    final pixels = await _rgba(result!);
    expect(pixels.first, greaterThan(150));
    expect(pixels[iconSide * (iconSide ~/ 2) * 4 + 2], greaterThan(150));
  });

  test(
    'a larger square is cropped and resized before checking PNG size',
    () async {
      final bytes = await _noisePng(512);
      expect(bytes.length, greaterThan(iconMaxBytes));
      final result = await loadAvatar(
        () async => bytes,
        selectCrop: (image) async {
          expect((image.width, image.height), (512, 512));
          return const ui.Rect.fromLTWH(256, 256, 256, 256);
        },
      );
      expect(iconProblem(result!), isNull);
      final pixels = await _rgba(result);
      expect(pixels[2], greaterThan(150));
      expect(pixels[pixels.length - 2], greaterThan(150));
    },
  );

  test('a converted PNG over 128 KiB cannot be uploaded', () async {
    final bytes = await _noisePng(iconSide, alpha: true);
    expect(bytes.length, greaterThan(iconMaxBytes));
    await expectLater(
      loadAvatar(() async => bytes, selectCrop: _unexpectedCrop),
      throwsA(
        isA<LocalFailure>().having(
          (error) => error.en,
          'English',
          contains('128 KiB'),
        ),
      ),
    );
  });

  test('cancelling either step returns null and releases the image', () async {
    expect(
      await loadAvatar(() async => null, selectCrop: _unexpectedCrop),
      isNull,
    );
    late ui.Image borrowed;
    final result = await loadAvatar(
      () async => base64Decode(widePngAvatar),
      selectCrop: (image) async {
        borrowed = image;
        return null;
      },
    );
    expect(result, isNull);
    expect(borrowed.debugDisposed, isTrue);
  });

  test(
    'a crop must be a finite square of at least 192 pixels inside the image',
    () async {
      for (final crop in [
        const ui.Rect.fromLTWH(0, 0, 191, 191),
        const ui.Rect.fromLTWH(0, 0, 193, 192),
        const ui.Rect.fromLTWH(-1, 0, 192, 192),
        const ui.Rect.fromLTWH(0, -1, 192, 192),
        const ui.Rect.fromLTWH(65, 0, 192, 192),
        const ui.Rect.fromLTWH(0, 1, 192, 192),
        const ui.Rect.fromLTWH(double.nan, 0, 192, 192),
        const ui.Rect.fromLTWH(0, 0, double.infinity, double.infinity),
      ]) {
        late ui.Image borrowed;
        await expectLater(
          loadAvatar(
            () async => base64Decode(widePngAvatar),
            selectCrop: (image) async {
              borrowed = image;
              return crop;
            },
          ),
          throwsA(isA<LocalFailure>()),
        );
        expect(borrowed.debugDisposed, isTrue);
      }
    },
  );

  test(
    'rejects undersized, oversized and corrupt sources before cropping',
    () async {
      Uint8List dimensions(int width, int height) {
        final bytes = base64Decode(pngAvatar);
        ByteData.sublistView(bytes)
          ..setUint32(16, width)
          ..setUint32(20, height);
        return bytes;
      }

      for (final bytes in [dimensions(191, 300), dimensions(300, 191)]) {
        await expectLater(
          loadAvatar(() async => bytes, selectCrop: _unexpectedCrop),
          throwsA(
            isA<LocalFailure>()
                .having((error) => error.en, 'English', contains('192'))
                .having((error) => error.ru, 'Russian', contains('192')),
          ),
        );
      }
      for (final bytes in [
        dimensions(8193, 192),
        dimensions(192, 8193),
        dimensions(4097, 4096),
        Uint8List(avatarMaxBytes + 1),
      ]) {
        await expectLater(
          loadAvatar(() async => bytes, selectCrop: _unexpectedCrop),
          throwsA(avatarTooLarge),
        );
      }
      for (final bytes in [
        Uint8List(0),
        Uint8List(40),
        base64Decode(pngAvatar).sublist(0, 30),
      ]) {
        await expectLater(
          loadAvatar(() async => bytes, selectCrop: _unexpectedCrop),
          throwsA(isA<LocalFailure>()),
        );
      }
    },
  );
}

Future<Uint8List> _rgba(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  final image = (await codec.getNextFrame()).image;
  try {
    expect(image.width, iconSide);
    expect(image.height, iconSide);
    return Uint8List.sublistView((await image.toByteData())!);
  } finally {
    image.dispose();
    codec.dispose();
  }
}

Future<Uint8List> _noisePng(int side, {bool alpha = false}) async {
  final pixels = Uint8List(side * side * 4);
  final random = Random(31);
  for (var i = 0; i < pixels.length; i += 4) {
    if (alpha) {
      final channels = List.generate(4, (_) => random.nextInt(256));
      final largest = channels.indexOf(channels.reduce(max));
      pixels[i + 3] = channels[largest];
      channels[largest] = channels[3];
      pixels.setRange(i, i + 3, channels);
    } else {
      final left = i ~/ 4 % side < side ~/ 2;
      pixels[i] = left ? 235 : random.nextInt(128);
      pixels[i + 1] = random.nextInt(128);
      pixels[i + 2] = left ? random.nextInt(128) : 235;
      pixels[i + 3] = 255;
    }
  }
  return _rawPng(side, side, pixels);
}

Future<Uint8List> _rawPng(int width, int height, Uint8List pixels) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(pixels);
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  ui.Image? image;
  try {
    descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: width,
      height: height,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    codec = await descriptor.instantiateCodec();
    image = (await codec.getNextFrame()).image;
    return Uint8List.sublistView(
      (await image.toByteData(format: ui.ImageByteFormat.png))!,
    );
  } finally {
    image?.dispose();
    codec?.dispose();
    descriptor?.dispose();
    buffer.dispose();
  }
}
