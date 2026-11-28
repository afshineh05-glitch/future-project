import 'package:flutter_test/flutter_test.dart';
import 'package:future_project/models/behavior_pattern.dart';
import 'package:future_project/models/coach_daily_decision.dart';
import 'package:future_project/models/body_progress.dart';
import 'package:future_project/models/daily_activity_state.dart';
import 'package:future_project/models/proactive_coach.dart';
import 'package:future_project/models/recovery_context.dart';
import 'package:future_project/models/today_mission.dart';
import 'package:future_project/models/unified_coach_context.dart';
import 'package:future_project/models/weekly_coach_plan.dart';
import 'package:future_project/services/proactive_coach_engine.dart';
import 'package:future_project/services/proactive_coach_service.dart';
import 'package:future_project/services/unified_coach_context_engine.dart';

const engine = ProactiveCoachEngine();
final mondayEvening = DateTime(2026, 9, 21, 19);

BehaviorPattern pattern(
  BehaviorPatternType type, {
  BehaviorPatternConfidence confidence = BehaviorPatternConfidence.established,
  BehaviorPatternDirection direction = BehaviorPatternDirection.positive,
  List<String> evidence = const ['weekday:1', 'observations:6'],
}) => BehaviorPattern(
  fingerprint: 'v1:${type.name}:weekday:1',
  type: type,
  direction: direction,
  confidenceBand: confidence,
  observations: 6,
  evidence: evidence,
  windowStart: mondayEvening.subtract(const Duration(days: 41)),
  windowEnd: mondayEvening,
  coachHint: 'Verified pattern context.',
);

DailyActivityState state({
  bool workoutCompleted = false,
  bool nutritionCompleted = false,
  bool workoutAvailable = true,
  bool nutritionAvailable = true,
}) => DailyActivityState(
  localDate: DateTime(2026, 9, 21),
  activities: [
    if (workoutCompleted)
      DailyActivityRecord(
        localDate: DateTime(2026, 9, 21),
        activityIdentity: 'workout:1',
        type: DailyActivityType.workout,
        status: DailyActivityStatus.completed,
        sourceTable: 'workout_sessions',
      ),
    if (nutritionCompleted)
      DailyActivityRecord(
        localDate: DateTime(2026, 9, 21),
        activityIdentity: 'nutrition:daily',
        type: DailyActivityType.nutrition,
        status: DailyActivityStatus.completed,
        sourceTable: 'nutrition_food_logs',
      ),
  ],
  coverage: DailyActivityCoverage(
    workoutAvailable: workoutAvailable,
    nutritionAvailable: nutritionAvailable,
    reflectionAvailable: false,
    weeklyMissionAvailable: true,
    dailyDecisionAvailable: true,
    visionAvailable: false,
  ),
  generatedAt: mondayEvening,
);

RecoveryContext recovery(RecoveryContextState value) => RecoveryContext(
  overallState: value,
  sleepContext: const RecoveryMetricContext(
    state: RecoveryContextState.normal,
    baselineDays: 7,
    evidence: [],
  ),
  restingHeartRateContext: const RecoveryMetricContext(
    state: RecoveryContextState.normal,
    baselineDays: 7,
    evidence: [],
  ),
  recentActivityContext: const RecoveryMetricContext(
    state: RecoveryContextState.normal,
    baselineDays: 7,
    evidence: [],
  ),
  recentWorkoutContext: const RecoveryWorkoutContext(
    state: RecoveryContextState.normal,
    completedSessionsLast7Days: 2,
    evidence: [],
  ),
  dataCoverage: const RecoveryDataCoverage(
    wearableDays: 7,
    comparableComponents: 3,
    availableComponents: 3,
  ),
  evidence: const [],
  generatedAt: mondayEvening,
);

WeeklyCoachPlan weekly() => WeeklyCoachPlan(
  weekStart: DateTime(2026, 9, 21),
  weekEnd: DateTime(2026, 9, 27),
  shortRetrospective: '',
  biggestWin: '',
  mainLimitingFactor: '',
  missionType: WeeklyMissionType.improveWorkoutConsistency,
  missionTitle: 'Keep the existing consistency priority',
  missionReason: '',
  actionItems: const ['Use the existing training window.'],
  motivationContext: '',
  previousMissionOutcome: WeeklyMissionOutcome.unchanged,
  followUpMessage: '',
  dataCoverage: const WeeklyCoachDataCoverage(
    wearableDays: 0,
    workoutSourceAvailable: true,
  ),
  evidence: const ['verified_weekly_priority'],
  generatedAt: mondayEvening,
);

TodayMission dailyMission() => const TodayMission(
  title: 'Authoritative mission',
  action: 'Keep the lighter session.',
  reason: 'Persisted choice.',
  alreadyCompleted: false,
  sourcePriority: UnifiedCoachPrimaryState.dailyDecision,
  evidence: ['lighter_session_decision'],
);

ProactiveCoachInput input({
  DateTime? now,
  List<BehaviorPattern> patterns = const [],
  DailyActivityState? activity,
  RecoveryContext? recoveryContext,
  CoachDecision? dailyDecision,
  bool pain = false,
  bool fatigue = false,
  TodayMission? mission,
  WeeklyCoachPlan? weeklyPlan,
  BodyProgressCoachEvidence? body,
  List<ProactiveCoachSignal> recent = const [],
}) => ProactiveCoachInput(
  userId: 'user-1',
  now: now ?? mondayEvening,
  patterns: patterns,
  dailyActivityState: activity ?? state(),
  recoveryContext: recoveryContext,
  dailyDecision: dailyDecision,
  userReportedPain: pain,
  userReportedFatigue: fatigue,
  todayMission: mission,
  weeklyPlan: weeklyPlan,
  bodyProgressEvidence: body,
  recentSignals: recent,
);

class ThrowingStore implements ProactiveCoachStore {
  @override
  String? get currentUserId => 'user-1';
  @override
  Future<List<ProactiveCoachSignal>> loadCurrent(DateTime now) =>
      throw StateError('optional source unavailable');
  @override
  Future<ProactiveCoachSignal> upsert(ProactiveCoachSignal signal) =>
      throw StateError('optional persistence unavailable');
  @override
  Future<void> updateStatus(
    String dedupeFingerprint,
    ProactiveCoachStatus status,
    DateTime changedAt,
  ) => throw StateError('optional status unavailable');
}

void main() {
  test('strong weekday does not trigger missed routine too early', () {
    final result = engine.evaluate(
      input(
        now: DateTime(2026, 9, 21, 10),
        patterns: [pattern(BehaviorPatternType.strongTrainingWeekday)],
      ),
    );
    expect(result.primaryIntervention, isNull);
    expect(
      result.diagnostics.map((d) => d.reason),
      contains('too_early_or_source_unavailable'),
    );
  });

  test('meaningful missed routine can trigger after the time gate', () {
    final result = engine.evaluate(
      input(patterns: [pattern(BehaviorPatternType.strongTrainingWeekday)]),
    );
    expect(result.primaryIntervention?.signalType, 'missedRoutineRisk');
  });

  test('one missed event without learned evidence does not trigger', () {
    expect(engine.evaluate(input()).primaryIntervention, isNull);
  });

  test('verified return after gap produces sustainable re-entry signal', () {
    final result = engine.evaluate(
      input(
        patterns: [pattern(BehaviorPatternType.returnAfterGap)],
        activity: state(workoutCompleted: true),
      ),
    );
    expect(result.primaryIntervention?.signalType, 'returnAfterGap');
    expect(
      result.primaryIntervention?.fallbackCopy.recommendedAction,
      contains('sustainable'),
    );
  });

  test('repeated shortened workouts map to existing adjustment action', () {
    final result = engine.evaluate(
      input(patterns: [pattern(BehaviorPatternType.shortenedWorkouts)]),
    );
    expect(result.primaryIntervention?.signalType, 'repeatedShortenedWorkouts');
    expect(
      result.primaryIntervention?.recommendedCoachAction,
      ProactiveCoachAction.useShorterWorkoutOption,
    );
  });

  test(
    'established nutrition rhythm triggers only late with verified coverage',
    () {
      final result = engine.evaluate(
        input(
          now: DateTime(2026, 9, 21, 20),
          patterns: [pattern(BehaviorPatternType.nutritionRhythm)],
        ),
      );
      expect(result.primaryIntervention?.signalType, 'nutritionRhythm');
    },
  );

  test('positive strong routine requires verified completion', () {
    final result = engine.evaluate(
      input(
        patterns: [pattern(BehaviorPatternType.consistentRoutine)],
        activity: state(workoutCompleted: true),
      ),
    );
    expect(result.primaryIntervention?.signalType, 'strongRoutine');
  });

  test('recovery-linked adherence is relevant only with recovery context', () {
    final learned = pattern(BehaviorPatternType.recoveryLinkedAdherence);
    expect(
      engine.evaluate(input(patterns: [learned])).primaryIntervention,
      isNull,
    );
    expect(
      engine
          .evaluate(
            input(
              patterns: [learned],
              recoveryContext: recovery(RecoveryContextState.normal),
            ),
          )
          .primaryIntervention
          ?.signalType,
      'recoveryAdherenceRelationship',
    );
  });

  test('pain overrides proactive training suggestion', () {
    final result = engine.evaluate(
      input(
        patterns: [pattern(BehaviorPatternType.shortenedWorkouts)],
        pain: true,
      ),
    );
    expect(result.primaryIntervention, isNull);
    expect(
      result.diagnostics.map((d) => d.reason),
      contains('pain_precedence'),
    );
  });

  test('fatigue overrides optimization', () {
    final result = engine.evaluate(
      input(
        patterns: [pattern(BehaviorPatternType.consistentRoutine)],
        activity: state(workoutCompleted: true),
        fatigue: true,
      ),
    );
    expect(result.primaryIntervention, isNull);
    expect(
      result.diagnostics.map((d) => d.reason),
      contains('fatigue_precedence'),
    );
  });

  test('recovery caution overrides proactive guidance', () {
    final result = engine.evaluate(
      input(
        patterns: [pattern(BehaviorPatternType.shortenedWorkouts)],
        recoveryContext: recovery(RecoveryContextState.caution),
      ),
    );
    expect(result.primaryIntervention, isNull);
    expect(
      result.diagnostics.map((d) => d.reason),
      contains('recovery_precedence'),
    );
  });

  test(
    'Today Mission and persisted daily decision precedence are preserved',
    () {
      final result = engine.evaluate(
        input(
          patterns: [pattern(BehaviorPatternType.shortenedWorkouts)],
          dailyDecision: CoachDecision.lighterSession,
          mission: dailyMission(),
        ),
      );
      expect(result.primaryIntervention, isNull);
      expect(dailyMission().action, 'Keep the lighter session.');
    },
  );

  test('Weekly Mission drift prompts review without replacement', () {
    final plan = weekly();
    final result = engine.evaluate(
      input(
        patterns: [
          pattern(
            BehaviorPatternType.missedTrainingWeekday,
            direction: BehaviorPatternDirection.negative,
          ),
        ],
        weeklyPlan: plan,
      ),
    );
    expect(result.primaryIntervention?.signalType, 'weeklyPriorityDrift');
    expect(
      result.primaryIntervention?.relatedWeeklyPriority,
      plan.missionTitle,
    );
    expect(plan.actionItems, ['Use the existing training window.']);
  });

  test('duplicate equivalent signal is suppressed on the same day', () {
    final first = engine
        .evaluate(
          input(patterns: [pattern(BehaviorPatternType.shortenedWorkouts)]),
        )
        .primaryIntervention!;
    final second = engine.evaluate(
      input(
        patterns: [pattern(BehaviorPatternType.shortenedWorkouts)],
        recent: [first],
      ),
    );
    expect(second.primaryIntervention, isNull);
    expect(second.diagnostics.map((d) => d.reason), contains('duplicate'));
  });

  test('stale signal expires and fresh evidence can surface again', () {
    final first = engine
        .evaluate(
          input(patterns: [pattern(BehaviorPatternType.shortenedWorkouts)]),
        )
        .primaryIntervention!;
    final tomorrow = DateTime(2026, 9, 22, 19);
    final result = engine.evaluate(
      input(
        now: tomorrow,
        patterns: [pattern(BehaviorPatternType.shortenedWorkouts)],
        recent: [first],
      ),
    );
    expect(result.primaryIntervention, isNotNull);
  });

  test('resolved signal is not repeatedly shown', () {
    final first = engine
        .evaluate(
          input(patterns: [pattern(BehaviorPatternType.shortenedWorkouts)]),
        )
        .primaryIntervention!;
    final resolved = ProactiveCoachSignal(
      signalType: first.signalType,
      userId: first.userId,
      detectedAt: first.detectedAt,
      localDate: first.localDate,
      priority: first.priority,
      confidenceBand: first.confidenceBand,
      evidence: first.evidence,
      sourcePatternFingerprints: first.sourcePatternFingerprints,
      expiresAt: first.expiresAt,
      dedupeFingerprint: first.dedupeFingerprint,
      safetyClass: first.safetyClass,
      recommendedCoachAction: first.recommendedCoachAction,
      status: ProactiveCoachStatus.resolved,
      fallbackCopy: first.fallbackCopy,
    );
    final result = engine.evaluate(
      input(
        patterns: [pattern(BehaviorPatternType.shortenedWorkouts)],
        recent: [resolved],
      ),
    );
    expect(result.primaryIntervention, isNull);
    expect(result.diagnostics.map((d) => d.reason), contains('resolved'));
  });

  test('Body Progress signal requires caller material-change gate', () {
    final noise = BodyProgressCoachEvidence(
      checkId: 'check-1',
      checkedAt: mondayEvening,
      materiallyChangesGoalContext: false,
      evidence: const ['within_noise_band'],
    );
    expect(engine.evaluate(input(body: noise)).primaryIntervention, isNull);
    final material = BodyProgressCoachEvidence(
      checkId: 'check-2',
      checkedAt: mondayEvening,
      materiallyChangesGoalContext: true,
      evidence: const ['validated_material_change'],
    );
    expect(
      engine.evaluate(input(body: material)).primaryIntervention?.signalType,
      'bodyProgressContext',
    );
  });

  test('optional persistence source failure does not crash Coach', () async {
    final service = ProactiveCoachService(store: ThrowingStore());
    expect(await service.loadCurrentSafely(mondayEvening), isEmpty);
    final signal = engine
        .evaluate(
          input(patterns: [pattern(BehaviorPatternType.shortenedWorkouts)]),
        )
        .primaryIntervention!;
    expect(await service.saveSafely(signal), same(signal));
    await service.markSafely(signal, ProactiveCoachStatus.resolved);
  });

  test('AI wording failure uses deterministic fallback', () async {
    final signal = engine
        .evaluate(
          input(patterns: [pattern(BehaviorPatternType.shortenedWorkouts)]),
        )
        .primaryIntervention!;
    final wording = ProactiveCoachWordingService(
      aiWriter: (_) => throw StateError('AI unavailable'),
    );
    expect(await wording.compose(signal), same(signal.fallbackCopy));
  });

  test('only one primary intervention is selected', () {
    final result = engine.evaluate(
      input(
        patterns: [
          pattern(BehaviorPatternType.shortenedWorkouts),
          pattern(BehaviorPatternType.strongTrainingWeekday),
          pattern(BehaviorPatternType.nutritionRhythm),
        ],
      ),
    );
    expect(result.generatedSignals.length, greaterThan(1));
    expect(result.primaryIntervention, isNotNull);
    expect(
      result.diagnostics.map((d) => d.reason),
      contains('one_primary_limit'),
    );
  });
  test(
    'Unified Coach exposes proactive context without changing precedence',
    () {
      final signal = engine
          .evaluate(
            input(patterns: [pattern(BehaviorPatternType.shortenedWorkouts)]),
          )
          .primaryIntervention!;
      final plan = weekly();
      final context = const UnifiedCoachContextEngine().evaluate(
        UnifiedCoachContextInput(
          now: mondayEvening,
          weeklyPlan: plan,
          proactiveSignal: signal,
        ),
      );
      expect(context.activeProactiveSignal, same(signal));
      expect(context.dataCoverage.proactiveSignalAvailable, isTrue);
      expect(context.primaryState, UnifiedCoachPrimaryState.weeklyMission);
      expect(context.weeklyMissionContext, same(plan));
    },
  );
  test('Body Progress material gate ignores normal measurement noise', () {
    BodyProgressCheck check(String id, double weight, double waist, int days) =>
        BodyProgressCheck(
          id: id,
          userId: 'user-1',
          measurements: BodyMeasurements(
            weightKg: weight,
            waistCm: waist,
            chestCm: 100,
            hipsCm: 100,
            armCm: 35,
            thighCm: 55,
            neckCm: 38,
          ),
          checkedAt: mondayEvening.subtract(Duration(days: days)),
          createdAt: mondayEvening.subtract(Duration(days: days)),
          updatedAt: mondayEvening.subtract(Duration(days: days)),
        );
    expect(
      engine.evaluateBodyProgress(
        history: [check('new', 79.7, 89.6, 0), check('old', 80, 90, 21)],
        goal: 'lose_fat',
        now: mondayEvening,
      ),
      isNull,
    );
    expect(
      engine.evaluateBodyProgress(
        history: [check('new', 78, 87, 0), check('old', 80, 90, 21)],
        goal: 'lose_fat',
        now: mondayEvening,
      ),
      isNotNull,
    );
  });
}
