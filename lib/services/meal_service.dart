import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/meal_photo_config.dart';
import '../models/meal_analysis_result.dart';

class MealService {
  final SupabaseClient _supabase = Supabase.instance.client;

  /// True for legacy rows that stored a permanent public URL.
  static bool isLegacyPublicUrl(String value) =>
      value.startsWith('http://') || value.startsWith('https://');

  /// True for private object paths created by [uploadMealImage]:
  /// `uploads/<userId>/<file>`.
  static bool isPrivateObjectPath(String value, String userId) =>
      !isLegacyPublicUrl(value) &&
      value.startsWith('uploads/$userId/') &&
      !value.contains('..');

  /// Uploads a (metadata-stripped) photo to the private bucket and returns the
  /// object PATH. Never returns a public or signed URL (ADR 0017).
  Future<String> uploadMealImage({
    required Uint8List imageBytes,
    required String extension,
    required String contentType,
  }) async {
    try {
      final user = _supabase.auth.currentUser;

      if (user == null) {
        throw Exception('User is not logged in');
      }

      final String fileName =
          '${DateTime.now().millisecondsSinceEpoch}.$extension';

      final String storagePath = 'uploads/${user.id}/$fileName';

      await _supabase.storage
          .from(MealPhotoConfig.bucket)
          .uploadBinary(
            storagePath,
            imageBytes,
            fileOptions: FileOptions(
              // Private photos must not sit in shared caches.
              cacheControl: 'private, max-age=0, no-store',
              upsert: false,
              contentType: contentType,
            ),
          );

      return storagePath;
    } catch (error) {
      // Never log storage paths or URLs.
      debugPrint('UPLOAD ERROR: ${error.runtimeType}');
      rethrow;
    }
  }

  /// Short-lived signed URL for a private meal photo, or null when the row has
  /// no photo, a legacy public URL, or a path that does not belong to the user.
  Future<String?> signedImageUrl(String? storedValue) async {
    final user = _supabase.auth.currentUser;
    final value = storedValue?.trim() ?? '';
    if (user == null || value.isEmpty) return null;
    if (!isPrivateObjectPath(value, user.id)) return null;
    try {
      return await _supabase.storage
          .from(MealPhotoConfig.bucket)
          .createSignedUrl(value, MealPhotoConfig.signedUrlSeconds);
    } catch (error) {
      debugPrint('SIGNED URL ERROR: ${error.runtimeType}');
      return null;
    }
  }

  /// Deletes only the photo of a meal scan; the nutrition result is kept.
  Future<void> deleteMealPhoto(String id) async {
    final user = _supabase.auth.currentUser;
    if (user == null) {
      throw Exception('User is not logged in');
    }
    final Map<String, dynamic>? row = await _supabase
        .from('meal_scans')
        .select('image_path')
        .eq('id', id)
        .eq('user_id', user.id)
        .maybeSingle();
    final String path = row?['image_path']?.toString() ?? '';
    if (isPrivateObjectPath(path, user.id)) {
      await _supabase.storage.from(MealPhotoConfig.bucket).remove([path]);
    }
    if (path.isNotEmpty) {
      await _supabase
          .from('meal_scans')
          .update({'image_path': ''})
          .eq('id', id)
          .eq('user_id', user.id);
    }
  }

  /// [imagePath] is a private object path, or '' when no photo is stored
  /// (photo storage disabled). '' is used instead of null because the
  /// production nullability of `meal_scans.image_path` is unverified.
  Future<String> saveMeal({
    required MealAnalysisResult result,
    required String imagePath,
  }) async {
    try {
      final user = _supabase.auth.currentUser;

      if (user == null) {
        throw Exception('User is not logged in');
      }

      final saved = await _supabase
          .from('meal_scans')
          .insert({
            'user_id': user.id,
            'meal_name': result.mealName,
            'calories': result.calories,
            'protein': result.protein,
            'carbs': result.carbs,
            'fat': result.fat,
            'detected_foods': result.detectedFoods,
            'confidence': result.confidence,
            'image_path': imagePath,
          })
          .select('id')
          .single();

      debugPrint('MEAL SAVED SUCCESSFULLY');
      return saved['id'].toString();
    } catch (error, stackTrace) {
      debugPrint('SAVE MEAL ERROR: $error');
      debugPrint('STACK TRACE: $stackTrace');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> getRecentMeals({int limit = 10}) async {
    try {
      final user = _supabase.auth.currentUser;

      if (user == null) {
        throw Exception('User is not logged in');
      }

      final List<Map<String, dynamic>> data = await _supabase
          .from('meal_scans')
          .select()
          .eq('user_id', user.id)
          .order('created_at', ascending: false)
          .limit(limit);

      return data;
    } catch (error, stackTrace) {
      debugPrint('LOAD RECENT MEALS ERROR: $error');
      debugPrint('STACK TRACE: $stackTrace');
      rethrow;
    }
  }

  Future<Map<String, dynamic>?> getMeal(String id) async {
    try {
      final user = _supabase.auth.currentUser;

      if (user == null) {
        throw Exception('User is not logged in');
      }

      final Map<String, dynamic>? data = await _supabase
          .from('meal_scans')
          .select()
          .eq('id', id)
          .eq('user_id', user.id)
          .maybeSingle();

      return data;
    } catch (error, stackTrace) {
      debugPrint('GET MEAL ERROR: $error');
      debugPrint('STACK TRACE: $stackTrace');
      rethrow;
    }
  }

  Future<void> deleteMeal(String id) async {
    try {
      final user = _supabase.auth.currentUser;

      if (user == null) {
        throw Exception('User is not logged in');
      }

      // Remove the private photo first so no orphaned image remains.
      try {
        await deleteMealPhoto(id);
      } catch (error) {
        debugPrint('DELETE MEAL PHOTO ERROR: ${error.runtimeType}');
      }

      await _supabase
          .from('meal_scans')
          .delete()
          .eq('id', id)
          .eq('user_id', user.id);

      debugPrint('MEAL DELETED SUCCESSFULLY');
    } catch (error, stackTrace) {
      debugPrint('DELETE MEAL ERROR: $error');
      debugPrint('STACK TRACE: $stackTrace');
      rethrow;
    }
  }

  Future<void> deleteAllMeals() async {
    try {
      final user = _supabase.auth.currentUser;

      if (user == null) {
        throw Exception('User is not logged in');
      }

      final List<Map<String, dynamic>> rows = await _supabase
          .from('meal_scans')
          .select('image_path')
          .eq('user_id', user.id);
      final paths = rows
          .map((row) => row['image_path']?.toString() ?? '')
          .where((path) => isPrivateObjectPath(path, user.id))
          .toList();
      if (paths.isNotEmpty) {
        try {
          await _supabase.storage.from(MealPhotoConfig.bucket).remove(paths);
        } catch (error) {
          debugPrint('DELETE MEAL PHOTOS ERROR: ${error.runtimeType}');
        }
      }

      await _supabase.from('meal_scans').delete().eq('user_id', user.id);

      debugPrint('ALL USER MEALS DELETED SUCCESSFULLY');
    } catch (error, stackTrace) {
      debugPrint('DELETE ALL MEALS ERROR: $error');
      debugPrint('STACK TRACE: $stackTrace');
      rethrow;
    }
  }
}
