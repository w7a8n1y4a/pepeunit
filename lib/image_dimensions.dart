import 'dart:typed_data';

bool _isJpegFrame(int marker) =>
    marker >= 0xc0 &&
    marker <= 0xcf &&
    marker != 0xc4 &&
    marker != 0xc8 &&
    marker != 0xcc;

(int, int)? jpegSize(Uint8List bytes) {
  final length = bytes.length;
  if (length < 4 ||
      bytes[0] != 0xff ||
      bytes[1] != 0xd8 ||
      bytes[length - 2] != 0xff ||
      bytes[length - 1] != 0xd9) {
    return null;
  }

  // Skip metadata segments and read the encoded dimensions before the first
  // scan. Flutter validates the compressed scan data when it decodes the image.
  final header = ByteData.sublistView(bytes);
  var offset = 2;
  (int, int)? size;
  while (offset + 3 < length && bytes[offset] == 0xff) {
    do {
      offset++;
    } while (offset + 2 < length && bytes[offset] == 0xff);
    if (offset + 2 >= length) return null;

    final marker = bytes[offset++];
    final segmentLength = header.getUint16(offset);
    if (segmentLength < 2 || offset + segmentLength > length - 2) {
      return null;
    }

    if (_isJpegFrame(marker)) {
      if (size != null || segmentLength < 11) return null;
      final components = bytes[offset + 7];
      final height = header.getUint16(offset + 3);
      final width = header.getUint16(offset + 5);
      if (components == 0 ||
          segmentLength != 8 + 3 * components ||
          width == 0 ||
          height == 0) {
        return null;
      }
      size = (width, height);
    }
    if (marker == 0xda) return segmentLength >= 8 ? size : null;
    offset += segmentLength;
  }
  return null;
}

/// Read the canvas dimensions without allocating a decoded pixel buffer.
/// The first chunk identifies lossy, lossless or extended WebP respectively.
(int, int)? webpSize(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  if (bytes.length < 25 ||
      data.getUint32(0) != 0x52494646 || // RIFF
      data.getUint32(8) != 0x57454250 || // WEBP
      data.getUint32(4, Endian.little) + 8 > bytes.length) {
    return null;
  }
  final size = data.getUint32(16, Endian.little);
  if (size + 20 > bytes.length) return null;
  int uint24(int start) =>
      data.getUint16(start, Endian.little) + (bytes[start + 2] << 16);
  switch (data.getUint32(12)) {
    case 0x56503820: // VP8
      if (size < 10 || uint24(23) != 0x2a019d) return null;
      final width = data.getUint16(26, Endian.little) & 0x3fff;
      final height = data.getUint16(28, Endian.little) & 0x3fff;
      return width > 0 && height > 0 ? (width, height) : null;
    case 0x5650384c: // VP8L
      if (size < 5 || bytes[20] != 0x2f) return null;
      final packed = data.getUint32(21, Endian.little);
      return ((packed & 0x3fff) + 1, ((packed >> 14) & 0x3fff) + 1);
    case 0x56503858: // VP8X
      if (size != 10) return null;
      return (uint24(24) + 1, uint24(27) + 1);
    default:
      return null;
  }
}
