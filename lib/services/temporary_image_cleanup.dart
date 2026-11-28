import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Best-effort removal of picker copies of meal photos after analysis
/// (ADR 0017).
///
/// Only deletes files that are inside the app's temporary/cache directory on
/// Android or iOS. On Windows, macOS, Linux and web the picker can return the
/// user's ORIGINAL file, so nothing is ever deleted there.
class TemporaryImageCleanup {
  const TemporaryImageCleanup._();

  static Future<void> deletePickerCopy(String? path) async {
    if (kIsWeb || path == null || path.isEmpty) return;
    if (!(Platform.isAndroid || Platform.isIOS)) return;
    try {
      final tempDir = (await getTemporaryDirectory()).absolute.path;
      final target = File(path).absolute.path;
      if (!isInsideDirectory(target, tempDir)) return;
      final file = File(target);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Never log private file paths; cleanup is best effort.
    }
  }

  /// True when [target] is strictly inside [directory]. Rejects `..` segments
  /// so a crafted path cannot escape the temporary directory.
  @visibleForTesting
  static bool isInsideDirectory(String target, String directory) {
    String normalize(String value) {
      var v = value.replaceAll('\\', '/');
      while (v.contains('//')) {
        v = v.replaceAll('//', '/');
      }
      if (v.length > 1 && v.endsWith('/')) v = v.substring(0, v.length - 1);
      return v;
    }

    final t = normalize(target);
    final d = normalize(directory);
    if (t.split('/').contains('..') || d.isEmpty) return false;
    return t.length > d.length + 1 && t.startsWith('$d/');
  }
}
