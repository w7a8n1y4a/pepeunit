import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/account/avatar_image.dart';
import 'package:pepeunit_client/account/icon_file.dart';
import 'package:pepeunit_client/locale/failure.dart';

import 'support/avatar.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final (format, source) in [
    ('PNG', _smallPng),
    ('JPEG', _jpeg),
    ('WebP lossy', _lossy),
    ('WebP lossless', losslessWebpAvatar),
    ('WebP extended with alpha', _transparent),
  ]) {
    test('a square $format scales up to a complete PNG', () async {
      final result = (await loadAvatar(() async => base64Decode(source)))!;
      expect(iconProblem(result), isNull);
      final pixels = await _rgba(result);
      expect(pixels.length, iconSide * iconSide * 4);
      if (source == _transparent) {
        expect(pixels[3], 0);
      } else {
        expect(pixels.first, greaterThan(150));
      }
      expect(pixels[pixels.length - 2], greaterThan(150));
      expect(pixels.last, 255);
    });
  }

  test('a large source scales down before applying the upload limit', () async {
    final bytes = await _largePng();
    expect(bytes.length, greaterThan(iconMaxBytes));
    final result = (await loadAvatar(() async => bytes))!;
    expect(iconProblem(result), isNull);
    final pixels = await _rgba(result);
    expect(pixels.first, greaterThan(150));
    expect(pixels[pixels.length - 2], greaterThan(150));
    expect(await loadAvatar(() async => result), same(result));
  });

  test('rectangular files are rejected with a square-image hint', () async {
    for (final source in [_widePng, _wideJpeg, _wideWebp]) {
      await expectLater(
        loadAvatar(() async => base64Decode(source)),
        throwsA(
          isA<LocalFailure>()
              .having((error) => error.en, 'English', contains('square'))
              .having((error) => error.ru, 'Russian', contains('квадратное')),
        ),
      );
    }
  });

  test('size limits and broken input are handled before upload', () async {
    final large = base64Decode(_smallPng);
    ByteData.sublistView(large)
      ..setUint32(16, 100000)
      ..setUint32(20, 100000);
    for (final bytes in [large, Uint8List(avatarMaxBytes + 1)]) {
      await expectLater(loadAvatar(() async => bytes), throwsA(avatarTooLarge));
    }
    for (final bytes in [
      Uint8List(0),
      Uint8List(40),
      base64Decode(_smallPng).sublist(0, 30),
    ]) {
      await expectLater(
        loadAvatar(() async => bytes),
        throwsA(isA<LocalFailure>()),
      );
    }
    expect(await loadAvatar(() async => null), isNull);
  });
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

Future<Uint8List> _largePng() async {
  const side = 512;
  final pixels = Uint8List(side * side * 4);
  final random = Random(31);
  for (var i = 0; i < pixels.length; i += 4) {
    final left = i ~/ 4 % side < side ~/ 2;
    pixels[i] = left ? 235 : random.nextInt(128);
    pixels[i + 1] = random.nextInt(128);
    pixels[i + 2] = left ? random.nextInt(128) : 235;
    pixels[i + 3] = 255;
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(pixels);
  final descriptor = ui.ImageDescriptor.raw(
    buffer,
    width: side,
    height: side,
    pixelFormat: ui.PixelFormat.rgba8888,
  );
  final codec = await descriptor.instantiateCodec();
  final image = (await codec.getNextFrame()).image;
  try {
    return Uint8List.sublistView(
      (await image.toByteData(format: ui.ImageByteFormat.png))!,
    );
  } finally {
    image.dispose();
    codec.dispose();
    descriptor.dispose();
    buffer.dispose();
  }
}

// Red and blue test patches, 12 × 12 pixels or 12 × 8 for rectangular cases.
const _jpeg =
    '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAEBAQEBAQEBAQEBAQECAgMCAgICAgQDAwIDBQ'
    'QFBQUEBAQFBgcGBQUHBgQEBgkGBwgICAgIBQYJCgkICgcICAj/2wBDAQEBAQICAgQCAgQI'
    'BQQFCAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICA'
    'j/wAARCAAMAAwDAREAAhEBAxEB/8QAFQABAQAAAAAAAAAAAAAAAAAABAn/xAAXEAEAAwAA'
    'AAAAAAAAAAAAAAAAAgMz/8QAFgEBAQEAAAAAAAAAAAAAAAAACgQJ/8QAHREAAQMFAQAAAA'
    'AAAAAAAAAAAAU3tAMECAmDhP/aAAwDAQACEQMRAD8AnXbnJHhE6CZ2j1TXDakwq95ZtuDI'
    'EBzjLc5D94ROgmdo9UYxtSYVe8s23BkCA5z/2Q==';
const _lossy =
    'UklGRlwAAABXRUJQVlA4IFAAAACwAwCdASoMAAwAAAAGJagCdLcA/QClAfgBWgH8AygD9A'
    'AW7WXUQAD+/m7QR4EtEbP38A0AMNO+5/+qJv/32d43Kyc+V2dfBday7Y//ycIAAA==';
const _transparent =
    'UklGRoYAAABXRUJQVlA4WAoAAAAQAAAACwAACwAAQUxQSBMAAAABDzD/ERFCIJAg5G8z3g'
    'gR/Y9cAFZQOCBMAAAAEAMAnQEqDAAMAACACCWoAnS6AfgBRgKoA/gGUAfoAEH4AP76xD//'
    'OY/CLXFv+Mk0z8ItcW//jJP/zv/quED398gaH6rhA9/73/AAAA==';
const _wideJpeg =
    '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAMCAgICAgMCAgIDAwMDBAYEBAQEBAgGBgUGCQ'
    'gKCgkICQkKDA8MCgsOCwkJDRENDg8QEBEQCgwSExIQEw8QEBD/2wBDAQMDAwQDBAgEBAgQ'
    'CwkLEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEB'
    'D/wAARCAAIAAwDAREAAhEBAxEB/8QAFQABAQAAAAAAAAAAAAAAAAAAAwf/xAAXEAEAAwAA'
    'AAAAAAAAAAAAAAAAAQIy/8QAFwEAAwEAAAAAAAAAAAAAAAAAAwcICf/EABwRAAEEAwEAAA'
    'AAAAAAAAAAAAAEBzazAgOCg//aAAwDAQACEQMRAD8Akd8yG2soS915j7fGBL/K7WGqwz3P'
    '/9k=';
const _wideWebp =
    'UklGRlAAAABXRUJQVlA4IEQAAABwAgCdASoMAAgAAgA0JagCdLcAZgBkgH6ABB+AAP7uf3'
    'H/uNUpn/gjj/01KUz827/5Nv/Vi1Tw/8e9Pf9rFqnh/tKAAA==';
const _widePng =
    'iVBORw0KGgoAAAANSUhEUgAAAAwAAAAIAQMAAAD3KoyyAAAABlBMVEXNLTURbMsur6FXAA'
    'AADklEQVQI12Ng/sCADQEAV4QHmV58kLQAAAAASUVORK5CYII=';
const _smallPng =
    'iVBORw0KGgoAAAANSUhEUgAAAAwAAAAMAQMAAABsu86kAAAABlBMVEXNLTURbMsur6FXAA'
    'AADklEQVQI12Ng/sBACAEAx54LZcKtzh0AAAAASUVORK5CYII=';
