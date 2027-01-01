import 'package:dio/dio.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';
import 'recipe_model.dart';

class RecipeApiException implements Exception {
  const RecipeApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Repository abstraction over the Admin Recipe endpoints, enabling clean testing.
abstract class RecipeRepository {
  Future<List<RecipeModel>> fetchRecipes();

  Future<RecipeModel> createRecipe(Map<String, dynamic> payload);

  Future<RecipeModel> updateRecipe(String id, Map<String, dynamic> payload);

  Future<void> deleteRecipe(String id);
}

class DefaultRecipeRepository implements RecipeRepository {
  const DefaultRecipeRepository();

  @override
  Future<List<RecipeModel>> fetchRecipes() async {
    try {
      final res = await ApiService.get(ApiConstants.nutraAdminRecipes);
      final body = res.data;
      if (body is Map && body['success'] == true) {
        final rawList = body['data'];
        if (rawList is List) {
          return rawList
              .whereType<Map>()
              .map((e) => RecipeModel.fromJson(Map<String, dynamic>.from(e)))
              .toList(growable: false);
        }
        return const <RecipeModel>[];
      }
      throw RecipeApiException(_extractMessage(body, 'Failed to load recipes.'));
    } on DioException catch (e) {
      throw RecipeApiException(_extractDioError(e, 'Failed to load recipes.'));
    }
  }

  @override
  Future<RecipeModel> createRecipe(Map<String, dynamic> payload) async {
    try {
      final res = await ApiService.post(ApiConstants.nutraAdminRecipes, data: payload);
      final body = res.data;
      if (body is Map && body['success'] == true) {
        final data = body['data'];
        if (data is Map) {
          return RecipeModel.fromJson(Map<String, dynamic>.from(data));
        }
        return RecipeModel.fromJson(payload);
      }
      throw RecipeApiException(_extractMessage(body, 'Failed to save recipe.'));
    } on DioException catch (e) {
      throw RecipeApiException(_extractDioError(e, 'Failed to save recipe.'));
    }
  }

  @override
  Future<RecipeModel> updateRecipe(String id, Map<String, dynamic> payload) async {
    if (id.trim().isEmpty) {
      throw const RecipeApiException('Recipe ID is missing.');
    }
    try {
      final res = await ApiService.put(
        ApiConstants.nutraRecipeUpdate(id.trim()),
        data: payload,
      );
      final body = res.data;
      if (body is Map && body['success'] == true) {
        final data = body['data'];
        if (data is Map) {
          return RecipeModel.fromJson(Map<String, dynamic>.from(data));
        }
        return RecipeModel.fromJson(<String, dynamic>{'id': id, ...payload});
      }
      throw RecipeApiException(_extractMessage(body, 'Failed to update recipe.'));
    } on DioException catch (e) {
      throw RecipeApiException(_extractDioError(e, 'Failed to update recipe.'));
    }
  }

  @override
  Future<void> deleteRecipe(String id) async {
    if (id.trim().isEmpty) {
      throw const RecipeApiException('Recipe ID is missing.');
    }
    try {
      final res = await ApiService.delete(ApiConstants.nutraRecipeDelete(id.trim()));
      final body = res.data;
      if (body is Map && body['success'] == true) {
        return;
      }
      throw RecipeApiException(_extractMessage(body, 'Failed to delete recipe.'));
    } on DioException catch (e) {
      throw RecipeApiException(_extractDioError(e, 'Failed to delete recipe.'));
    }
  }

  String _extractMessage(dynamic body, String fallback) {
    if (body is Map && body['message'] is String) {
      final msg = (body['message'] as String).trim();
      if (msg.isNotEmpty) return msg;
    }
    return fallback;
  }

  String _extractDioError(DioException e, String fallback) {
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout) {
      return 'Request timed out. Please check your connection and try again.';
    }
    if (e.type == DioExceptionType.connectionError) {
      return 'No internet connection. Please connect and retry.';
    }
    final data = e.response?.data;
    if (data is Map && data['message'] is String) {
      final msg = (data['message'] as String).trim();
      if (msg.isNotEmpty) return msg;
    }
    return '$fallback (${e.message ?? 'network error'})';
  }
}
