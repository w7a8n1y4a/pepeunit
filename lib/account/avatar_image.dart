import 'dart:math' show min;
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../image_dimensions.dart';
import '../locale/failure.dart';
import '../locale/languages.dart';
import 'icon_file.dart';
import 'key_file_port.dart';

const avatarMaxBytes = 16 * 1024 * 1024;
const _avatarMaxSide = 8192;
const _avatarMaxPixels = 4096 * 4096;
const avatarTooLarge = LocalFailure(
  'Выберите файл до 16 МиБ. Допустимо до 8192 пикселей по каждой стороне и до 16 777 216 пикселей всего.',
  'Choose a file up to 16 MiB, with up to 8192 pixels per side and 16,777,216 pixels in total.',
);
const _invalidImage = LocalFailure(
  'Не удалось открыть изображение. Выберите PNG, JPEG или WebP.',
  'Cannot open the image. Choose a PNG, JPEG or WebP file.',
);

String avatarFormats(String language) => localized(
  language,
  'PNG, JPEG или WebP от $iconSide × $iconSide пикселей',
  'PNG, JPEG or WebP, at least $iconSide × $iconSide pixels',
);

Future<Uint8List?> pickAvatarFile(KeyFilePort files, String title) =>
    files.pick(
      dialogTitle: title,
      extensions: const ['png', 'jpg', 'jpeg', 'webp'],
      maxBytes: avatarMaxBytes,
    );

/// The image is borrowed by [selectCrop] until its future completes.
/// Return a square in decoded image pixels, or null to cancel.
Future<Uint8List?> loadAvatar(
  Future<Uint8List?> Function() read, {
  required Future<ui.Rect?> Function(ui.Image image) selectCrop,
}) async {
  final Uint8List? bytes;
  try {
    bytes = await read();
  } on LocalFailure {
    rethrow;
  } catch (_) {
    throw const LocalFailure(
      'Не удалось прочитать файл.',
      'The file could not be read.',
    );
  }
  if (bytes == null) return null;
  if (bytes.isEmpty) {
    throw const LocalFailure('Файл пустой.', 'The file is empty.');
  }
  if (bytes.length > avatarMaxBytes) throw avatarTooLarge;

  // Flutter Web does not expose encoded ImageDescriptor dimensions.
  final size = pngSize(bytes) ?? jpegSize(bytes) ?? webpSize(bytes);
  if (size == null) throw _invalidImage;
  final (width, height) = size;
  if (width > _avatarMaxSide ||
      height > _avatarMaxSide ||
      width * height > _avatarMaxPixels) {
    throw avatarTooLarge;
  }
  if (width < iconSide || height < iconSide) {
    throw const LocalFailure(
      'Выберите изображение шириной и высотой от $iconSide пикселей.',
      'Choose an image at least $iconSide pixels wide and $iconSide pixels high.',
    );
  }

  final (image, singleFrame) = await _decode(bytes);
  try {
    final decoded = (image.width, image.height);
    if (decoded != size && decoded != (height, width)) throw _invalidImage;
    if (decoded == (iconSide, iconSide)) {
      if (singleFrame && iconProblem(bytes) == null) return bytes;
      return await _encode(image);
    }
    final crop = await selectCrop(image);
    if (crop == null) return null;
    return await _renderIcon(image, _checkedCrop(image, crop));
  } on LocalFailure {
    rethrow;
  } on Exception {
    throw const LocalFailure(
      'Не удалось обработать аватар. Выберите другое изображение.',
      'Cannot process the avatar. Choose another image.',
    );
  } finally {
    image.dispose();
  }
}

Future<(ui.Image, bool)> _decode(Uint8List bytes) async {
  ui.ImmutableBuffer? buffer;
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  try {
    buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    codec = await descriptor.instantiateCodec();
    final singleFrame = codec.frameCount == 1;
    return ((await codec.getNextFrame()).image, singleFrame);
  } catch (_) {
    throw _invalidImage;
  } finally {
    codec?.dispose();
    descriptor?.dispose();
    buffer?.dispose();
  }
}

ui.Rect _checkedCrop(ui.Image image, ui.Rect crop) {
  const tolerance = 1e-6;
  if (!crop.isFinite ||
      crop.width < iconSide - tolerance ||
      crop.height < iconSide - tolerance ||
      (crop.width - crop.height).abs() > tolerance ||
      crop.left < -tolerance ||
      crop.top < -tolerance ||
      crop.right > image.width + tolerance ||
      crop.bottom > image.height + tolerance) {
    throw const LocalFailure(
      'Выберите в пределах изображения квадрат со стороной от $iconSide пикселей.',
      'Choose a square within the image, at least $iconSide pixels per side.',
    );
  }
  final side = crop.width
      .clamp(iconSide, min(image.width, image.height))
      .toDouble();
  return ui.Rect.fromLTWH(
    ui.clampDouble(crop.left, 0, image.width - side),
    ui.clampDouble(crop.top, 0, image.height - side),
    side,
    side,
  );
}

Future<Uint8List> _renderIcon(ui.Image source, ui.Rect crop) async {
  final recorder = ui.PictureRecorder();
  final side = iconSide.toDouble();
  ui.Picture? picture;
  ui.Image? scaled;
  try {
    ui.Canvas(recorder).drawImageRect(
      source,
      crop,
      ui.Rect.fromLTWH(0, 0, side, side),
      ui.Paint()..filterQuality = ui.FilterQuality.medium,
    );
    picture = recorder.endRecording();
    scaled = await picture.toImage(iconSide, iconSide);
    return await _encode(scaled);
  } finally {
    scaled?.dispose();
    picture?.dispose();
    if (recorder.isRecording) recorder.endRecording().dispose();
  }
}

Future<Uint8List> _encode(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  if (data == null) throw _invalidImage;
  final png = Uint8List.sublistView(data);
  if (png.length > iconMaxBytes) {
    throw const LocalFailure(
      'После обработки аватар превышает 128 КиБ. Выберите другое изображение.',
      'The converted avatar exceeds 128 KiB. Choose a different image.',
    );
  }
  if (iconProblem(png) != null) throw _invalidImage;
  return png;
}
