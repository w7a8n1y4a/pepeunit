import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../dashboards/dashboard.dart';
import '../../locale/languages.dart';
import '../workspace/workspace_page.dart';

const _imageMaxEncodedLength = 90000;
const _imageMaxBytes = 65536;
const _imageMaxPixels = 1048576;

Uint8List? decodeDashboardImage(
  Object? value, {
  DashboardImageFormat format = DashboardImageFormat.png,
}) {
  final encoded = _imageEncoding(value, format);
  return encoded == null ? null : _decodeImage(encoded, format);
}

String? _imageEncoding(Object? value, DashboardImageFormat format) {
  if (value is Map) value = value['image'];
  if (value is! String || value.length > _imageMaxEncodedLength) return null;
  if (value.startsWith('{')) {
    try {
      final object = jsonDecode(value);
      value = object is Map ? object['image'] : null;
    } on FormatException {
      return null;
    }
    if (value is! String) return null;
  }
  if (!value.startsWith('data:')) return value;
  final dataPrefix = 'data:image/${format.name};base64,';
  return value.startsWith(dataPrefix)
      ? value.substring(dataPrefix.length)
      : null;
}

Uint8List? _decodeImage(String encoded, DashboardImageFormat format) {
  final Uint8List bytes;
  try {
    bytes = base64Decode(encoded);
  } on FormatException {
    return null;
  }
  if (bytes.length > _imageMaxBytes) return null;
  final valid = switch (format) {
    DashboardImageFormat.png => _validPng(ByteData.sublistView(bytes)),
    DashboardImageFormat.jpeg => _validJpeg(bytes),
  };
  return valid ? bytes : null;
}

bool _validImageDimensions(int width, int height) =>
    width > 0 && height > 0 && width <= _imageMaxPixels ~/ height;

bool _validPng(ByteData header) =>
    header.lengthInBytes >= 33 &&
    header.getUint32(0) == 0x89504e47 &&
    header.getUint32(4) == 0x0d0a1a0a &&
    header.getUint32(8) == 13 &&
    header.getUint32(12) == 0x49484452 &&
    _validImageDimensions(header.getUint32(16), header.getUint32(20));

bool _isJpegFrame(int marker) =>
    marker >= 0xc0 &&
    marker <= 0xcf &&
    marker != 0xc4 &&
    marker != 0xc8 &&
    marker != 0xcc;

bool _validJpeg(Uint8List bytes) {
  final length = bytes.length;
  if (length < 4 ||
      bytes[0] != 0xff ||
      bytes[1] != 0xd8 ||
      bytes[length - 2] != 0xff ||
      bytes[length - 1] != 0xd9) {
    return false;
  }

  // Skip metadata segments and read the encoded dimensions before the first
  // scan. Flutter validates the compressed scan data when it decodes the image.
  final header = ByteData.sublistView(bytes);
  var offset = 2;
  var hasFrame = false;
  while (offset + 3 < length && bytes[offset] == 0xff) {
    do {
      offset++;
    } while (offset + 2 < length && bytes[offset] == 0xff);
    if (offset + 2 >= length) return false;

    final marker = bytes[offset++];
    final segmentLength = header.getUint16(offset);
    if (segmentLength < 2 || offset + segmentLength > length - 2) {
      return false;
    }

    if (_isJpegFrame(marker)) {
      if (hasFrame || segmentLength < 11) return false;
      final components = bytes[offset + 7];
      final height = header.getUint16(offset + 3);
      final width = header.getUint16(offset + 5);
      if (components == 0 ||
          segmentLength != 8 + 3 * components ||
          !_validImageDimensions(width, height)) {
        return false;
      }
      hasFrame = true;
    }
    if (marker == 0xda) return hasFrame && segmentLength >= 8;
    offset += segmentLength;
  }
  return false;
}

class DashboardImage extends StatefulWidget {
  const DashboardImage({
    required this.value,
    required this.language,
    this.format = DashboardImageFormat.png,
    super.key,
  });

  final Object? value;
  final String language;
  final DashboardImageFormat format;

  @override
  State<DashboardImage> createState() => _DashboardImageState();
}

class _DashboardImageState extends State<DashboardImage> {
  MemoryImage? _image;
  (DashboardImageFormat, String)? _input;

  @override
  void initState() {
    super.initState();
    _updateImage();
  }

  @override
  void didUpdateWidget(DashboardImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value || widget.format != oldWidget.format) {
      _updateImage();
    }
  }

  void _updateImage() {
    final format = widget.format;
    final encoding = _imageEncoding(widget.value, format);
    final input = encoding == null ? null : (format, encoding);
    if (input == _input) return;
    _input = input;
    _evictImage();
    final bytes = encoding == null ? null : _decodeImage(encoding, format);
    _image = bytes == null ? null : MemoryImage(bytes);
  }

  void _evictImage() {
    if (_image case final image?) {
      PaintingBinding.instance.imageCache.evict(image);
    }
  }

  @override
  void dispose() {
    _evictImage();
    super.dispose();
  }

  String get _formatLabel => widget.format.name.toUpperCase();

  Widget _invalid() => Center(
    child: Text(
      localized(
        widget.language,
        'Ожидается $_formatLabel в Base64',
        'Expected a Base64 $_formatLabel',
      ),
      textAlign: TextAlign.center,
      style: const TextStyle(color: workspaceSecondary, fontSize: 16),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (image == null) return _invalid();
    return SizedBox.expand(
      child: Image(
        image: image,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        semanticLabel: localized(
          widget.language,
          'Изображение $_formatLabel',
          '$_formatLabel image',
        ),
        errorBuilder: (context, error, stack) => _invalid(),
      ),
    );
  }
}
