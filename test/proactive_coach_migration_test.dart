import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File(
    'supabase/migrations/202609230001_create_proactive_coach_interventions_v1.sql',
  ).readAsStringSync();

  test('proactive Coach persistence is owner scoped and deduplicated', () {
    expect(sql, contains('enable row level security'));
    expect(sql, contains('(select auth.uid()) = user_id'));
    expect(sql, contains('unique (user_id, dedupe_fingerprint)'));
    expect(sql, contains('expires_at'));
    expect(sql, contains("'dismissed', 'resolved', 'expired'"));
    expect(sql, contains('evidence jsonb'));
    expect(sql, contains('source_pattern_fingerprints'));
  });
}
