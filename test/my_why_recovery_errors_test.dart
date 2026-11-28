import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:future_project/services/my_why_recovery_key_service.dart';

void main() {
  test('server recovery error codes map to safe user messages', () {
    final reauth = SupabaseMyWhyRecoveryKeyApi.recoveryExceptionFor(401, {
      'code': 'reauthentication_required',
    });
    expect(reauth.message, contains('sign in again'));

    final missing = SupabaseMyWhyRecoveryKeyApi.recoveryExceptionFor(409, {
      'code': 'recovery_envelope_missing',
    });
    expect(missing.message, contains('was not changed'));

    final unknown = SupabaseMyWhyRecoveryKeyApi.recoveryExceptionFor(500, 'raw');
    expect(unknown.message, contains('temporarily unavailable'));
    expect(unknown.message.contains('raw'), isFalse);
  });

  test('client confirmation token matches the server handler', () {
    final handler = File(
      'supabase/functions/my-why-recovery-key/handler.ts',
    ).readAsStringSync();
    expect(
      handler,
      contains(
        'DELETE_CONFIRMATION = "${SupabaseMyWhyRecoveryKeyApi.deleteConfirmation}"',
      ),
    );
    final client = File(
      'lib/services/my_why_recovery_key_service.dart',
    ).readAsStringSync();
    expect(client, contains("'confirm': deleteConfirmation"));
  });
}
