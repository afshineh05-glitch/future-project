enum ProactiveCoachSignalType {
  missedRoutineRisk,
  returnAfterGap,
  repeatedShortenedWorkouts,
  recoveryAdherenceRelationship,
  nutritionRhythm,
  strongRoutine,
  weeklyPriorityDrift,
  bodyProgressContext,
}

enum ProactiveCoachPriority { low, medium, high }

enum ProactiveCoachSafetyClass { general, recoveryAware, safetySensitive }

enum ProactiveCoachAction {
  reviewTodayMission,
  openAdjustPlan,
  useShorterWorkoutOption,
  reviewRecoveryGuidance,
  openNutritionPlan,
  continueCurrentRoutine,
  reviewWeeklyMission,
  reviewBodyProgress,
}

enum ProactiveCoachStatus { active, shown, dismissed, resolved, expired }

class ProactiveCoachCopy {
  final String observation;
  final String whyItMatters;
  final String recommendedAction;

  const ProactiveCoachCopy({
    required this.observation,
    required this.whyItMatters,
    required this.recommendedAction,
  });
}

class ProactiveCoachSignal {
  final String signalType;
  final String userId;
  final DateTime detectedAt;
  final DateTime localDate;
  final ProactiveCoachPriority priority;
  final String confidenceBand;
  final List<String> evidence;
  final List<String> sourcePatternFingerprints;
  final String? relatedMissionId;
  final String? relatedWeeklyPriority;
  final DateTime expiresAt;
  final String dedupeFingerprint;
  final ProactiveCoachSafetyClass safetyClass;
  final ProactiveCoachAction recommendedCoachAction;
  final ProactiveCoachStatus status;
  final ProactiveCoachCopy fallbackCopy;

  const ProactiveCoachSignal({
    required this.signalType,
    required this.userId,
    required this.detectedAt,
    required this.localDate,
    required this.priority,
    required this.confidenceBand,
    required this.evidence,
    required this.sourcePatternFingerprints,
    this.relatedMissionId,
    this.relatedWeeklyPriority,
    required this.expiresAt,
    required this.dedupeFingerprint,
    required this.safetyClass,
    required this.recommendedCoachAction,
    this.status = ProactiveCoachStatus.active,
    required this.fallbackCopy,
  });

  bool isExpiredAt(DateTime now) => !expiresAt.isAfter(now);

  factory ProactiveCoachSignal.fromMap(Map<String, dynamic> row) {
    final payload = Map<String, dynamic>.from(
      row['fallback_copy'] as Map? ?? const {},
    );
    return ProactiveCoachSignal(
      signalType: row['signal_type'].toString(),
      userId: row['user_id'].toString(),
      detectedAt: DateTime.parse(row['detected_at'].toString()),
      localDate: DateTime.parse(row['local_date'].toString()),
      priority: ProactiveCoachPriority.values.byName(
        row['priority'].toString(),
      ),
      confidenceBand: row['confidence_band'].toString(),
      evidence: List<String>.from(row['evidence'] as List? ?? const []),
      sourcePatternFingerprints: List<String>.from(
        row['source_pattern_fingerprints'] as List? ?? const [],
      ),
      relatedMissionId: row['related_mission_id']?.toString(),
      relatedWeeklyPriority: row['related_weekly_priority']?.toString(),
      expiresAt: DateTime.parse(row['expires_at'].toString()),
      dedupeFingerprint: row['dedupe_fingerprint'].toString(),
      safetyClass: ProactiveCoachSafetyClass.values.byName(
        row['safety_class'].toString(),
      ),
      recommendedCoachAction: ProactiveCoachAction.values.byName(
        row['recommended_coach_action'].toString(),
      ),
      status: ProactiveCoachStatus.values.byName(row['status'].toString()),
      fallbackCopy: ProactiveCoachCopy(
        observation: payload['observation']?.toString() ?? '',
        whyItMatters: payload['why_it_matters']?.toString() ?? '',
        recommendedAction: payload['recommended_action']?.toString() ?? '',
      ),
    );
  }
}

class BodyProgressCoachEvidence {
  final String checkId;
  final DateTime checkedAt;
  final bool materiallyChangesGoalContext;
  final List<String> evidence;

  const BodyProgressCoachEvidence({
    required this.checkId,
    required this.checkedAt,
    required this.materiallyChangesGoalContext,
    required this.evidence,
  });
}

class ProactiveCoachDiagnostic {
  final String event;
  final String? signalType;
  final String? reason;

  const ProactiveCoachDiagnostic({
    required this.event,
    this.signalType,
    this.reason,
  });
}
