import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';
import 'workout_plan_models.dart';

/// GIF / image size limit for exercise demonstrations (same as the web).
const int kExerciseMediaMaxBytes = 5 * 1024 * 1024;
const List<String> kExerciseMediaExtensions = <String>['gif', 'png', 'jpg', 'jpeg'];

class WorkoutApiException implements Exception {
  WorkoutApiException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Server message from a failed request, or [fallback].
String workoutErrorMessage(Object error, String fallback) {
  if (error is WorkoutApiException) return error.message;
  if (error is DioException) {
    final data = error.response?.data;
    if (data is Map) {
      final msg = workoutText(data['message'] ?? data['error']);
      if (msg.isNotEmpty) return msg;
    }
  }
  return fallback;
}

Map<String, dynamic> _map(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

Map<String, dynamic> _body(Response res, String fallback) {
  final body = res.data;
  if (body is Map && body['success'] == false) {
    throw WorkoutApiException(workoutText(body['message']).isEmpty ? fallback : workoutText(body['message']));
  }
  return _map(body);
}

class WorkoutTemplatePage {
  const WorkoutTemplatePage({
    required this.items,
    required this.total,
    required this.page,
    required this.totalPages,
  });
  final List<Map<String, dynamic>> items;
  final int total;
  final int page;
  final int totalPages;
}

/// Admin workout endpoints, called exactly as the web builder calls them.
class WorkoutPlansApi {
  const WorkoutPlansApi();

  Future<WorkoutTemplatePage> fetchTemplates({
    int page = 1,
    int limit = 20,
    String search = '',
    String level = '',
  }) async {
    final res = await ApiService.get(ApiConstants.workoutTemplates, queryParams: {
      'page': page,
      'limit': limit,
      if (search.trim().isNotEmpty) 'search': search.trim(),
      if (level.isNotEmpty) 'level': level,
      'module': 'nutra',
    });
    final body = _body(res, 'Could not load workout templates.');
    final items = (body['data'] is List ? body['data'] as List : const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    return WorkoutTemplatePage(
      items: items,
      total: workoutInt(body['total']) ?? items.length,
      page: workoutInt(body['page']) ?? page,
      totalPages: workoutInt(body['totalPages']) ?? 1,
    );
  }

  Future<Map<String, dynamic>> fetchTemplate(String id) async {
    final res = await ApiService.get(ApiConstants.workoutTemplateDetails(id));
    final data = _body(res, 'Could not load this template.')['data'];
    if (data is! Map) throw WorkoutApiException('Template not found.');
    return Map<String, dynamic>.from(data);
  }

  Future<Map<String, dynamic>> createTemplate(Map<String, dynamic> payload) async {
    final res = await ApiService.post(ApiConstants.workoutTemplates, data: payload);
    return _map(_body(res, 'Failed to save template')['data']);
  }

  Future<Map<String, dynamic>> updateTemplate(String id, Map<String, dynamic> payload) async {
    final res = await ApiService.put(ApiConstants.workoutTemplateDetails(id), data: payload);
    return _map(_body(res, 'Failed to update template')['data']);
  }

  Future<void> deleteTemplate(String id) async {
    final res = await ApiService.delete(ApiConstants.workoutTemplateDetails(id));
    _body(res, 'Failed to delete template.');
  }

  Future<Map<String, dynamic>> assignTemplate(String id, List<String> memberIds) async {
    final res = await ApiService.post(
      ApiConstants.workoutTemplateAssign(id),
      data: {'memberIds': memberIds},
    );
    return _map(_body(res, 'Failed to assign template')['data']);
  }

  Future<List<WorkoutGoalOption>> fetchGoals() async {
    final res = await ApiService.get(ApiConstants.nutraPlanGoals);
    return parseWorkoutGoalOptions(_body(res, 'Could not load goals.')['data']);
  }

  Future<List<Map<String, dynamic>>> fetchMembers() async {
    final res = await ApiService.get(ApiConstants.nutraAdminMembers);
    final body = res.data;
    final raw = body is Map ? body['data'] : body;
    return (raw is List ? raw : const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  /// The whole organization library (the endpoint pages at 200).
  Future<List<Map<String, dynamic>>> fetchExercises() async {
    const limit = 200;
    final out = <Map<String, dynamic>>[];
    final seen = <String>{};
    for (var page = 1; page <= 50; page++) {
      final res = await ApiService.get(
        ApiConstants.gymExercises,
        queryParams: {'page': page, 'limit': limit},
      );
      final body = res.data;
      final raw = body is Map ? body['data'] : body;
      final items = (raw is List ? raw : const []).whereType<Map>().toList();
      for (final item in items) {
        final m = Map<String, dynamic>.from(item);
        final key = workoutId(m).isNotEmpty ? workoutId(m) : workoutText(m['name']);
        if (seen.add(key)) out.add(m);
      }
      final total = body is Map ? workoutInt(body['total']) : null;
      if (items.length < limit || (total != null && out.length >= total)) break;
    }
    return out;
  }

  Future<Map<String, dynamic>> createExercise(Map<String, dynamic> payload) async {
    final res = await ApiService.post(ApiConstants.gymExercises, data: payload);
    final body = _map(res.data);
    return body['data'] is Map ? Map<String, dynamic>.from(body['data'] as Map) : body;
  }

  /// Uploads a demonstration file; returns the stored URL (`files[0].url`).
  Future<String> uploadMedia({String path = '', List<int>? bytes, required String filename}) async {
    final form = FormData.fromMap({
      'files': bytes != null
          ? MultipartFile.fromBytes(bytes, filename: filename)
          : await MultipartFile.fromFile(path, filename: filename),
    });
    final res = await ApiService.postFormData(ApiConstants.fileUpload, formData: form);
    final body = _map(res.data);
    final files = body['files'];
    if (body['success'] == true && files is List && files.isNotEmpty && files.first is Map) {
      final url = workoutText((files.first as Map)['url']);
      if (url.isNotEmpty) return url;
    }
    throw WorkoutApiException('Upload failed. Please try again.');
  }
}

/// `null` when [sizeBytes] / [filename] are acceptable, else the reason.
String? validateExerciseMedia({required String filename, required int sizeBytes}) {
  final ext = filename.contains('.') ? filename.split('.').last.toLowerCase() : '';
  if (!kExerciseMediaExtensions.contains(ext)) {
    return 'Choose a GIF, PNG or JPG file.';
  }
  if (sizeBytes > kExerciseMediaMaxBytes) {
    return 'File is too large. Max size 5MB.';
  }
  return null;
}

/// Goals and the exercise library, shared by the plans list, the template
/// editor and the Workout Library so a newly created exercise shows up
/// everywhere without reloading.
class WorkoutCatalogue extends ChangeNotifier {
  WorkoutCatalogue({this.api = const WorkoutPlansApi()});

  final WorkoutPlansApi api;

  List<WorkoutGoalOption> goals = const [];
  bool goalsLoaded = false;
  String? goalsError;

  List<Map<String, dynamic>> exercises = const [];
  bool exercisesLoaded = false;
  bool exercisesLoading = false;
  String? exercisesError;

  Future<void> loadGoals({bool force = false}) async {
    if (goalsLoaded && !force) return;
    try {
      goals = await api.fetchGoals();
      goalsError = null;
      goalsLoaded = true;
    } catch (e) {
      goalsError = workoutErrorMessage(e, 'Could not load goals.');
    }
    notifyListeners();
  }

  Future<void> loadExercises({bool force = false}) async {
    if ((exercisesLoaded && !force) || exercisesLoading) return;
    exercisesLoading = true;
    notifyListeners();
    try {
      exercises = await api.fetchExercises();
      exercisesError = null;
      exercisesLoaded = true;
    } catch (e) {
      exercisesError = workoutErrorMessage(e, 'Could not load the exercise library.');
    } finally {
      exercisesLoading = false;
      notifyListeners();
    }
  }

  void addExercise(Map<String, dynamic> exercise) {
    exercises = [...exercises, exercise]
      ..sort((a, b) => workoutText(a['name']).toLowerCase().compareTo(workoutText(b['name']).toLowerCase()));
    notifyListeners();
  }
}

// ── Local drafts ────────────────────────────────────────────────────────────

class WorkoutDraftEntry {
  WorkoutDraftEntry({required this.draftId, required this.savedAt, required this.draft});
  final String draftId;
  final DateTime savedAt;
  final WorkoutTemplateDraft draft;

  Map<String, dynamic> toJson() => {
        'draftId': draftId,
        'savedAt': savedAt.toIso8601String(),
        'draft': draft.toJson(),
      };

  static WorkoutDraftEntry? fromJson(dynamic json) {
    if (json is! Map || json['draft'] is! Map) return null;
    final id = workoutText(json['draftId']);
    if (id.isEmpty) return null;
    return WorkoutDraftEntry(
      draftId: id,
      savedAt: DateTime.tryParse(workoutText(json['savedAt'])) ?? DateTime.now(),
      draft: WorkoutTemplateDraft.fromJson(json['draft'] as Map),
    );
  }
}

/// Drafts are kept on this device: the template API has no draft status
/// (the web's "Save as Draft" only closes the form).
class WorkoutDraftStore {
  const WorkoutDraftStore();
  static const String _key = 'nutra_admin_workout_template_drafts_v1';

  Future<List<WorkoutDraftEntry>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw);
      return (list is List ? list : const [])
          .map(WorkoutDraftEntry.fromJson)
          .whereType<WorkoutDraftEntry>()
          .toList()
        ..sort((a, b) => b.savedAt.compareTo(a.savedAt));
    } catch (_) {
      return [];
    }
  }

  Future<void> _write(List<WorkoutDraftEntry> entries) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(entries.map((e) => e.toJson()).toList()));
  }

  /// Saves [draft] under [draftId] (new id when null); returns the id.
  Future<String> save(WorkoutTemplateDraft draft, {String? draftId}) async {
    final id = draftId ?? 'draft-${DateTime.now().microsecondsSinceEpoch}';
    final entries = (await load()).where((e) => e.draftId != id).toList()
      ..insert(0, WorkoutDraftEntry(draftId: id, savedAt: DateTime.now(), draft: draft));
    await _write(entries);
    return id;
  }

  Future<void> remove(String draftId) async {
    final entries = (await load()).where((e) => e.draftId != draftId).toList();
    await _write(entries);
  }
}
