import 'dart:typed_data';

/// Supported meal-photo formats. Detection uses file signatures (magic bytes).
enum MealImageFormat { jpeg, png, webp }

extension MealImageFormatMime on MealImageFormat {
  String get mimeType => switch (this) {
    MealImageFormat.jpeg => 'image/jpeg',
    MealImageFormat.png => 'image/png',
    MealImageFormat.webp => 'image/webp',
  };

  String get extension => switch (this) {
    MealImageFormat.jpeg => 'jpg',
    MealImageFormat.png => 'png',
    MealImageFormat.webp => 'webp',
  };
}

/// Removes EXIF (including GPS), XMP, IPTC, comments and text chunks from
/// JPEG, PNG and WebP images without re-encoding pixels (ADR 0017).
///
/// The same rules run again server-side in
/// `supabase/functions/_shared/image.ts`.
class ImageMetadataStripper {
  const ImageMetadataStripper._();

  static MealImageFormat? detect(Uint8List bytes) {
    if (bytes.length >= 3 &&
        bytes[0] == 0xff &&
        bytes[1] == 0xd8 &&
        bytes[2] == 0xff) {
      return MealImageFormat.jpeg;
    }
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4e &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0d &&
        bytes[5] == 0x0a &&
        bytes[6] == 0x1a &&
        bytes[7] == 0x0a) {
      return MealImageFormat.png;
    }
    if (bytes.length >= 12 &&
        _ascii(bytes, 0, 4) == 'RIFF' &&
        _ascii(bytes, 8, 4) == 'WEBP') {
      return MealImageFormat.webp;
    }
    return null;
  }

  /// Returns stripped bytes, or `null` when the image is not a supported,
  /// well-formed JPEG/PNG/WebP (callers must then reject the photo).
  static Uint8List? strip(Uint8List bytes) {
    return switch (detect(bytes)) {
      MealImageFormat.jpeg => _stripJpeg(bytes),
      MealImageFormat.png => _stripPng(bytes),
      MealImageFormat.webp => _stripWebp(bytes),
      null => null,
    };
  }

  static const Set<int> _jpegStripMarkers = {
    0xe1, // APP1: EXIF / XMP (GPS)
    0xe3, 0xe4, 0xe5, 0xe6, 0xe7, 0xe8, 0xe9, 0xea, 0xeb, 0xec,
    0xed, // APP13: IPTC
    0xef,
    0xfe, // COM
  };

  static const Set<String> _pngStripChunks = {
    'eXIf',
    'tEXt',
    'zTXt',
    'iTXt',
    'tIME',
  };

  static const Set<String> _webpStripChunks = {'EXIF', 'XMP '};

  static String _ascii(Uint8List b, int offset, int length) {
    if (offset + length > b.length) return '';
    return String.fromCharCodes(b.sublist(offset, offset + length));
  }

  static int _u16be(Uint8List b, int o) => (b[o] << 8) | b[o + 1];

  static int _u32be(Uint8List b, int o) =>
      (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];

  static int _u32le(Uint8List b, int o) =>
      b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24);

  static Uint8List? _stripJpeg(Uint8List b) {
    final out = BytesBuilder(copy: false)..add(b.sublist(0, 2));
    var o = 2;
    while (o + 4 <= b.length) {
      if (b[o] != 0xff) return null;
      final marker = b[o + 1];
      if (marker == 0xff) {
        o += 1;
        continue;
      }
      if (marker == 0xda) {
        out.add(b.sublist(o));
        return out.toBytes();
      }
      if ((marker >= 0xd0 && marker <= 0xd7) || marker == 0x01) {
        out.add(b.sublist(o, o + 2));
        o += 2;
        continue;
      }
      if (marker == 0xd9) {
        out.add(b.sublist(o, o + 2));
        return out.toBytes();
      }
      final length = _u16be(b, o + 2);
      if (length < 2 || o + 2 + length > b.length) return null;
      if (!_jpegStripMarkers.contains(marker)) {
        out.add(b.sublist(o, o + 2 + length));
      }
      o += 2 + length;
    }
    return null;
  }

  static Uint8List? _stripPng(Uint8List b) {
    final out = BytesBuilder(copy: false)..add(b.sublist(0, 8));
    var o = 8;
    while (o + 12 <= b.length) {
      final length = _u32be(b, o);
      final type = _ascii(b, o + 4, 4);
      final end = o + 12 + length;
      if (length < 0 || end > b.length) return null;
      if (!_pngStripChunks.contains(type)) out.add(b.sublist(o, end));
      o = end;
      if (type == 'IEND') return out.toBytes();
    }
    return null;
  }

  static Uint8List? _stripWebp(Uint8List b) {
    if (b.length < 12) return null;
    final chunks = <Uint8List>[];
    var o = 12;
    var vp8xIndex = -1;
    while (o + 8 <= b.length) {
      final type = _ascii(b, o, 4);
      final size = _u32le(b, o + 4);
      final padded = size + (size % 2);
      final end = o + 8 + padded;
      if (size < 0 || end > b.length) return null;
      if (!_webpStripChunks.contains(type)) {
        final copy = Uint8List.fromList(b.sublist(o, end));
        if (type == 'VP8X') vp8xIndex = chunks.length;
        chunks.add(copy);
      }
      o = end;
    }
    if (o != b.length) return null;
    if (vp8xIndex >= 0) {
      chunks[vp8xIndex][8] = chunks[vp8xIndex][8] & ~0x0c;
    }
    final body = BytesBuilder(copy: false);
    for (final chunk in chunks) {
      body.add(chunk);
    }
    final bodyBytes = body.toBytes();
    final riffSize = bodyBytes.length + 4;
    final header = Uint8List(12)
      ..setRange(0, 4, b.sublist(0, 4))
      ..[4] = riffSize & 0xff
      ..[5] = (riffSize >> 8) & 0xff
      ..[6] = (riffSize >> 16) & 0xff
      ..[7] = (riffSize >> 24) & 0xff
      ..setRange(8, 12, b.sublist(8, 12));
    return (BytesBuilder(copy: false)
          ..add(header)
          ..add(bodyBytes))
        .toBytes();
  }
}
