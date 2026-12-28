import 'dart:typed_data';
import 'dart:ui' as ui;

import '../image_dimensions.dart';
import '../locale/failure.dart';
import '../locale/languages.dart';
import 'icon_file.dart';
import 'key_file_port.dart';

const avatarMaxBytes = 16 * 1024 * 1024;
const _avatarMaxSide = 4096;
const avatarTooLarge = LocalFailure(
  'Выберите изображение до 16 МиБ и до 4096 × 4096 пикселей.',
  'Choose an image up to 16 MiB and 4096 × 4096 pixels.',
);
const _invalidImage = LocalFailure(
  'Не удалось открыть изображение. Выберите PNG, JPEG или WebP.',
  'Cannot open the image. Choose a PNG, JPEG or WebP file.',
);

String avatarFormats(String language) => localized(
  language,
  'Квадратный PNG, JPEG или WebP',
  'Square PNG, JPEG or WebP',
);

Future<Uint8List?> pickAvatarFile(KeyFilePort files, String title) =>
    files.pick(
      dialogTitle: title,
      extensions: const ['png', 'jpg', 'jpeg', 'webp'],
      maxBytes: avatarMaxBytes,
    );

/// Both the picker and drag-and-drop supply a reader. Only the resulting PNG
/// enters the local profile or an upload request.
Future<Uint8List?> loadAvatar(Future<Uint8List?> Function() read) async {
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

  // Encoded ImageDescriptor dimensions are unavailable on Flutter Web.
  // Limit the decoded allocation before giving any format to the codec.
  final size = pngSize(bytes) ?? jpegSize(bytes) ?? webpSize(bytes);
  if (size == null) throw _invalidImage;
  if (size.$1 != size.$2) {
    throw const LocalFailure(
      'Выберите квадратное изображение. Ширина и высота должны совпадать.',
      'Choose a square image with equal width and height.',
    );
  }
  if (size.$1 > _avatarMaxSide) throw avatarTooLarge;
  ui.Codec? codec;
  ui.Image? image;
  try {
    codec = await ui.instantiateImageCodec(bytes);
    image = (await codec.getNextFrame()).image;
    if (image.width != size.$1 || image.height != size.$2) throw _invalidImage;
    if (codec.frameCount == 1 && iconProblem(bytes) == null) return bytes;
    final png = await _renderIcon(image);
    if (png.length > iconMaxBytes) {
      throw const LocalFailure(
        'После обработки аватар превышает 128 КиБ. Выберите другое изображение.',
        'The converted avatar exceeds 128 KiB. Choose a different image.',
      );
    }
    if (iconProblem(png) != null) throw _invalidImage;
    return png;
  } on LocalFailure {
    rethrow;
  } catch (_) {
    throw _invalidImage;
  } finally {
    image?.dispose();
    codec?.dispose();
  }
}

Future<Uint8List> _renderIcon(ui.Image source) async {
  final recorder = ui.PictureRecorder();
  final side = iconSide.toDouble();
  ui.Canvas(recorder).drawImageRect(
    source,
    ui.Rect.fromLTWH(0, 0, source.width.toDouble(), source.height.toDouble()),
    ui.Rect.fromLTWH(0, 0, side, side),
    ui.Paint()
      ..filterQuality = source.width > iconSide
          ? ui.FilterQuality.medium
          : ui.FilterQuality.high,
  );
  final picture = recorder.endRecording();
  ui.Image? scaled;
  try {
    scaled = await picture.toImage(iconSide, iconSide);
    final data = await scaled.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw _invalidImage;
    return Uint8List.sublistView(data);
  } finally {
    scaled?.dispose();
    picture.dispose();
  }
}
