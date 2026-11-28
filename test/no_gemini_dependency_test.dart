import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guard for ADR 0021 / ADR 0028: MuscleUp v1 (Canada) uses OpenAI exclusively.
/// No Gemini SDK, endpoint, credential name or client config may return to the
/// active app or backend source.
void main() {
  final forbidden = RegExp(
    r'gemini|generativelanguage|x-goog-api-key|google_generative_ai|'
    r'GoogleGenerativeAI|@google/genai|firebase_vertexai|firebase_ai',
    caseSensitive: false,
  );

  const scannedRoots = ['lib', 'supabase/functions', 'web', 'tool', 'tools'];
  const scannedFiles = ['pubspec.yaml', 'pubspec.lock'];
  const textExtensions = {
    '.dart', '.ts', '.js', '.json', '.yaml', '.yml', '.html', '.sql', '.toml',
    '.env', '.md',
  };

  bool isText(String path) =>
      textExtensions.any((extension) => path.toLowerCase().endsWith(extension));

  Iterable<File> sourceFiles() sync* {
    for (final root in scannedRoots) {
      final directory = Directory(root);
      if (!directory.existsSync()) continue;
      for (final entity in directory.listSync(recursive: true)) {
        if (entity is File && isText(entity.path)) yield entity;
      }
    }
    for (final path in scannedFiles) {
      final file = File(path);
      if (file.existsSync()) yield file;
    }
  }

  test('active source has no Gemini dependency, endpoint or credential', () {
    final offenders = <String>[];
    for (final file in sourceFiles()) {
      final lines = file.readAsLinesSync();
      for (var index = 0; index < lines.length; index++) {
        if (forbidden.hasMatch(lines[index])) {
          // Report location only; never echo the line (it could hold a secret).
          offenders.add('${file.path}:${index + 1}');
        }
      }
    }
    expect(offenders, isEmpty,
        reason: 'Gemini is prohibited in MuscleUp v1 (ADR 0028).');
  });

  test('client Gemini config file stays removed', () {
    expect(File('lib/config/gemini_config.dart').existsSync(), isFalse);
  });
}
