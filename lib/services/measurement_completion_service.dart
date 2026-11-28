import 'package:supabase_flutter/supabase_flutter.dart';

const Set<String> optionalMeasurementBackendObjects = <String>{
  'measurements_completed_at',
  'measurements_skipped_at',
  'measurements_due_at',
  'start_measurement_completion_deadline',
};

bool isMissingMeasurementBackend(PostgrestException error) {
  final message = error.message.toLowerCase();
  return optionalMeasurementBackendObjects.any(
    (name) => message.contains(name.toLowerCase()),
  );
}

class MeasurementCompletionStatus {
  final DateTime? skippedAt;
  final DateTime? deadline;
  final bool completed;

  const MeasurementCompletionStatus({
    this.skippedAt,
    this.deadline,
    required this.completed,
  });

  factory MeasurementCompletionStatus.fromRow(Map<String, dynamic>? row) {
    return MeasurementCompletionStatus(
      skippedAt: _date(row?['measurements_skipped_at']),
      deadline: _date(row?['measurements_due_at']),
      completed: row?['measurements_completed_at'] != null,
    );
  }

  static DateTime? _date(dynamic value) =>
      DateTime.tryParse(value?.toString() ?? '')?.toUtc();

  bool get wasSkipped => skippedAt != null;

  bool isExpiredAt(DateTime now) =>
      !completed && deadline != null && !now.toUtc().isBefore(deadline!);

  int remainingDaysAt(DateTime now) {
    if (completed || deadline == null) return 0;
    final remaining = deadline!.difference(now.toUtc());
    if (remaining.isNegative || remaining == Duration.zero) return 0;
    return (remaining.inSeconds / Duration.secondsPerDay).ceil();
  }
}

abstract interface class MeasurementCompletionStore {
  Future<Map<String, dynamic>?> read(String userId);
  Future<Map<String, dynamic>> startDeadline(String userId, DateTime deadline);
}

class SupabaseMeasurementCompletionStore implements MeasurementCompletionStore {
  final SupabaseClient _supabase;

  SupabaseMeasurementCompletionStore([SupabaseClient? supabase])
    : _supabase = supabase ?? Supabase.instance.client;

  @override
  Future<Map<String, dynamic>?> read(String userId) async {
    try {
      return await _supabase
          .from('user_foundations')
          .select(
            'measurements_skipped_at, measurements_due_at, measurements_completed_at',
          )
          .eq('user_id', userId)
          .maybeSingle();
    } on PostgrestException catch (error) {
      if (!isMissingMeasurementBackend(error)) rethrow;
      // Measurement reminders were added after the original Foundation table.
      // Older deployed schemas still have valid Foundation data.
      return const <String, dynamic>{};
    }
  }

  @override
  Future<Map<String, dynamic>> startDeadline(
    String userId,
    DateTime deadline,
  ) async {
    final result = await _supabase.rpc(
      'start_measurement_completion_deadline',
      params: {
        'p_user_id': userId,
        'p_due_at': deadline.toUtc().toIso8601String(),
      },
    );
    return Map<String, dynamic>.from((result as List).single as Map);
  }
}

class MeasurementCompletionService {
  static const completionWindow = Duration(days: 7);
  final MeasurementCompletionStore _store;
  final DateTime Function() _now;

  MeasurementCompletionService({
    MeasurementCompletionStore? store,
    DateTime Function()? now,
  }) : _store = store ?? SupabaseMeasurementCompletionStore(),
       _now = now ?? DateTime.now;

  Future<MeasurementCompletionStatus> load(String userId) async =>
      MeasurementCompletionStatus.fromRow(await _store.read(userId));

  Future<MeasurementCompletionStatus> skip(String userId) async {
    final existing = await load(userId);
    if (existing.wasSkipped || existing.completed) return existing;
    final deadline = _now().toUtc().add(completionWindow);
    return MeasurementCompletionStatus.fromRow(
      await _store.startDeadline(userId, deadline),
    );
  }
}
