import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:future_project/models/canonical_exercise.dart';
import 'package:future_project/services/canonical_exercise_resolver.dart';
import 'package:future_project/services/exercise_catalog_repository.dart';
import 'package:future_project/services/training_anatomy_repair_service.dart';
import 'package:future_project/theme/app_theme.dart';
import 'package:future_project/widgets/desktop_readable.dart';
import 'package:future_project/widgets/exercise_video_player.dart';
import 'package:future_project/services/exercise_anatomy_service.dart';

String _humanizePlanValue(String value) => value
    .split(RegExp(r'[_\s]+'))
    .where((part) => part.isNotEmpty)
    .map((part) => '${part[0].toUpperCase()}${part.substring(1)}')
    .join(' ');

class _AnatomyRepairTarget {
  const _AnatomyRepairTarget({
    required this.rowId,
    required this.dayId,
    required this.displayName,
    required this.primaryMuscles,
    required this.secondaryMuscles,
    required this.source,
  });

  final String rowId;
  final String dayId;
  final String displayName;
  final List<String> primaryMuscles;
  final List<String> secondaryMuscles;
  final CanonicalExercise? source;
}

class TrainingPlanScreen extends StatefulWidget {
  const TrainingPlanScreen({super.key});

  @override
  State<TrainingPlanScreen> createState() => _TrainingPlanScreenState();
}

class _TrainingPlanScreenState extends State<TrainingPlanScreen> {
  static const Duration _generationTimeout = Duration(seconds: 75);
  static const Duration _loadTimeout = Duration(seconds: 20);
  bool loading = true;
  bool _isGenerating = false;
  bool _isAdjusting = false;
  bool _catalogRepairRequired = false;
  int _rejectedExerciseCount = 0;
  int _unknownExerciseCount = 0;
  List<_AnatomyRepairTarget> _anatomyRepairTargets = const [];
  String? error;
  Map<String, dynamic>? plan;
  List<Map<String, dynamic>> days = [];
  int selectedDayIndex = 0;
  late final ExerciseCatalogRepository _catalogRepository =
      ExerciseCatalogRepository(rootBundle.loadString);
  List<CanonicalExercise> _exerciseLibrary = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = Supabase.instance.client;
    final user = s.auth.currentUser;

    if (user == null) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = 'Please sign in first.';
      });
      return;
    }

    try {
      // Refresh the authoritative catalog before reading the personal plan.
      // This keeps Exercise Library complete even when the user has no plan.
      final List<CanonicalExercise> library = await _catalogRepository.load(
        refresh: true,
      );
      _exerciseLibrary = List<CanonicalExercise>.unmodifiable(library);
      final p = await s
          .from('training_plans')
          .select(
            'id, goal, experience_level, cycle_start, cycle_end, cycle_weeks, status',
          )
          .eq('user_id', user.id)
          .eq('status', 'active')
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle()
          .timeout(_loadTimeout);

      if (p == null) {
        if (!mounted) return;
        setState(() {
          plan = null;
          days = [];
          loading = false;
          error = null;
          selectedDayIndex = 0;
          _catalogRepairRequired = false;
          _rejectedExerciseCount = 0;
          _unknownExerciseCount = 0;
          _anatomyRepairTargets = const [];
          _exerciseLibrary = List.unmodifiable(library);
        });
        return;
      }

      final raw = await s
          .from('training_days')
          .select(
            'id, day_number, title, focus, session_strategy, '
            'training_exercises('
            'id, exercise_id, exercise_name, sets, reps, suggested_weight, weight_unit, '
            'rest_seconds, exercise_order, video_url, '
            'primary_muscles, secondary_muscles, '
            'exercise_effect, selection_reason, order_reason, intended_adaptation'
            ')',
          )
          .eq('plan_id', p['id'])
          .order('day_number')
          .timeout(_loadTimeout);

      final CanonicalExerciseResolver resolver = CanonicalExerciseResolver(
        library,
      );
      var rejectedExerciseCount = 0;
      var unknownExerciseCount = 0;
      final anatomyRepairTargets = <_AnatomyRepairTarget>[];

      CanonicalExercise? findLibraryItem(Map<String, dynamic> exercise) {
        return resolver
            .resolve(
              canonicalId: exercise['exercise_id']?.toString(),
              name: exercise['exercise_name']?.toString(),
            )
            .exercise;
      }

      final loaded =
          (raw as List).map((e) {
            final d = Map<String, dynamic>.from(e as Map);
            final dayId = d['id']?.toString() ?? '';

            final ex =
                ((d['training_exercises'] as List?) ?? [])
                    .map<Map<String, dynamic>?>((x) {
                      final exercise = Map<String, dynamic>.from(x as Map);
                      final libraryItem = findLibraryItem(exercise);

                      // Saved legacy/free-text exercises are intentionally hidden.
                      // Training Plan is a strict projection of the 412-item catalog.
                      if (libraryItem == null) {
                        rejectedExerciseCount++;
                        final rowId = exercise['id']?.toString() ?? '';
                        final primaryMuscles =
                            ((exercise['primary_muscles'] as List?) ?? const [])
                                .map((muscle) => muscle.toString())
                                .toList(growable: false);
                        final secondaryMuscles =
                            ((exercise['secondary_muscles'] as List?) ??
                                    const [])
                                .map((muscle) => muscle.toString())
                                .toList(growable: false);
                        if (rowId.isNotEmpty &&
                            dayId.isNotEmpty &&
                            (primaryMuscles.isNotEmpty ||
                                secondaryMuscles.isNotEmpty)) {
                          anatomyRepairTargets.add(
                            _AnatomyRepairTarget(
                              rowId: rowId,
                              dayId: dayId,
                              displayName:
                                  exercise['exercise_name']?.toString() ??
                                  'legacy exercise',
                              primaryMuscles: primaryMuscles,
                              secondaryMuscles: secondaryMuscles,
                              source: null,
                            ),
                          );
                        } else {
                          unknownExerciseCount++;
                        }
                        return null;
                      }

                      final anatomyAsset =
                          ExerciseAnatomyService.resolveTrainingArtwork(
                            canonicalId: libraryItem.canonicalId,
                            asset: libraryItem.maleAnatomyAsset,
                            status: libraryItem.maleAnatomyStatus,
                          );
                      exercise['exercise_id'] = libraryItem.canonicalId;
                      exercise['canonical_exercise_name'] =
                          libraryItem.displayName;
                      exercise['catalog_source_name'] = libraryItem.sourceName;
                      if (libraryItem.primaryMuscles.isNotEmpty) {
                        exercise['primary_muscles'] =
                            libraryItem.primaryMuscles;
                      }
                      if (libraryItem.secondaryMuscles.isNotEmpty) {
                        exercise['secondary_muscles'] =
                            libraryItem.secondaryMuscles;
                      }
                      exercise['resolved_anatomy_asset'] = anatomyAsset;
                      exercise['video_url'] =
                          libraryItem.videoAsset ?? exercise['video_url'];
                      exercise['library_matched'] = true;

                      return exercise;
                    })
                    .whereType<Map<String, dynamic>>()
                    .toList()
                  ..sort(
                    (a, b) => ((a['exercise_order'] as num?)?.toInt() ?? 0)
                        .compareTo((b['exercise_order'] as num?)?.toInt() ?? 0),
                  );

            d['training_exercises'] = ex;
            return d;
          }).toList()..sort(
            (a, b) => ((a['day_number'] as num?)?.toInt() ?? 0).compareTo(
              (b['day_number'] as num?)?.toInt() ?? 0,
            ),
          );

      final catalogRepairRequired =
          rejectedExerciseCount > 0 ||
          loaded.any(
            (day) =>
                ((day['training_exercises'] as List?) ?? const []).length < 3,
          );

      if (!mounted) return;
      setState(() {
        plan = Map<String, dynamic>.from(p);
        days = loaded;
        loading = false;
        error = null;
        _catalogRepairRequired = catalogRepairRequired;
        _rejectedExerciseCount = rejectedExerciseCount;
        _unknownExerciseCount = unknownExerciseCount;
        _anatomyRepairTargets = List.unmodifiable(anatomyRepairTargets);
        _exerciseLibrary = List.unmodifiable(library);

        if (selectedDayIndex >= loaded.length) {
          selectedDayIndex = 0;
        }
      });
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        loading = false;
        error =
            'Training Plan took too long to load. Check your connection and try again.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = 'Could not load Training Plan: $e';
      });
    }
  }

  Future<void> _refreshAll() async {
    if (mounted) {
      setState(() {
        loading = true;
        error = null;
      });
    }
    _catalogRepository.invalidate();
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    await _load();
  }

  Future<void> _showExerciseLibrary() async {
    var library = _exerciseLibrary;
    if (library.isEmpty) {
      library = await _catalogRepository.load(refresh: true);
      if (!mounted) return;
      setState(() => _exerciseLibrary = List.unmodifiable(library));
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.background,
      builder: (_) => _ExerciseLibrarySheet(exercises: library),
    );
  }

  Future<bool> _replaceUnavailableAnatomyExercises() async {
    final targets = List<_AnatomyRepairTarget>.from(_anatomyRepairTargets);
    if (targets.isEmpty) return true;

    final library = await ExerciseCatalogRepository(
      rootBundle.loadString,
    ).load();
    final usedByDay = <String, Set<String>>{};
    for (final day in days) {
      final dayId = day['id']?.toString() ?? '';
      if (dayId.isEmpty) continue;
      usedByDay[dayId] = {
        for (final exercise
            in ((day['training_exercises'] as List?) ?? const []))
          if ((exercise as Map)['exercise_id'] != null)
            exercise['exercise_id'].toString(),
      };
    }

    final assignments = <(_AnatomyRepairTarget, CanonicalExercise)>[];
    var hasUnresolvedTargets = false;
    for (final target in targets) {
      final excluded = usedByDay.putIfAbsent(target.dayId, () => <String>{});
      final replacement =
          (target.source == null
              ? null
              : TrainingAnatomyRepairService.bestReplacement(
                  source: target.source!,
                  library: library,
                  excludedIds: excluded,
                )) ??
          TrainingAnatomyRepairService.bestReplacementForMuscles(
            primaryMuscles: target.primaryMuscles,
            secondaryMuscles: target.secondaryMuscles,
            library: library,
            excludedIds: excluded,
          );
      if (replacement == null) {
        // Some catalog entries (for example Battle Ropes) intentionally have
        // no reviewed metadata yet. Do not fail the entire saved plan because
        // one row cannot be repaired locally; the catalog generator gets a
        // chance to rebuild those rows below.
        hasUnresolvedTargets = true;
        continue;
      }
      assignments.add((target, replacement));
      excluded.add(replacement.canonicalId);
    }

    final client = Supabase.instance.client;
    for (final assignment in assignments) {
      final target = assignment.$1;
      final replacement = assignment.$2;
      await client
          .from('training_exercises')
          .update({
            'exercise_id': replacement.canonicalId,
            'exercise_name': replacement.displayName,
            'primary_muscles': replacement.primaryMuscles,
            'secondary_muscles': replacement.secondaryMuscles,
            'selection_reason':
                'Anatomy-ready equivalent preserving the planned muscle focus.',
          })
          .eq('id', target.rowId);
    }

    return !hasUnresolvedTargets;
  }

  Future<void> _generateTrainingPlan() async {
    if (_isGenerating) return;

    setState(() {
      _isGenerating = true;
      error = null;
    });

    try {
      final FunctionResponse strategyResponse = await Supabase
          .instance
          .client
          .functions
          .invoke('generate-training-strategy', body: const <String, dynamic>{})
          .timeout(_generationTimeout);

      if (strategyResponse.status < 200 || strategyResponse.status >= 300) {
        throw Exception(
          'Strategy returned ${strategyResponse.status}: '
          '${strategyResponse.data}',
        );
      }

      final FunctionResponse response = await Supabase.instance.client.functions
          .invoke(
            'generate-training-plan',
            body: const <String, dynamic>{
              'mode': 'generate',
              'use_saved_strategy': true,
            },
          )
          .timeout(_generationTimeout);

      if (response.status < 200 || response.status >= 300) {
        throw Exception(
          'Generator returned ${response.status}: ${response.data}',
        );
      }

      selectedDayIndex = 0;
      await _load();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Your Training Plan is ready.')),
      );
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        error =
            'Plan generation took too long. Your saved Foundation is safe. '
            'Check your connection and try again.';
      });
    } on FunctionException catch (e) {
      if (!mounted) return;
      setState(() {
        error =
            'Could not generate Training Plan: '
            '${e.details ?? e.reasonPhrase ?? e.status}';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = 'Could not generate Training Plan: $e';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isGenerating = false;
        });
      }
    }
  }

  Future<void> _repairTrainingPlanCatalog() async {
    if (_isAdjusting || plan == null) return;

    setState(() {
      _isAdjusting = true;
      error = null;
    });

    try {
      var requiresGeneratedRepair = true;
      if (_unknownExerciseCount == 0 &&
          _anatomyRepairTargets.length == _rejectedExerciseCount &&
          _anatomyRepairTargets.isNotEmpty) {
        requiresGeneratedRepair = !await _replaceUnavailableAnatomyExercises();
      }

      if (requiresGeneratedRepair) {
        final FunctionResponse response = await Supabase
            .instance
            .client
            .functions
            .invoke(
              'generate-training-plan',
              body: const <String, dynamic>{
                'mode': 'adjust',
                'reason_code': 'catalog_migration',
                'reason_label':
                    'Upgrade plan to the canonical exercise catalog',
                'user_note':
                    'Replace every legacy or unmatched exercise with an appropriate exercise from the canonical 412-item catalog.',
              },
            )
            .timeout(_generationTimeout);

        if (response.status < 200 || response.status >= 300) {
          throw Exception(
            'Catalog upgrade returned ${response.status}: ${response.data}',
          );
        }
      }

      selectedDayIndex = 0;
      await _load();
      if (_unknownExerciseCount == 0 &&
          _anatomyRepairTargets.length == _rejectedExerciseCount &&
          _anatomyRepairTargets.isNotEmpty) {
        await _replaceUnavailableAnatomyExercises();
        await _load();
      }
      if (_catalogRepairRequired) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Some exercises still need reviewed anatomy artwork. '
              'The available plan remains accessible.',
            ),
          ),
        );
        return;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Training Plan upgraded to the 412-item catalog.'),
        ),
      );
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        error =
            'Catalog upgrade took too long. Your previous plan is still safe.';
      });
    } on FunctionException catch (e) {
      if (!mounted) return;
      setState(() {
        error =
            'Could not upgrade Training Plan: '
            '${e.details ?? e.reasonPhrase ?? e.status}';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = 'Could not upgrade Training Plan: $e';
      });
    } finally {
      if (mounted) {
        setState(() => _isAdjusting = false);
      }
    }
  }

  Future<void> _showAdjustPlanSheet() async {
    if (_isAdjusting || plan == null) return;

    final Map<String, dynamic>? request =
        await showModalBottomSheet<Map<String, dynamic>>(
          context: context,
          backgroundColor: AppTheme.card,
          showDragHandle: true,
          isScrollControlled: true,
          builder: (BuildContext sheetContext) {
            return _AdjustPlanSheet(days: days);
          },
        );

    if (!mounted || request == null) return;

    setState(() {
      _isAdjusting = true;
      error = null;
    });

    try {
      final FunctionResponse response = await Supabase.instance.client.functions
          .invoke(
            'generate-training-plan',
            body: <String, dynamic>{
              'mode': 'adjust',
              'reason_code': request['reason_code'],
              'reason_label': request['reason_label'],
              'day_number': request['day_number'],
              'exercise_name': request['exercise_name'],
              'user_note': request['user_note'],
              'new_session_minutes': request['new_session_minutes'],
            },
          )
          .timeout(_generationTimeout);

      if (response.status < 200 || response.status >= 300) {
        throw Exception(
          'Adjustment returned ${response.status}: ${response.data}',
        );
      }

      selectedDayIndex = 0;
      await _load();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Your adjusted Training Plan is ready.')),
      );
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        error =
            'The adjustment took too long. Your current plan was not changed.';
      });
    } on FunctionException catch (e) {
      if (!mounted) return;
      setState(() {
        error =
            'Could not adjust Training Plan: '
            '${e.details ?? e.reasonPhrase ?? e.status}';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = 'Could not adjust Training Plan: $e';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isAdjusting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text(
          'Training Plan',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        backgroundColor: AppTheme.charcoal,
        foregroundColor: AppTheme.textOnDark,
        elevation: 0,
        actions: [
          IconButton(
            key: const Key('exercise-library-button'),
            tooltip: 'Exercise Library',
            onPressed: _showExerciseLibrary,
            icon: const Icon(
              Icons.menu_book_rounded,
              color: AppTheme.primaryGreen,
            ),
          ),
          IconButton(
            tooltip: 'Refresh training and exercise catalog',
            onPressed: _refreshAll,
            icon: const Icon(
              Icons.refresh_rounded,
              color: AppTheme.primaryGreen,
            ),
          ),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton:
          plan == null || loading || error != null || _catalogRepairRequired
          ? null
          : FloatingActionButton.extended(
              onPressed: _isAdjusting ? null : _showAdjustPlanSheet,
              backgroundColor: AppTheme.goldSurface,
              foregroundColor: AppTheme.brightGold,
              shape: const StadiumBorder(
                side: BorderSide(color: AppTheme.deepGold),
              ),
              elevation: 4,
              icon: _isAdjusting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.tune_rounded),
              label: Text(
                _isAdjusting ? 'Adjusting...' : 'Adjust Plan',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
      body: DesktopReadable(
        child: RefreshIndicator(
          onRefresh: _refreshAll,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 110),
            children: [
              if (loading)
                const Padding(
                  padding: EdgeInsets.only(top: 140),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (error != null)
                _Info(
                  title: 'Could not load Training Plan',
                  text: error!,
                  actionLabel: plan == null ? 'Try Again' : 'Reload Plan',
                  onAction: plan == null ? _generateTrainingPlan : _load,
                )
              else if (plan == null)
                _EmptyTrainingPlan(
                  generating: _isGenerating,
                  onGenerate: _generateTrainingPlan,
                )
              else ...[
                if (_catalogRepairRequired) ...[
                  _Info(
                    title: 'Training Plan needs a catalog upgrade',
                    text:
                        '$_rejectedExerciseCount exercise'
                        '${_rejectedExerciseCount == 1 ? '' : 's'} still need '
                        'reviewed anatomy artwork. The rest of your saved plan '
                        'is available while those exercises are rebuilt.',
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    key: const Key('training-plan-catalog-upgrade'),
                    onPressed: _isAdjusting ? null : _repairTrainingPlanCatalog,
                    icon: _isAdjusting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppTheme.textOnDark,
                            ),
                          )
                        : const Icon(Icons.auto_fix_high_rounded),
                    label: Text(
                      _isAdjusting
                          ? 'Upgrading Training Plan...'
                          : 'Rebuild Missing Exercises',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(58),
                      backgroundColor: AppTheme.goldSurface,
                      foregroundColor: AppTheme.brightGold,
                      disabledBackgroundColor: AppTheme.goldSurface,
                      disabledForegroundColor: AppTheme.brightGold,
                      side: const BorderSide(color: AppTheme.deepGold),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                ],
                _PlanSummary(plan: plan!),
                const SizedBox(height: 20),
                if (days.isNotEmpty) ...[
                  const Row(
                    children: [
                      Expanded(
                        child: Text(
                          'YOUR TRAINING WEEK',
                          style: TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            letterSpacing: .8,
                          ),
                        ),
                      ),
                      Text(
                        'Select a day',
                        style: TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _DaySelector(
                    days: days,
                    selectedIndex: selectedDayIndex,
                    onSelected: (index) {
                      setState(() => selectedDayIndex = index);
                    },
                  ),
                  const SizedBox(height: 16),
                  _TrainingDayCard(day: days[selectedDayIndex]),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AdjustPlanSheet extends StatefulWidget {
  final List<Map<String, dynamic>> days;

  const _AdjustPlanSheet({required this.days});

  @override
  State<_AdjustPlanSheet> createState() => _AdjustPlanSheetState();
}

class _AdjustPlanSheetState extends State<_AdjustPlanSheet> {
  static const List<Map<String, String>> _reasons = <Map<String, String>>[
    <String, String>{
      'code': 'too_difficult',
      'label': 'The plan is too difficult',
    },
    <String, String>{'code': 'too_easy', 'label': 'The plan is too easy'},
    <String, String>{
      'code': 'dislike_exercise',
      'label': "I don't like some exercises",
    },
    <String, String>{
      'code': 'missing_equipment',
      'label': "I don't have the required equipment",
    },
    <String, String>{
      'code': 'time_changed',
      'label': 'My available training time changed',
    },
    <String, String>{
      'code': 'physical_limitation',
      'label': 'I have new pain or a physical limitation',
    },
    <String, String>{'code': 'other', 'label': 'Other'},
  ];

  String? _selectedReasonCode;
  String? _selectedReasonLabel;

  int? _selectedDayNumber;
  String? _selectedExerciseName;

  final TextEditingController _noteController = TextEditingController();

  final TextEditingController _minutesController = TextEditingController();

  @override
  void dispose() {
    _noteController.dispose();
    _minutesController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _exerciseTargets {
    final List<Map<String, dynamic>> targets = <Map<String, dynamic>>[];

    for (final Map<String, dynamic> day in widget.days) {
      final int dayNumber = (day['day_number'] as num?)?.toInt() ?? 0;

      final List<Map<String, dynamic>> exercises =
          (day['training_exercises'] as List<Map<String, dynamic>>?) ??
          <Map<String, dynamic>>[];

      for (final Map<String, dynamic> exercise in exercises) {
        final String name = exercise['exercise_name']?.toString() ?? 'Exercise';

        targets.add(<String, dynamic>{
          'day_number': dayNumber,
          'exercise_name': name,
        });
      }
    }

    return targets;
  }

  bool get _needsExerciseTarget {
    return _selectedReasonCode == 'too_difficult' ||
        _selectedReasonCode == 'too_easy' ||
        _selectedReasonCode == 'dislike_exercise' ||
        _selectedReasonCode == 'missing_equipment';
  }

  bool get _canSubmit {
    if (_selectedReasonCode == null) return false;

    if (_needsExerciseTarget) {
      return _selectedDayNumber != null &&
          (_selectedExerciseName?.isNotEmpty ?? false);
    }

    if (_selectedReasonCode == 'time_changed') {
      final int? minutes = int.tryParse(_minutesController.text.trim());

      return minutes != null && minutes >= 15 && minutes <= 180;
    }

    if (_selectedReasonCode == 'physical_limitation' ||
        _selectedReasonCode == 'other') {
      return _noteController.text.trim().isNotEmpty;
    }

    return true;
  }

  void _chooseReason(String code, String label) {
    setState(() {
      _selectedReasonCode = code;
      _selectedReasonLabel = label;
      _selectedDayNumber = null;
      _selectedExerciseName = null;
      _noteController.clear();
      _minutesController.clear();
    });
  }

  void _submit() {
    if (!_canSubmit) return;

    final int? newMinutes = _selectedReasonCode == 'time_changed'
        ? int.tryParse(_minutesController.text.trim())
        : null;

    final String targetLabel =
        _selectedDayNumber != null &&
            (_selectedExerciseName?.isNotEmpty ?? false)
        ? 'Day $_selectedDayNumber · $_selectedExerciseName'
        : '';

    Navigator.of(context).pop(<String, dynamic>{
      'reason_code': _selectedReasonCode,
      'reason_label': _selectedReasonLabel,
      'day_number': _selectedDayNumber,
      'exercise_name': _selectedExerciseName,
      'target_label': targetLabel,
      'user_note': _noteController.text.trim(),
      'new_session_minutes': newMinutes,
    });
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          24 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Text(
                'Adjust My Plan',
                style: TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 7),
              const Text(
                'Tell MuscleUp why you want a change, then identify the exact part of the plan when needed.',
                style: TextStyle(height: 1.45, color: AppTheme.textSecondary),
              ),
              const SizedBox(height: 18),

              if (_selectedReasonCode == null)
                _buildReasonStep()
              else
                _buildDetailStep(),

              if (_selectedReasonCode != null) ...<Widget>[
                const SizedBox(height: 20),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          setState(() {
                            _selectedReasonCode = null;
                            _selectedReasonLabel = null;
                            _selectedDayNumber = null;
                            _selectedExerciseName = null;
                            _noteController.clear();
                            _minutesController.clear();
                          });
                        },
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: const Text('Back'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        onPressed: _canSubmit ? _submit : null,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.goldSurface,
                          foregroundColor: AppTheme.brightGold,
                          side: const BorderSide(color: AppTheme.deepGold),
                          minimumSize: const Size.fromHeight(52),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: const Text(
                          'Update My Plan',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ],
                ),
              ],

              const SizedBox(height: 10),
              const Text(
                'Your current plan stays active until a replacement is successfully created.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildReasonStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Text(
          'Why do you want to adjust your plan?',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: AppTheme.textPrimary,
          ),
        ),
        const SizedBox(height: 12),
        ..._reasons.map((Map<String, String> reason) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => _chooseReason(reason['code']!, reason['label']!),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 15,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.background,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.border),
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          reason['label']!,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.arrow_forward_ios,
                        size: 16,
                        color: AppTheme.textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildDetailStep() {
    if (_needsExerciseTarget) {
      final String title;

      switch (_selectedReasonCode) {
        case 'too_difficult':
          title = 'Which exercise feels too difficult?';
          break;
        case 'too_easy':
          title = 'Which exercise feels too easy?';
          break;
        case 'dislike_exercise':
          title = 'Which exercise do you want changed?';
          break;
        case 'missing_equipment':
          title = 'Which exercise needs equipment you do not have?';
          break;
        default:
          title = 'Which exercise should change?';
      }

      return _buildExerciseTargetStep(title);
    }

    if (_selectedReasonCode == 'time_changed') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            'How much time do you have per session now?',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _minutesController,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Example: 45',
              suffixText: 'minutes',
              filled: true,
              fillColor: AppTheme.background,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: AppTheme.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: AppTheme.border),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Use a value between 15 and 180 minutes.',
            style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
          ),
        ],
      );
    }

    if (_selectedReasonCode == 'physical_limitation') {
      return _buildNoteStep(
        title: 'What changed physically?',
        hint: 'Example: Overhead pressing bothers my right shoulder.',
      );
    }

    return _buildNoteStep(
      title: 'What would you like changed?',
      hint: 'Tell MuscleUp what is not working for you.',
    );
  }

  Widget _buildExerciseTargetStep(String title) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: AppTheme.textPrimary,
          ),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _selectedDayNumber == null
              ? null
              : '$_selectedDayNumber::$_selectedExerciseName',
          isExpanded: true,
          decoration: InputDecoration(
            hintText: 'Select exercise',
            filled: true,
            fillColor: AppTheme.background,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: AppTheme.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: AppTheme.border),
            ),
          ),
          items: _exerciseTargets.map<DropdownMenuItem<String>>((
            Map<String, dynamic> target,
          ) {
            final int dayNumber = target['day_number'] as int;

            final String name = target['exercise_name'].toString();

            return DropdownMenuItem<String>(
              value: '$dayNumber::$name',
              child: Text('Day $dayNumber · $name'),
            );
          }).toList(),
          onChanged: (String? value) {
            if (value == null) return;

            final int splitIndex = value.indexOf('::');

            if (splitIndex <= 0) return;

            setState(() {
              _selectedDayNumber = int.tryParse(value.substring(0, splitIndex));

              _selectedExerciseName = value.substring(splitIndex + 2);
            });
          },
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _noteController,
          maxLines: 3,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: 'Optional: tell us what specifically is wrong.',
            filled: true,
            fillColor: AppTheme.background,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: AppTheme.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: AppTheme.border),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNoteStep({required String title, required String hint}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: AppTheme.textPrimary,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _noteController,
          maxLines: 4,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: hint,
            filled: true,
            fillColor: AppTheme.background,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: AppTheme.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: AppTheme.border),
            ),
          ),
        ),
      ],
    );
  }
}

class _PlanSummary extends StatelessWidget {
  final Map<String, dynamic> plan;

  const _PlanSummary({required this.plan});

  @override
  Widget build(BuildContext context) {
    final goal = _humanizePlanValue(
      plan['goal']?.toString() ?? 'Personalized Training',
    );
    final level = _humanizePlanValue(
      plan['experience_level']?.toString() ?? 'Personalized',
    );
    final weeks = (plan['cycle_weeks'] as num?)?.toInt() ?? 0;

    return _Panel(
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: AppTheme.primaryGreen.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.fitness_center_rounded,
              color: AppTheme.primaryGreen,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  goal,
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '$level • $weeks-week intelligent cycle',
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 7),
                const Text(
                  'Built from your profile, priorities and training strategy.',
                  style: TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 11,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DaySelector extends StatelessWidget {
  final List<Map<String, dynamic>> days;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  const _DaySelector({
    required this.days,
    required this.selectedIndex,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    if (days.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 8.0;
        final count = days.length;
        final available = constraints.maxWidth;
        final fittedWidth = (available - gap * (count - 1)) / count;
        final canFit = fittedWidth >= 72;

        Widget buildDay(int index, {double? width}) {
          final day = days[index];
          final active = selectedIndex == index;
          final number = (day['day_number'] as num?)?.toInt() ?? index + 1;
          final focus = day['focus']?.toString().trim() ?? '';

          return SizedBox(
            width: width,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => onSelected(index),
                borderRadius: BorderRadius.circular(16),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: active ? AppTheme.primaryGreen : AppTheme.card,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: active ? AppTheme.primaryGreen : AppTheme.border,
                    ),
                    boxShadow: active
                        ? [
                            BoxShadow(
                              color: AppTheme.primaryGreen.withValues(
                                alpha: .14,
                              ),
                              blurRadius: 14,
                              offset: const Offset(0, 5),
                            ),
                          ]
                        : null,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'DAY $number',
                        maxLines: 1,
                        style: TextStyle(
                          color: active ? Colors.white : AppTheme.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          letterSpacing: .4,
                        ),
                      ),
                      if (focus.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          focus,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: active
                                ? Colors.white.withValues(alpha: .82)
                                : AppTheme.textSecondary,
                            fontSize: 9.5,
                            height: 1.15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        if (canFit) {
          return Row(
            children: List.generate(count, (index) {
              return Padding(
                padding: EdgeInsets.only(right: index == count - 1 ? 0 : gap),
                child: buildDay(index, width: fittedWidth),
              );
            }),
          );
        }

        return SizedBox(
          height: 62,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: count,
            separatorBuilder: (_, _) => const SizedBox(width: gap),
            itemBuilder: (_, index) => buildDay(index, width: 92),
          ),
        );
      },
    );
  }
}

class _TrainingDayCard extends StatelessWidget {
  final Map<String, dynamic> day;

  const _TrainingDayCard({required this.day});

  @override
  Widget build(BuildContext context) {
    final dayNumber = (day['day_number'] as num?)?.toInt() ?? 0;
    final title = day['title']?.toString() ?? 'Training Day';
    final focus = day['focus']?.toString().trim() ?? '';
    final sessionStrategy = day['session_strategy']?.toString().trim() ?? '';
    final exercises =
        (day['training_exercises'] as List<Map<String, dynamic>>?) ?? [];

    final primaryMuscles = <String>[];
    for (final exercise in exercises) {
      for (final muscle in _stringList(exercise['primary_muscles'])) {
        if (!primaryMuscles
            .map((e) => e.toLowerCase())
            .contains(muscle.toLowerCase())) {
          primaryMuscles.add(muscle);
        }
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppTheme.card,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppTheme.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppTheme.primaryGreen.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$dayNumber',
                      style: const TextStyle(
                        color: AppTheme.primaryGreen,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'SESSION STRATEGY',
                          style: TextStyle(
                            color: AppTheme.primaryGreen,
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.1,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          title,
                          style: const TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        if (focus.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            focus,
                            style: const TextStyle(
                              color: AppTheme.textSecondary,
                              fontSize: 13,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              if (primaryMuscles.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Divider(height: 1, color: AppTheme.border),
                const SizedBox(height: 14),
                const Text(
                  'Priority muscles',
                  style: TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: primaryMuscles
                      .take(4)
                      .map(
                        (muscle) => _MuscleChip(label: muscle, primary: true),
                      )
                      .toList(),
                ),
              ],
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.background,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppTheme.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.auto_awesome_rounded,
                          size: 17,
                          color: AppTheme.primaryGreen,
                        ),
                        SizedBox(width: 7),
                        Text(
                          'TRAINING PLAN STRATEGY',
                          style: TextStyle(
                            color: AppTheme.primaryGreen,
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            letterSpacing: .9,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    Text(
                      sessionStrategy.isNotEmpty
                          ? sessionStrategy
                          : (exercises.isEmpty
                                ? 'This session will be organized around its primary training priority.'
                                : 'The session progresses from priority work to supporting volume while managing fatigue.'),
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 12.5,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            const Expanded(
              child: Text(
                'WORKOUT',
                style: TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  letterSpacing: .8,
                ),
              ),
            ),
            Text(
              '${exercises.length} exercises',
              style: const TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (exercises.isEmpty)
          const _Panel(
            child: Text(
              'No exercises added yet.',
              style: TextStyle(color: AppTheme.textSecondary),
            ),
          )
        else
          ...List.generate(
            exercises.length,
            (index) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _ExerciseCard(
                number: index + 1,
                exercise: exercises[index],
              ),
            ),
          ),
      ],
    );
  }
}

class _ExerciseLibrarySheet extends StatefulWidget {
  const _ExerciseLibrarySheet({required this.exercises});

  final List<CanonicalExercise> exercises;

  @override
  State<_ExerciseLibrarySheet> createState() => _ExerciseLibrarySheetState();
}

class _ExerciseLibrarySheetState extends State<_ExerciseLibrarySheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final visible = widget.exercises
        .where((exercise) {
          if (query.isEmpty) return true;
          return exercise.displayName.toLowerCase().contains(query) ||
              exercise.slug.toLowerCase().contains(query) ||
              exercise.aliases.any(
                (alias) => alias.toLowerCase().contains(query),
              );
        })
        .toList(growable: false);

    return SafeArea(
      child: FractionallySizedBox(
        heightFactor: .92,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Exercise Library',
                          style: TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      Text(
                        '${widget.exercises.length} exercises',
                        style: const TextStyle(
                          color: AppTheme.textSecondary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('exercise-library-search'),
                    onChanged: (value) => setState(() => _query = value),
                    decoration: const InputDecoration(
                      hintText: 'Search by name, slug, or alias',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.separated(
                key: const Key('exercise-library-list'),
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
                itemCount: visible.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final exercise = visible[index];
                  final anatomy = ExerciseAnatomyService.resolveTrainingArtwork(
                    canonicalId: exercise.canonicalId,
                    asset: exercise.maleAnatomyAsset,
                    status: exercise.maleAnatomyStatus,
                  );
                  return _ExerciseLibraryTile(
                    exercise: exercise,
                    anatomyAsset: anatomy,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExerciseLibraryTile extends StatelessWidget {
  const _ExerciseLibraryTile({
    required this.exercise,
    required this.anatomyAsset,
  });

  final CanonicalExercise exercise;
  final String? anatomyAsset;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.card,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ExerciseDetailScreen(
                exercise: <String, dynamic>{
                  'exercise_id': exercise.canonicalId,
                  'exercise_name': exercise.displayName,
                  'canonical_exercise_name': exercise.displayName,
                  'primary_muscles': exercise.primaryMuscles,
                  'secondary_muscles': exercise.secondaryMuscles,
                  'resolved_anatomy_asset': anatomyAsset,
                  'video_url': exercise.videoAsset,
                },
              ),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 76,
                height: 76,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: AppTheme.background,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.border),
                ),
                child: anatomyAsset == null
                    ? const Icon(
                        Icons.access_time_rounded,
                        color: AppTheme.textSecondary,
                      )
                    : Image.asset(
                        anatomyAsset!,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.access_time_rounded,
                          color: AppTheme.textSecondary,
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      exercise.displayName,
                      style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      exercise.slug,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      anatomyAsset == null
                          ? 'Anatomy coming soon'
                          : 'Anatomy available',
                      style: TextStyle(
                        color: anatomyAsset == null
                            ? AppTheme.textSecondary
                            : AppTheme.primaryGreen,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppTheme.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExerciseCard extends StatelessWidget {
  final int number;
  final Map<String, dynamic> exercise;

  const _ExerciseCard({required this.number, required this.exercise});

  @override
  Widget build(BuildContext context) {
    final name =
        exercise['canonical_exercise_name']?.toString().trim().isNotEmpty ==
            true
        ? exercise['canonical_exercise_name'].toString()
        : exercise['exercise_name']?.toString() ?? 'Exercise';
    final sets = (exercise['sets'] as num?)?.toInt() ?? 0;
    final reps = exercise['reps']?.toString() ?? '';
    final restSeconds = (exercise['rest_seconds'] as num?)?.toInt();
    final primary = _stringList(exercise['primary_muscles']);
    final secondary = _stringList(exercise['secondary_muscles']);
    final effect = exercise['exercise_effect']?.toString().trim() ?? '';
    final adaptation = exercise['intended_adaptation']?.toString().trim() ?? '';
    final resolvedAnatomy = exercise['resolved_anatomy_asset']
        ?.toString()
        .trim();
    final anatomyAsset = resolvedAnatomy != null && resolvedAnatomy.isNotEmpty
        ? resolvedAnatomy
        : null;

    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ExerciseDetailScreen(exercise: exercise),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: AppTheme.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppTheme.border),
        ),
        child: Row(
          children: [
            if (anatomyAsset != null) ...[
              Container(
                width: 86,
                height: 86,
                decoration: BoxDecoration(
                  color: AppTheme.background,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTheme.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: Image.asset(
                  anatomyAsset,
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
              const SizedBox(width: 13),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (exercise['library_matched'] == true) ...[
                    const SizedBox(height: 4),
                    Text(
                      anatomyAsset == null
                          ? 'Matched to exercise catalog'
                          : 'Catalog anatomy available',
                      style: const TextStyle(
                        color: AppTheme.primaryGreen,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  const SizedBox(height: 5),
                  Text(
                    '$sets sets × $reps reps'
                    '${restSeconds == null ? '' : '  •  ${_formatRest(restSeconds)} rest'}',
                    style: const TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  if (primary.isNotEmpty || secondary.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 5,
                      children: [
                        ...primary
                            .take(2)
                            .map((m) => _MuscleChip(label: m, primary: true)),
                        ...secondary
                            .take(1)
                            .map((m) => _MuscleChip(label: m, primary: false)),
                      ],
                    ),
                  ],
                  if (effect.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.background,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Text(
                                'EFFECT',
                                style: TextStyle(
                                  color: AppTheme.primaryGreen,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: .8,
                                ),
                              ),
                              if (adaptation.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.primaryGreen.withValues(
                                      alpha: .10,
                                    ),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    adaptation,
                                    style: const TextStyle(
                                      color: AppTheme.primaryGreen,
                                      fontSize: 9,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            effect,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppTheme.textSecondary,
                              fontSize: 11.5,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppTheme.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

class ExerciseDetailScreen extends StatelessWidget {
  final Map<String, dynamic> exercise;

  const ExerciseDetailScreen({super.key, required this.exercise});

  @override
  Widget build(BuildContext context) {
    final name =
        exercise['canonical_exercise_name']?.toString().trim().isNotEmpty ==
            true
        ? exercise['canonical_exercise_name'].toString()
        : exercise['exercise_name']?.toString() ?? 'Exercise';
    final sets = (exercise['sets'] as num?)?.toInt() ?? 0;
    final reps = exercise['reps']?.toString() ?? '';
    final restSeconds = (exercise['rest_seconds'] as num?)?.toInt();
    final weight = exercise['suggested_weight'];
    final weightUnit = exercise['weight_unit']?.toString() ?? 'lb';
    final primary = _stringList(exercise['primary_muscles']);
    final secondary = _stringList(exercise['secondary_muscles']);
    final effect = exercise['exercise_effect']?.toString().trim() ?? '';
    final resolvedAnatomy = exercise['resolved_anatomy_asset']
        ?.toString()
        .trim();
    final anatomyAsset = resolvedAnatomy != null && resolvedAnatomy.isNotEmpty
        ? resolvedAnatomy
        : null;

    return DefaultTabController(
      length: 5,
      child: Scaffold(
        backgroundColor: AppTheme.background,
        appBar: AppBar(
          title: const Text(
            'Exercise Detail',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          backgroundColor: AppTheme.background,
          foregroundColor: AppTheme.textPrimary,
          elevation: 0,
        ),
        body: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _StatGrid(
                    sets: sets,
                    reps: reps,
                    restSeconds: restSeconds,
                    weight: weight,
                    weightUnit: weightUnit,
                  ),
                  const SizedBox(height: 18),
                  Container(
                    decoration: BoxDecoration(
                      color: AppTheme.card,
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(color: AppTheme.border),
                    ),
                    child: const TabBar(
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      indicatorColor: AppTheme.primaryGreen,
                      labelColor: AppTheme.primaryGreen,
                      unselectedLabelColor: AppTheme.textSecondary,
                      dividerColor: Colors.transparent,
                      tabs: [
                        Tab(text: 'Overview'),
                        Tab(text: 'Muscles'),
                        Tab(text: 'Video'),
                        Tab(text: 'How to Perform'),
                        Tab(text: 'Effect'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 610,
                    child: TabBarView(
                      physics: const NeverScrollableScrollPhysics(),
                      children: [
                        _OverviewTab(
                          name: name,
                          primary: primary,
                          secondary: secondary,
                        ),
                        _MusclesTab(
                          exerciseName: name,
                          anatomyAsset: anatomyAsset,
                          primary: primary,
                          secondary: secondary,
                        ),
                        _VideoTab(
                          name: name,
                          videoUrl: exercise['video_url']?.toString(),
                        ),
                        _HowToTab(name: name),
                        _EffectTab(effect: effect),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatGrid extends StatelessWidget {
  final int sets;
  final String reps;
  final int? restSeconds;
  final dynamic weight;
  final String weightUnit;

  const _StatGrid({
    required this.sets,
    required this.reps,
    required this.restSeconds,
    required this.weight,
    required this.weightUnit,
  });

  @override
  Widget build(BuildContext context) {
    return _Panel(
      child: Row(
        children: [
          Expanded(
            child: _MiniStat(
              icon: Icons.layers_rounded,
              value: '$sets',
              label: 'Sets',
            ),
          ),
          _divider(),
          Expanded(
            child: _MiniStat(
              icon: Icons.repeat_rounded,
              value: reps,
              label: 'Reps',
            ),
          ),
          _divider(),
          Expanded(
            child: _MiniStat(
              icon: Icons.timer_outlined,
              value: restSeconds == null ? '—' : _formatRest(restSeconds!),
              label: 'Rest',
            ),
          ),
          _divider(),
          Expanded(
            child: _MiniStat(
              icon: Icons.fitness_center_rounded,
              value: weight == null ? 'Auto' : '$weight $weightUnit',
              label: 'Weight',
            ),
          ),
        ],
      ),
    );
  }

  Widget _divider() => Container(width: 1, height: 44, color: AppTheme.border);
}

class _MiniStat extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;

  const _MiniStat({
    required this.icon,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, color: AppTheme.primaryGreen, size: 20),
        const SizedBox(height: 5),
        Text(
          value,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppTheme.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(color: AppTheme.textSecondary, fontSize: 10),
        ),
      ],
    );
  }
}

class _OverviewTab extends StatelessWidget {
  final String name;
  final List<String> primary;
  final List<String> secondary;

  const _OverviewTab({
    required this.name,
    required this.primary,
    required this.secondary,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      children: [
        _Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'About this exercise',
                style: TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                primary.isEmpty
                    ? '$name is part of your personalized training plan.'
                    : '$name primarily targets ${primary.join(', ')}'
                          '${secondary.isEmpty ? '.' : ' and also uses ${secondary.join(', ')}.'}',
                style: const TextStyle(
                  color: AppTheme.textSecondary,
                  height: 1.55,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _MuscleLegend(primary: primary, secondary: secondary),
      ],
    );
  }
}

class _MusclesTab extends StatelessWidget {
  final String exerciseName;
  final String? anatomyAsset;
  final List<String> primary;
  final List<String> secondary;

  const _MusclesTab({
    required this.exerciseName,
    required this.anatomyAsset,
    required this.primary,
    required this.secondary,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      children: [
        _Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.track_changes_rounded,
                    color: AppTheme.primaryGreen,
                  ),
                  SizedBox(width: 9),
                  Text(
                    'Muscles Worked',
                    style: TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (anatomyAsset != null)
                Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(maxHeight: 470),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppTheme.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Image.asset(
                    anatomyAsset!,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const _NoCanonicalAnatomy(),
                  ),
                )
              else
                const _NoCanonicalAnatomy(),
              const SizedBox(height: 16),
              _MuscleLegend(primary: primary, secondary: secondary),
            ],
          ),
        ),
      ],
    );
  }
}

class _NoCanonicalAnatomy extends StatelessWidget {
  const _NoCanonicalAnatomy();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
      decoration: BoxDecoration(
        color: AppTheme.background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: const Text(
        'Anatomy coming soon',
        textAlign: TextAlign.center,
        style: TextStyle(color: AppTheme.textSecondary, height: 1.4),
      ),
    );
  }
}

class _MuscleLegend extends StatelessWidget {
  final List<String> primary;
  final List<String> secondary;

  const _MuscleLegend({required this.primary, required this.secondary});

  @override
  Widget build(BuildContext context) {
    if (primary.isEmpty && secondary.isEmpty) {
      return const _Panel(
        child: Text(
          'Target-muscle data is not available for this exercise yet.',
          style: TextStyle(color: AppTheme.textSecondary, height: 1.5),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (primary.isNotEmpty) ...[
          const _LegendTitle(color: AppTheme.primaryGreen, title: 'Primary'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: primary
                .map((m) => _MuscleChip(label: m, primary: true))
                .toList(),
          ),
        ],
        if (primary.isNotEmpty && secondary.isNotEmpty)
          const SizedBox(height: 16),
        if (secondary.isNotEmpty) ...[
          _LegendTitle(
            color: AppTheme.primaryGreen.withValues(alpha: .45),
            title: 'Secondary',
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: secondary
                .map((m) => _MuscleChip(label: m, primary: false))
                .toList(),
          ),
        ],
      ],
    );
  }
}

class _LegendTitle extends StatelessWidget {
  final Color color;
  final String title;

  const _LegendTitle({required this.color, required this.title});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 7),
        Text(
          title,
          style: const TextStyle(
            color: AppTheme.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

class _VideoTab extends StatelessWidget {
  final String name;
  final String? videoUrl;

  const _VideoTab({required this.name, required this.videoUrl});

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      children: [
        ExerciseVideoPlayer(exerciseName: name, existingVideoUrl: videoUrl),
      ],
    );
  }
}

class _HowToTab extends StatelessWidget {
  final String name;

  const _HowToTab({required this.name});

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      children: [
        _Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'How to Perform',
                style: TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 14),
              _Step(number: 1, text: 'Set up in a stable starting position.'),
              _Step(
                number: 2,
                text:
                    'Use a controlled range of motion and keep your body aligned.',
              ),
              _Step(
                number: 3,
                text:
                    'Control the lowering phase instead of dropping the weight.',
              ),
              _Step(
                number: 4,
                text:
                    'Finish each repetition with control and consistent breathing.',
              ),
              const SizedBox(height: 10),
              Text(
                'Exercise-specific coaching for $name can be connected to the AI exercise library next.',
                style: const TextStyle(
                  color: AppTheme.textSecondary,
                  height: 1.5,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EffectTab extends StatelessWidget {
  final String effect;

  const _EffectTab({required this.effect});

  @override
  Widget build(BuildContext context) {
    final value = effect.trim();

    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      children: [
        _Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.auto_graph_rounded, color: AppTheme.primaryGreen),
                  SizedBox(width: 9),
                  Text(
                    'Training Effect',
                    style: TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                value.isNotEmpty
                    ? value
                    : 'Training effect will appear once this exercise is fully mapped in the Exercise Library.',
                style: const TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 14,
                  height: 1.55,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  final int number;
  final String text;

  const _Step({required this.number, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 27,
            height: 27,
            decoration: const BoxDecoration(
              color: AppTheme.primaryGreen,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              '$number',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                text,
                style: const TextStyle(
                  color: AppTheme.textSecondary,
                  height: 1.45,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MuscleChip extends StatelessWidget {
  final String label;
  final bool primary;

  const _MuscleChip({required this.label, required this.primary});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: AppTheme.primaryGreen.withValues(alpha: primary ? .16 : .07),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: AppTheme.primaryGreen.withValues(alpha: primary ? .34 : .16),
        ),
      ),
      child: Text(
        _prettyMuscle(label),
        style: TextStyle(
          color: primary ? AppTheme.primaryGreen : AppTheme.textSecondary,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _EmptyTrainingPlan extends StatelessWidget {
  final bool generating;
  final VoidCallback onGenerate;

  const _EmptyTrainingPlan({
    required this.generating,
    required this.onGenerate,
  });

  @override
  Widget build(BuildContext context) {
    return _Panel(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 28),
        child: Column(
          children: [
            Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(
                color: AppTheme.primaryGreen.withValues(alpha: .12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.auto_awesome_rounded,
                color: AppTheme.primaryGreen,
                size: 30,
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'No active Training Plan yet',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Create a personalized training cycle using your My Foundation data and the new Strategy Engine.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.textSecondary, height: 1.5),
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: generating ? null : onGenerate,
              icon: generating
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.auto_awesome_outlined),
              label: Text(
                generating
                    ? 'Building your plan...'
                    : 'Generate My Training Plan',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.goldSurface,
                foregroundColor: AppTheme.brightGold,
                side: const BorderSide(color: AppTheme.deepGold),
                minimumSize: const Size.fromHeight(54),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Info extends StatelessWidget {
  final String title;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _Info({
    required this.title,
    required this.text,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 60),
      child: _Panel(
        child: Column(
          children: [
            const Icon(
              Icons.fitness_center_outlined,
              size: 42,
              color: AppTheme.primaryGreen,
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(
                height: 1.5,
                color: AppTheme.textSecondary,
              ),
            ),
            if (actionLabel != null) ...[
              const SizedBox(height: 18),
              FilledButton.icon(
                key: const Key('training-plan-retry'),
                onPressed: onAction,
                icon: onAction == null
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppTheme.textOnDark,
                        ),
                      )
                    : const Icon(Icons.refresh_rounded),
                label: Text(actionLabel!),
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.goldSurface,
                  foregroundColor: AppTheme.brightGold,
                  disabledBackgroundColor: AppTheme.goldSurface,
                  disabledForegroundColor: AppTheme.brightGold,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 16,
                  ),
                  side: const BorderSide(color: AppTheme.deepGold),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  final Widget child;

  const _Panel({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.border),
      ),
      child: child,
    );
  }
}

List<String> _stringList(dynamic value) {
  if (value == null) return [];

  if (value is List) {
    return value
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  final text = value.toString().trim();
  if (text.isEmpty) return [];

  return text
      .replaceAll('[', '')
      .replaceAll(']', '')
      .split(',')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();
}

String _formatRest(int seconds) {
  if (seconds < 60) return '${seconds}s';

  final minutes = seconds ~/ 60;
  final remainder = seconds % 60;

  if (remainder == 0) return '${minutes}m';
  return '${minutes}m ${remainder}s';
}

String _prettyMuscle(String raw) {
  final cleaned = raw.replaceAll('_', ' ').trim();
  if (cleaned.isEmpty) return cleaned;

  return cleaned
      .split(' ')
      .where((w) => w.isNotEmpty)
      .map((w) => '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
      .join(' ');
}
