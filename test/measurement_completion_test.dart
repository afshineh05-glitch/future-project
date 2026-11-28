import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:future_project/screens/dashboard_screen.dart';
import 'package:future_project/services/measurement_completion_service.dart';
import 'package:future_project/theme/app_theme.dart';

class _MemoryStore implements MeasurementCompletionStore {
  final Map<String, Map<String, dynamic>> rows = {};
  int deadlineWrites = 0;

  @override
  Future<Map<String, dynamic>?> read(String userId) async => rows[userId];

  @override
  Future<Map<String, dynamic>> startDeadline(
    String userId,
    DateTime deadline,
  ) async {
    deadlineWrites++;
    final row = <String, dynamic>{
      'measurements_skipped_at': deadline
          .subtract(MeasurementCompletionService.completionWindow)
          .toIso8601String(),
      'measurements_due_at': deadline.toIso8601String(),
      'measurements_completed_at': null,
    };
    rows[userId] = row;
    return row;
  }
}

void main() {
  final skippedAt = DateTime.utc(2026, 11, 13, 12);

  test('recognizes an older Foundation schema without measurement columns', () {
    expect(
      isMissingMeasurementBackend(
        const PostgrestException(
          message:
              "Could not find the 'measurements_due_at' column of 'user_foundations'",
          code: 'PGRST204',
        ),
      ),
      isTrue,
    );
  });

  test(
    'first skip starts one seven-day deadline and repeated skips preserve it',
    () async {
      final store = _MemoryStore();
      final service = MeasurementCompletionService(
        store: store,
        now: () => skippedAt,
      );

      final first = await service.skip('user-1');
      final second = await service.skip('user-1');

      expect(first.deadline, skippedAt.add(const Duration(days: 7)));
      expect(second.deadline, first.deadline);
      expect(store.deadlineWrites, 1);
    },
  );

  test('persisted deadline is identical in a new service instance', () async {
    final store = _MemoryStore();
    await MeasurementCompletionService(
      store: store,
      now: () => skippedAt,
    ).skip('user-1');

    final reloaded = await MeasurementCompletionService(
      store: store,
      now: () => skippedAt.add(const Duration(days: 2)),
    ).load('user-1');

    expect(reloaded.remainingDaysAt(skippedAt.add(const Duration(days: 2))), 5);
    expect(reloaded.deadline, skippedAt.add(const Duration(days: 7)));
  });

  test(
    'deadline expires at seven days without blocking general app access',
    () {
      final status = MeasurementCompletionStatus(
        skippedAt: skippedAt,
        deadline: skippedAt.add(const Duration(days: 7)),
        completed: false,
      );

      expect(
        status.isExpiredAt(skippedAt.add(const Duration(days: 6))),
        isFalse,
      );
      expect(
        status.isExpiredAt(skippedAt.add(const Duration(days: 7))),
        isTrue,
      );
      expect(status.remainingDaysAt(skippedAt.add(const Duration(days: 7))), 0);
    },
  );

  testWidgets('dashboard reminder shows remaining days and Complete Now', (
    tester,
  ) async {
    var completedNow = false;
    final status = MeasurementCompletionStatus(
      skippedAt: skippedAt,
      deadline: skippedAt.add(const Duration(days: 7)),
      completed: false,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: MeasurementReminderBanner(
            status: status,
            now: skippedAt.add(const Duration(days: 2)),
            onComplete: () => completedNow = true,
          ),
        ),
      ),
    );

    expect(find.text('5 days left to add your measurements.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('complete-measurements-now')));
    expect(completedNow, isTrue);
  });

  testWidgets('completed measurements remove the dashboard reminder', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: DashboardPresentation(
          onCoach: () {},
          onWearables: () {},
          onVision: () {},
          onCalorieMagnifier: () {},
          onSignOut: () {},
          measurementStatus: MeasurementCompletionStatus(
            skippedAt: skippedAt,
            deadline: skippedAt.add(const Duration(days: 7)),
            completed: true,
          ),
          onCompleteMeasurements: () {},
        ),
      ),
    );

    expect(find.byKey(const Key('measurement-reminder')), findsNothing);
  });
}
