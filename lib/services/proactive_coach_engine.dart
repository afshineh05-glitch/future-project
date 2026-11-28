import 'package:future_project/models/body_progress.dart';
import 'package:future_project/models/behavior_pattern.dart';
import 'package:future_project/models/coach_daily_decision.dart';
import 'package:future_project/models/daily_activity_state.dart';
import 'package:future_project/models/proactive_coach.dart';
import 'package:future_project/models/recovery_context.dart';
import 'package:future_project/models/today_mission.dart';
import 'package:future_project/models/unified_coach_context.dart';
import 'package:future_project/models/weekly_coach_plan.dart';

class ProactiveCoachInput {
  final String userId;
  final DateTime now;
  final List<BehaviorPattern> patterns;
  final DailyActivityState? dailyActivityState;
  final RecoveryContext? recoveryContext;
  final CoachDecision? dailyDecision;
  final bool userReportedPain;
  final bool userReportedFatigue;
  final TodayMission? todayMission;
  final WeeklyCoachPlan? weeklyPlan;
  final BodyProgressCoachEvidence? bodyProgressEvidence;
  final List<ProactiveCoachSignal> recentSignals;

  const ProactiveCoachInput({
    required this.userId,
    required this.now,
    this.patterns = const [],
    this.dailyActivityState,
    this.recoveryContext,
    this.dailyDecision,
    this.userReportedPain = false,
    this.userReportedFatigue = false,
    this.todayMission,
    this.weeklyPlan,
    this.bodyProgressEvidence,
    this.recentSignals = const [],
  });
}

class ProactiveCoachEvaluation {
  final List<ProactiveCoachSignal> generatedSignals;
  final ProactiveCoachSignal? primaryIntervention;
  final List<ProactiveCoachDiagnostic> diagnostics;

  const ProactiveCoachEvaluation({
    required this.generatedSignals,
    required this.primaryIntervention,
    required this.diagnostics,
  });
}

/// Deterministic evidence gate. It never changes plans or missions and never
/// asks an AI model to decide whether a concern exists.
class ProactiveCoachEngine {
  static const missedRoutineHour = 18;
  static const nutritionRhythmHour = 20;
  static const signalLifetime = Duration(hours: 18);

  const ProactiveCoachEngine();

  BodyProgressCoachEvidence? evaluateBodyProgress({
    required List<BodyProgressCheck> history,
    required String goal,
    required DateTime now,
  }) {
    if (history.length < 2) return null;
    final ordered = [...history]
      ..sort((a, b) => b.checkedAt.compareTo(a.checkedAt));
    final latest = ordered[0];
    final previous = ordered[1];
    if (now.difference(latest.checkedAt).abs() > const Duration(days: 2)) {
      return null;
    }
    final current = latest.measurements;
    final prior = previous.measurements;
    final weightPercent = prior.weightKg <= 0
        ? 0.0
        : ((current.weightKg - prior.weightKg) / prior.weightKg) * 100;
    final waistDelta = current.waistCm - prior.waistCm;
    final chestDelta = current.chestCm - prior.chestCm;
    final armDelta = current.armCm - prior.armCm;
    final normalizedGoal = goal.trim().toLowerCase();
    final material = switch (normalizedGoal) {
      'lose_fat' => weightPercent <= -2 || waistDelta <= -2.5,
      'build_muscle' =>
        weightPercent >= 2 || chestDelta >= 2.5 || armDelta >= 2,
      _ => weightPercent.abs() >= 3 || waistDelta.abs() >= 3,
    };
    if (!material) return null;
    return BodyProgressCoachEvidence(
      checkId: latest.id,
      checkedAt: latest.checkedAt,
      materiallyChangesGoalContext: true,
      evidence: [
        'goal:$normalizedGoal',
        'comparison:${previous.id}:${latest.id}',
        'material_threshold_passed',
      ],
    );
  }

  ProactiveCoachEvaluation evaluate(ProactiveCoachInput input) {
    final diagnostics = <ProactiveCoachDiagnostic>[];
    final generated = <ProactiveCoachSignal>[];
    final state = input.dailyActivityState;
    final day = DateTime(input.now.year, input.now.month, input.now.day);
    final workoutCompleted =
        state?.hasCompleted(DailyActivityType.workout) == true;
    final nutritionCompleted =
        state?.hasCompleted(DailyActivityType.nutrition) == true;
    final workoutAvailable = state?.coverage.workoutAvailable == true;
    final nutritionAvailable = state?.coverage.nutritionAvailable == true;

    for (final pattern in input.patterns.where((value) => value.active)) {
      diagnostics.add(
        ProactiveCoachDiagnostic(
          event: 'evaluated',
          signalType: pattern.type.name,
        ),
      );
      switch (pattern.type) {
        case BehaviorPatternType.strongTrainingWeekday:
          if (!_matchesWeekday(pattern, input.now.weekday)) break;
          if (workoutCompleted) {
            generated.add(
              _signal(
                input,
                day,
                ProactiveCoachSignalType.strongRoutine,
                pattern,
                ProactiveCoachPriority.low,
                ProactiveCoachAction.continueCurrentRoutine,
                ProactiveCoachSafetyClass.general,
                'You followed through on a repeatedly reliable training day.',
                'This is supported by your established weekday pattern, not a one-off result.',
                'Continue the current routine without adding extra work.',
              ),
            );
          } else if (workoutAvailable && input.now.hour >= missedRoutineHour) {
            generated.add(
              _signal(
                input,
                day,
                ProactiveCoachSignalType.missedRoutineRisk,
                pattern,
                ProactiveCoachPriority.medium,
                ProactiveCoachAction.reviewTodayMission,
                ProactiveCoachSafetyClass.recoveryAware,
                'A usually reliable training window is passing without a recorded session.',
                pattern.coachHint,
                'Review Today’s Mission before deciding whether to train or recover.',
              ),
            );
          } else {
            diagnostics.add(
              const ProactiveCoachDiagnostic(
                event: 'suppressed',
                signalType: 'missedRoutineRisk',
                reason: 'too_early_or_source_unavailable',
              ),
            );
          }
        case BehaviorPatternType.returnAfterGap:
          if (workoutCompleted) {
            generated.add(
              _signal(
                input,
                day,
                ProactiveCoachSignalType.returnAfterGap,
                pattern,
                ProactiveCoachPriority.medium,
                ProactiveCoachAction.reviewTodayMission,
                ProactiveCoachSafetyClass.recoveryAware,
                'Today’s completed activity marks a verified return after a recurring gap pattern.',
                'A sustainable return is more useful than immediately increasing demand.',
                'Use Today’s Mission and keep the return sustainable.',
              ),
            );
          }
        case BehaviorPatternType.shortenedWorkouts:
          generated.add(
            _signal(
              input,
              day,
              ProactiveCoachSignalType.repeatedShortenedWorkouts,
              pattern,
              ProactiveCoachPriority.medium,
              ProactiveCoachAction.useShorterWorkoutOption,
              ProactiveCoachSafetyClass.recoveryAware,
              'Several verified workouts have ended substantially shorter than planned.',
              pattern.coachHint,
              'Open the existing plan adjustment flow and review the shorter-session option.',
            ),
          );
        case BehaviorPatternType.recoveryLinkedAdherence:
          if (input.recoveryContext != null) {
            generated.add(
              _signal(
                input,
                day,
                ProactiveCoachSignalType.recoveryAdherenceRelationship,
                pattern,
                ProactiveCoachPriority.medium,
                ProactiveCoachAction.reviewRecoveryGuidance,
                ProactiveCoachSafetyClass.recoveryAware,
                'Your verified recovery and training follow-through have moved together.',
                pattern.coachHint,
                'Use the current recovery guidance before choosing today’s effort.',
              ),
            );
          }
        case BehaviorPatternType.nutritionRhythm:
          if (_matchesWeekday(pattern, input.now.weekday) &&
              nutritionAvailable &&
              !nutritionCompleted &&
              input.now.hour >= nutritionRhythmHour &&
              pattern.confidenceBand != BehaviorPatternConfidence.emerging) {
            generated.add(
              _signal(
                input,
                day,
                ProactiveCoachSignalType.nutritionRhythm,
                pattern,
                ProactiveCoachPriority.low,
                ProactiveCoachAction.openNutritionPlan,
                ProactiveCoachSafetyClass.general,
                'A repeatedly established nutrition rhythm is not yet recorded today.',
                pattern.coachHint,
                'Open the existing Nutrition Plan and use the next appropriate logging step.',
              ),
            );
          }
        case BehaviorPatternType.consistentRoutine:
          if (workoutCompleted) {
            generated.add(
              _signal(
                input,
                day,
                ProactiveCoachSignalType.strongRoutine,
                pattern,
                ProactiveCoachPriority.low,
                ProactiveCoachAction.continueCurrentRoutine,
                ProactiveCoachSafetyClass.general,
                'Your completed activity continues an established consistency pattern.',
                pattern.coachHint,
                'Continue the current routine without increasing demand.',
              ),
            );
          }
        case BehaviorPatternType.missedTrainingWeekday:
          if (input.weeklyPlan?.missionType ==
                  WeeklyMissionType.improveWorkoutConsistency &&
              _matchesWeekday(pattern, input.now.weekday) &&
              workoutAvailable &&
              !workoutCompleted &&
              input.now.hour >= missedRoutineHour) {
            generated.add(
              _signal(
                input,
                day,
                ProactiveCoachSignalType.weeklyPriorityDrift,
                pattern,
                ProactiveCoachPriority.high,
                ProactiveCoachAction.reviewWeeklyMission,
                ProactiveCoachSafetyClass.recoveryAware,
                'Today’s verified behavior is drifting from the persisted Weekly Mission.',
                pattern.coachHint,
                'Review the existing Weekly Mission; do not replace it automatically.',
                relatedWeeklyPriority: input.weeklyPlan!.missionTitle,
              ),
            );
          }
        case BehaviorPatternType.reflectionRhythm:
          break;
      }
    }

    final body = input.bodyProgressEvidence;
    if (body != null && body.materiallyChangesGoalContext) {
      generated.add(
        _standaloneSignal(
          input: input,
          day: day,
          type: ProactiveCoachSignalType.bodyProgressContext,
          priority: ProactiveCoachPriority.medium,
          action: ProactiveCoachAction.reviewBodyProgress,
          safetyClass: ProactiveCoachSafetyClass.general,
          evidence: ['body_progress_check:${body.checkId}', ...body.evidence],
          sourceFingerprints: const [],
          observation:
              'A new validated Body Progress Check materially changes the current goal context.',
          why:
              'The change passed the caller’s material-change gate rather than normal measurement noise.',
          recommendation:
              'Review Body Progress before considering any plan adjustment.',
        ),
      );
    }

    final unique = <String, ProactiveCoachSignal>{};
    for (final signal in generated) {
      unique.putIfAbsent(signal.dedupeFingerprint, () => signal);
    }
    final eligible =
        unique.values
            .where(
              (signal) => !_suppressedByHistory(signal, input, diagnostics),
            )
            .where(
              (signal) => !_suppressedByPrecedence(signal, input, diagnostics),
            )
            .toList()
          ..sort(_compareSignals);

    final primary = eligible.firstOrNull;
    for (final signal in unique.values) {
      diagnostics.add(
        ProactiveCoachDiagnostic(
          event: 'generated',
          signalType: signal.signalType,
        ),
      );
    }
    if (eligible.length > 1) {
      for (final signal in eligible.skip(1)) {
        diagnostics.add(
          ProactiveCoachDiagnostic(
            event: 'suppressed',
            signalType: signal.signalType,
            reason: 'one_primary_limit',
          ),
        );
      }
    }
    return ProactiveCoachEvaluation(
      generatedSignals: List.unmodifiable(unique.values),
      primaryIntervention: primary,
      diagnostics: List.unmodifiable(diagnostics),
    );
  }

  bool _suppressedByHistory(
    ProactiveCoachSignal signal,
    ProactiveCoachInput input,
    List<ProactiveCoachDiagnostic> diagnostics,
  ) {
    for (final previous in input.recentSignals) {
      if (previous.dedupeFingerprint != signal.dedupeFingerprint) continue;
      if (previous.isExpiredAt(input.now)) {
        diagnostics.add(
          ProactiveCoachDiagnostic(
            event: 'expired',
            signalType: signal.signalType,
            reason: 'prior_signal_expired',
          ),
        );
        continue;
      }
      final reason = switch (previous.status) {
        ProactiveCoachStatus.dismissed => 'dismissed',
        ProactiveCoachStatus.resolved => 'resolved',
        _ => 'duplicate',
      };
      diagnostics.add(
        ProactiveCoachDiagnostic(
          event: 'suppressed',
          signalType: signal.signalType,
          reason: reason,
        ),
      );
      return true;
    }
    return false;
  }

  bool _suppressedByPrecedence(
    ProactiveCoachSignal signal,
    ProactiveCoachInput input,
    List<ProactiveCoachDiagnostic> diagnostics,
  ) {
    String? reason;
    if (input.userReportedPain) {
      reason = 'pain_precedence';
    } else if (input.userReportedFatigue) {
      reason = 'fatigue_precedence';
    } else if (input.recoveryContext?.overallState ==
        RecoveryContextState.caution) {
      reason = 'recovery_precedence';
    } else if (input.dailyDecision != null) {
      reason = 'daily_decision_precedence';
    } else if (input.todayMission?.sourcePriority ==
        UnifiedCoachPrimaryState.dailyDecision) {
      reason = 'today_mission_precedence';
    }
    if (reason == null) return false;
    diagnostics.add(
      ProactiveCoachDiagnostic(
        event: 'suppressed',
        signalType: signal.signalType,
        reason: reason,
      ),
    );
    return true;
  }

  int _compareSignals(ProactiveCoachSignal a, ProactiveCoachSignal b) {
    final priority = b.priority.index.compareTo(a.priority.index);
    if (priority != 0) return priority;
    return _confidenceRank(
      b.confidenceBand,
    ).compareTo(_confidenceRank(a.confidenceBand));
  }

  int _confidenceRank(String value) => switch (value) {
    'strong' => 3,
    'established' => 2,
    _ => 1,
  };

  bool _matchesWeekday(BehaviorPattern pattern, int weekday) =>
      pattern.evidence.contains('weekday:$weekday') ||
      pattern.fingerprint.endsWith('weekday:$weekday');

  ProactiveCoachSignal _signal(
    ProactiveCoachInput input,
    DateTime day,
    ProactiveCoachSignalType type,
    BehaviorPattern pattern,
    ProactiveCoachPriority priority,
    ProactiveCoachAction action,
    ProactiveCoachSafetyClass safetyClass,
    String observation,
    String why,
    String recommendation, {
    String? relatedWeeklyPriority,
  }) => _standaloneSignal(
    input: input,
    day: day,
    type: type,
    priority: priority,
    action: action,
    safetyClass: safetyClass,
    evidence: pattern.evidence,
    sourceFingerprints: [pattern.fingerprint],
    observation: observation,
    why: why,
    recommendation: recommendation,
    relatedWeeklyPriority: relatedWeeklyPriority,
  );

  ProactiveCoachSignal _standaloneSignal({
    required ProactiveCoachInput input,
    required DateTime day,
    required ProactiveCoachSignalType type,
    required ProactiveCoachPriority priority,
    required ProactiveCoachAction action,
    required ProactiveCoachSafetyClass safetyClass,
    required List<String> evidence,
    required List<String> sourceFingerprints,
    required String observation,
    required String why,
    required String recommendation,
    String? relatedWeeklyPriority,
  }) {
    final dateKey = _date(day);
    final sourceKey = sourceFingerprints.isEmpty
        ? evidence.firstOrNull ?? 'verified'
        : sourceFingerprints.join('|');
    return ProactiveCoachSignal(
      signalType: type.name,
      userId: input.userId,
      detectedAt: input.now,
      localDate: day,
      priority: priority,
      confidenceBand: sourceFingerprints.isEmpty
          ? 'established'
          : input.patterns
                .firstWhere(
                  (pattern) => pattern.fingerprint == sourceFingerprints.first,
                )
                .confidenceBand
                .name,
      evidence: List.unmodifiable(evidence),
      sourcePatternFingerprints: List.unmodifiable(sourceFingerprints),
      relatedMissionId: input.todayMission?.activityIdentity,
      relatedWeeklyPriority: relatedWeeklyPriority,
      expiresAt: DateTime(day.year, day.month, day.day + 1, 6),
      dedupeFingerprint: 'v1:${type.name}:$dateKey:$sourceKey',
      safetyClass: safetyClass,
      recommendedCoachAction: action,
      fallbackCopy: ProactiveCoachCopy(
        observation: observation,
        whyItMatters: why,
        recommendedAction: recommendation,
      ),
    );
  }

  String _date(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
}

typedef ProactiveCoachAiWriter =
    Future<ProactiveCoachCopy> Function(ProactiveCoachSignal signal);

class ProactiveCoachWordingService {
  final ProactiveCoachAiWriter? aiWriter;
  const ProactiveCoachWordingService({this.aiWriter});

  Future<ProactiveCoachCopy> compose(ProactiveCoachSignal signal) async {
    final writer = aiWriter;
    if (writer == null) return signal.fallbackCopy;
    try {
      final copy = await writer(signal);
      if (copy.observation.trim().isEmpty ||
          copy.whyItMatters.trim().isEmpty ||
          copy.recommendedAction.trim().isEmpty) {
        return signal.fallbackCopy;
      }
      return copy;
    } catch (_) {
      return signal.fallbackCopy;
    }
  }
}
