import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:future_project/config/meal_photo_config.dart';
import 'package:future_project/services/ai_service.dart';
import 'package:future_project/services/image_metadata_stripper.dart';
import 'package:future_project/services/meal_service.dart';
import 'package:future_project/services/temporary_image_cleanup.dart';

List<int> _segment(int marker, List<int> data) => [
  0xff,
  marker,
  ((data.length + 2) >> 8) & 0xff,
  (data.length + 2) & 0xff,
  ...data,
];

Uint8List _jpegWithGps() {
  return Uint8List.fromList([
    0xff, 0xd8,
    ..._segment(0xe0, [0x4a, 0x46, 0x49, 0x46, 0, 1, 1, 0, 0, 1, 0, 1, 0, 0]),
    ..._segment(0xe1, utf8.encode('Exif\u0000\u0000GPSLatitude=43.65')),
    ..._segment(0xfe, utf8.encode('private comment')),
    ..._segment(0xc0, [8, 0x02, 0x58, 0x03, 0x20, 1, 1, 0x11, 0]),
    ..._segment(0xda, [1, 1, 0, 0, 0x3f, 0]),
    0x12, 0x34, 0xff, 0xd9,
  ]);
}

Uint8List _pngChunk(String type, List<int> data) {
  final out = BytesBuilder()
    ..add([
      (data.length >> 24) & 0xff,
      (data.length >> 16) & 0xff,
      (data.length >> 8) & 0xff,
      data.length & 0xff,
    ])
    ..add(ascii.encode(type))
    ..add(data)
    ..add([0, 0, 0, 0]);
  return out.toBytes();
}

Uint8List _pngWithText() {
  final out = BytesBuilder()
    ..add([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])
    ..add(_pngChunk('IHDR', [0, 0, 2, 128, 0, 0, 1, 224, 8, 2, 0, 0, 0]))
    ..add(_pngChunk('tEXt', utf8.encode('Location=43.6,-79.3')))
    ..add(_pngChunk('eXIf', utf8.encode('GPSLatitude')))
    ..add(_pngChunk('IDAT', [1, 2, 3]))
    ..add(_pngChunk('IEND', []));
  return out.toBytes();
}

Uint8List _webpWithExif() {
  Uint8List chunk(String type, List<int> data) {
    final padded = data.length.isOdd ? [...data, 0] : data;
    return (BytesBuilder()
          ..add(ascii.encode(type))
          ..add([
            data.length & 0xff,
            (data.length >> 8) & 0xff,
            (data.length >> 16) & 0xff,
            (data.length >> 24) & 0xff,
          ])
          ..add(padded))
        .toBytes();
  }

  final vp8x = chunk('VP8X', [0x0c, 0, 0, 0, 99, 0, 0, 99, 0, 0]);
  final image = chunk('VP8L', [0x2f, 1, 2, 3]);
  final exif = chunk('EXIF', utf8.encode('GPSLatitude=1'));
  final body = BytesBuilder()
    ..add(ascii.encode('WEBP'))
    ..add(vp8x)
    ..add(image)
    ..add(exif);
  final bodyBytes = body.toBytes();
  final size = bodyBytes.length;
  return (BytesBuilder()
        ..add(ascii.encode('RIFF'))
        ..add([size & 0xff, (size >> 8) & 0xff, (size >> 16) & 0xff, (size >> 24) & 0xff])
        ..add(bodyBytes))
      .toBytes();
}

void main() {
  group('ImageMetadataStripper', () {
    test('removes JPEG EXIF/GPS and comments but keeps image segments', () {
      final input = _jpegWithGps();
      final output = ImageMetadataStripper.strip(input)!;
      final text = latin1.decode(output);
      expect(ImageMetadataStripper.detect(output), MealImageFormat.jpeg);
      expect(text.contains('GPSLatitude'), isFalse);
      expect(text.contains('private comment'), isFalse);
      expect(text.contains('JFIF'), isTrue);
      expect(output.last, 0xd9);
    });

    test('removes PNG text and eXIf chunks', () {
      final output = ImageMetadataStripper.strip(_pngWithText())!;
      final text = latin1.decode(output);
      expect(text.contains('Location='), isFalse);
      expect(text.contains('GPSLatitude'), isFalse);
      expect(text.contains('IHDR'), isTrue);
      expect(text.contains('IEND'), isTrue);
    });

    test('removes WebP EXIF chunk, clears flags and fixes RIFF size', () {
      final output = ImageMetadataStripper.strip(_webpWithExif())!;
      expect(latin1.decode(output).contains('GPSLatitude'), isFalse);
      final riffSize = output[4] | (output[5] << 8) | (output[6] << 16) | (output[7] << 24);
      expect(riffSize, output.length - 8);
      expect(output[20] & 0x0c, 0);
    });

    test('rejects unsupported or malformed images', () {
      expect(ImageMetadataStripper.strip(Uint8List.fromList(utf8.encode('<svg></svg>'))), isNull);
      expect(ImageMetadataStripper.strip(Uint8List.fromList([0xff, 0xd8, 0xff, 0xe1, 0xff, 0xff])), isNull);
      expect(ImageMetadataStripper.strip(Uint8List(0)), isNull);
    });
  });

  group('TemporaryImageCleanup path guard', () {
    test('only allows files strictly inside the temporary directory', () {
      expect(TemporaryImageCleanup.isInsideDirectory('/data/cache/img.jpg', '/data/cache'), isTrue);
      expect(TemporaryImageCleanup.isInsideDirectory('/data/cache', '/data/cache'), isFalse);
      expect(TemporaryImageCleanup.isInsideDirectory('/data/cache/../photos/a.jpg', '/data/cache'), isFalse);
      expect(TemporaryImageCleanup.isInsideDirectory('/data/cachefoo/a.jpg', '/data/cache'), isFalse);
      expect(TemporaryImageCleanup.isInsideDirectory(r'C:\Users\me\Pictures\a.jpg', r'C:\Users\me\AppData\Local\Temp'), isFalse);
    });
  });

  group('MealService private paths', () {
    test('distinguishes legacy public URLs from owned private paths', () {
      expect(MealService.isLegacyPublicUrl('https://x.supabase.co/storage/v1/object/public/meal-images/a.jpg'), isTrue);
      expect(MealService.isPrivateObjectPath('uploads/u1/1.jpg', 'u1'), isTrue);
      expect(MealService.isPrivateObjectPath('uploads/u2/1.jpg', 'u1'), isFalse);
      expect(MealService.isPrivateObjectPath('uploads/u1/../u2/1.jpg', 'u1'), isFalse);
      expect(MealService.isPrivateObjectPath('', 'u1'), isFalse);
    });

    test('photo storage stays disabled and signed URLs are short-lived', () {
      expect(MealPhotoConfig.storeMealPhotos, isFalse);
      expect(MealPhotoConfig.signedUrlSeconds, 300);
    });
  });

  group('AIService authentication', () {
    test('refuses to call the function without a user session', () async {
      final service = AIService(accessToken: () => null);
      await expectLater(
        service.analyzeMeal(imageBytes: Uint8List(4), mimeType: 'image/jpeg'),
        throwsA(isA<AIServiceException>().having((e) => e.statusCode, 'statusCode', 401)),
      );
    });

    test('source never sends the anon key as the Bearer token or uses public URLs', () {
      final ai = File('lib/services/ai_service.dart').readAsStringSync();
      expect(ai.contains("'Bearer \${SupabaseConfig.anonKey}'"), isFalse);
      expect(ai.contains(r"'Bearer $accessToken'"), isTrue);
      expect(ai.contains('_maxAttempts = 1'), isTrue);

      final meal = File('lib/services/meal_service.dart').readAsStringSync();
      expect(meal.contains('getPublicUrl'), isFalse);
      expect(meal.contains('createSignedUrl'), isTrue);

      final scanner = File('lib/screens/calorie_scanner_screen.dart').readAsStringSync();
      expect(scanner.contains('ImageMetadataStripper.strip'), isTrue);
      expect(scanner.contains('MealPhotoConfig.storeMealPhotos'), isTrue);
    });
  });
}
