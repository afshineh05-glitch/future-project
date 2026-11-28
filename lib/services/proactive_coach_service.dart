import 'package:flutter/foundation.dart';
import 'package:future_project/models/proactive_coach.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract interface class ProactiveCoachStore {
  String? get currentUserId;
  Future<List<ProactiveCoachSignal>> loadCurrent(DateTime now);
  Future<ProactiveCoachSignal> upsert(ProactiveCoachSignal signal);
  Future<void> updateStatus(
    String dedupeFingerprint,
    ProactiveCoachStatus status,
    DateTime changedAt,
  );
}

class SupabaseProactiveCoachStore implements ProactiveCoachStore {
  final SupabaseClient _supabase;
  SupabaseProactiveCoachStore(this._supabase);

  @override
  String? get currentUserId => _supabase.auth.currentUser?.id;

  @override
  Future<List<ProactiveCoachSignal>> loadCurrent(DateTime now) async {
    final userId = currentUserId;
    if (userId == null) return const [];
    final rows = await _supabase
        .from('proactive_coach_interventions')
        .select()
        .eq('user_id', userId)
        .gte('expires_at', now.toUtc().toIso8601String())
        .order('detected_at', ascending: false);
    return rows
        .map(
          (row) => ProactiveCoachSignal.fromMap(Map<String, dynamic>.from(row)),
        )
        .toList(growable: false);
  }

  @override
  Future<ProactiveCoachSignal> upsert(ProactiveCoachSignal signal) async {
    final userId = currentUserId;
    if (userId == null || userId != signal.userId) {
      throw StateError('Account changed while saving proactive guidance.');
    }
    final row = await _supabase
        .from('proactive_coach_interventions')
        .upsert({
          'user_id': userId,
          'signal_type': signal.signalType,
          'detected_at': signal.detectedAt.toUtc().toIso8601String(),
          'local_date': _date(signal.localDate),
          'priority': signal.priority.name,
          'confidence_band': signal.confidenceBand,
          'evidence': signal.evidence,
          'source_pattern_fingerprints': signal.sourcePatternFingerprints,
          'related_mission_id': signal.relatedMissionId,
          'related_weekly_priority': signal.relatedWeeklyPriority,
          'expires_at': signal.expiresAt.toUtc().toIso8601String(),
          'dedupe_fingerprint': signal.dedupeFingerprint,
          'safety_class': signal.safetyClass.name,
          'recommended_coach_action': signal.recommendedCoachAction.name,
          'status': signal.status.name,
          'updated_at': signal.detectedAt.toUtc().toIso8601String(),
          'fallback_copy': {
            'observation': signal.fallbackCopy.observation,
            'why_it_matters': signal.fallbackCopy.whyItMatters,
            'recommended_action': signal.fallbackCopy.recommendedAction,
          },
        }, onConflict: 'user_id,dedupe_fingerprint')
        .select()
        .single();
    return ProactiveCoachSignal.fromMap(Map<String, dynamic>.from(row));
  }

  @override
  Future<void> updateStatus(
    String dedupeFingerprint,
    ProactiveCoachStatus status,
    DateTime changedAt,
  ) async {
    final userId = currentUserId;
    if (userId == null) return;
    await _supabase
        .from('proactive_coach_interventions')
        .update({
          'status': status.name,
          'status_changed_at': changedAt.toUtc().toIso8601String(),
          'updated_at': changedAt.toUtc().toIso8601String(),
        })
        .eq('user_id', userId)
        .eq('dedupe_fingerprint', dedupeFingerprint);
  }

  String _date(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
}

class ProactiveCoachService {
  final ProactiveCoachStore _store;

  ProactiveCoachService({SupabaseClient? supabase, ProactiveCoachStore? store})
    : _store =
          store ??
          SupabaseProactiveCoachStore(supabase ?? Supabase.instance.client);

  Future<List<ProactiveCoachSignal>> loadCurrentSafely(DateTime now) async {
    try {
      return await _store.loadCurrent(now);
    } catch (error) {
      debugPrint('ProactiveCoach: source unavailable (${error.runtimeType})');
      return const [];
    }
  }

  Future<ProactiveCoachSignal> saveSafely(ProactiveCoachSignal signal) async {
    try {
      return await _store.upsert(signal);
    } catch (error) {
      debugPrint(
        'ProactiveCoach: persistence unavailable (${error.runtimeType})',
      );
      return signal;
    }
  }

  Future<void> markSafely(
    ProactiveCoachSignal signal,
    ProactiveCoachStatus status,
  ) async {
    try {
      await _store.updateStatus(
        signal.dedupeFingerprint,
        status,
        DateTime.now(),
      );
    } catch (error) {
      debugPrint(
        'ProactiveCoach: status update unavailable (${error.runtimeType})',
      );
    }
  }
}
