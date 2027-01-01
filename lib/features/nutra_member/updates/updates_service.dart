import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';
import 'models/transformation_model.dart';

/// Exception describing why clinic updates could not be fetched.
class UpdatesLoadException implements Exception {
  final String message;
  final int? statusCode;
  final bool isConnectionError;

  const UpdatesLoadException(
    this.message, {
    this.statusCode,
    this.isConnectionError = false,
  });

  @override
  String toString() => message;
}

/// Read-only marketing updates bundle matching the web Recent Updates view.
class MemberUpdatesData {
  final List<TransformationModel> transformations;
  final List<BannerModel> news;
  final List<OfferModel> offers;
  final List<TestimonialModel> testimonials;
  final List<SocialLinkModel> socialLinks;
  final Map<String, String> categoryErrors;

  const MemberUpdatesData({
    this.transformations = const [],
    this.news = const [],
    this.offers = const [],
    this.testimonials = const [],
    this.socialLinks = const [],
    this.categoryErrors = const {},
  });
}

/// Fetches the signed-in member's clinic updates using the same data sources,
/// ordering, and visibility rules as web `NutraMarketingView`.
class UpdatesService {
  UpdatesService._();

  static const String _memberTransformations =
      '/api/nutra/member/marketing/transformations';
  static const String _publicTransformations =
      '/api/nutra/marketing/transformations';
  static const String _publicBanners = '/api/nutra/marketing/banners';
  static const String _publicOffers = '/api/nutra/marketing/offers';
  static const String _publicTestimonials =
      '/api/nutra/marketing/testimonials';
  static const String _publicSocial = '/api/nutra/marketing/social-links';

  static Future<MemberUpdatesData> fetchUpdates({
    Future<Response<dynamic>> Function(String endpoint)? getEndpoint,
  }) async {
    final getter = getEndpoint ?? (endpoint) => ApiService.get(endpoint);
    final categoryErrors = <String, String>{};
    final failures = <UpdatesLoadException>[];

    Future<List<T>> loadCategory<T>(
      String key,
      List<String> endpoints,
      T Function(Map<String, dynamic>) fromJson,
    ) async {
      try {
        return await _fetchCategoryWithFallback(
          getter: getter,
          endpoints: endpoints,
          fromJson: fromJson,
        );
      } catch (e) {
        final mapped = describeError(e);
        debugPrint('[RecentUpdates] $key failed: ${mapped.message}');
        categoryErrors[key] = mapped.message;
        failures.add(mapped);
        return <T>[];
      }
    }

    final results = await Future.wait<dynamic>([
      loadCategory<TransformationModel>(
        'transformations',
        const [
          ApiConstants.nutraMarketingTransformations,
          _memberTransformations,
          _publicTransformations,
        ],
        TransformationModel.fromJson,
      ),
      loadCategory<BannerModel>(
        'news',
        const [ApiConstants.nutraMarketingBanners, _publicBanners],
        BannerModel.fromJson,
      ),
      loadCategory<OfferModel>(
        'offers',
        const [ApiConstants.nutraMarketingOffers, _publicOffers],
        OfferModel.fromJson,
      ),
      loadCategory<TestimonialModel>(
        'testimonials',
        const [ApiConstants.nutraMarketingTestimonials, _publicTestimonials],
        TestimonialModel.fromJson,
      ),
      loadCategory<SocialLinkModel>(
        'social',
        const [ApiConstants.nutraMarketingSocial, _publicSocial],
        SocialLinkModel.fromJson,
      ),
    ]);

    // If every category failed, treat the whole load as failed so the screen
    // shows the top-level "Couldn’t load updates" card with Retry.
    if (failures.length == 5) {
      throw failures.first;
    }

    return MemberUpdatesData(
      transformations: results[0] as List<TransformationModel>,
      news: results[1] as List<BannerModel>,
      offers: results[2] as List<OfferModel>,
      testimonials: results[3] as List<TestimonialModel>,
      socialLinks: results[4] as List<SocialLinkModel>,
      categoryErrors: categoryErrors,
    );
  }

  static Future<List<T>> _fetchCategoryWithFallback<T>({
    required Future<Response<dynamic>> Function(String endpoint) getter,
    required List<String> endpoints,
    required T Function(Map<String, dynamic>) fromJson,
  }) async {
    Object? lastError;
    for (var i = 0; i < endpoints.length; i++) {
      final endpoint = endpoints[i];
      final hasMore = i < endpoints.length - 1;
      try {
        final response = await getter(endpoint);
        return _parseList(response.data, fromJson);
      } on DioException catch (e) {
        lastError = e;
        final code = e.response?.statusCode;
        // Fall back to non-admin clinic endpoints only when access/route is
        // rejected for the member role (401/403/404).
        if (hasMore && (code == 401 || code == 403 || code == 404)) {
          debugPrint(
            '[RecentUpdates] $endpoint returned $code; trying fallback ${endpoints[i + 1]}',
          );
          continue;
        }
        rethrow;
      } catch (e) {
        lastError = e;
        rethrow;
      }
    }
    throw lastError ?? const UpdatesLoadException('Unable to load updates.');
  }

  static UpdatesLoadException describeError(Object error) {
    if (error is UpdatesLoadException) return error;
    if (error is DioException) {
      if (error.type == DioExceptionType.connectionError ||
          error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.sendTimeout) {
        return const UpdatesLoadException(
          'Please check your connection and try again.',
          isConnectionError: true,
        );
      }
      final status = error.response?.statusCode;
      final data = error.response?.data;
      String? serverMsg;
      if (data is Map && data['message'] != null) {
        serverMsg = data['message'].toString().trim();
      }
      if (status == 401) {
        return UpdatesLoadException(
          serverMsg?.isNotEmpty == true
              ? '$serverMsg (Please sign in again.)'
              : 'Your session has expired. Please sign in again.',
          statusCode: 401,
        );
      }
      if (status != null) {
        return UpdatesLoadException(
          serverMsg?.isNotEmpty == true
              ? '$serverMsg (HTTP $status)'
              : 'Request failed with HTTP $status.',
          statusCode: status,
        );
      }
      return const UpdatesLoadException(
        'Please check your connection and try again.',
        isConnectionError: true,
      );
    }

    final text = error.toString().replaceFirst('Exception: ', '').trim();
    return UpdatesLoadException(
      text.isNotEmpty ? text : 'Please check your connection and try again.',
    );
  }

  static List<T> _parseList<T>(
    dynamic payload,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    if (payload is List) {
      return payload
          .whereType<Map>()
          .map((e) => fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    if (payload is! Map) {
      throw const FormatException('Unexpected updates response format.');
    }
    if (payload['success'] == false) {
      throw Exception(
        payload['message']?.toString() ?? 'Failed to load clinic updates.',
      );
    }

    final raw = payload['data'];
    if (raw == null) return <T>[];
    if (raw is! List) {
      throw const FormatException('Unexpected updates list format.');
    }

    return raw
        .whereType<Map>()
        .map((e) => fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Normalizes social/external URLs the same way web does before launching.
  static Uri? normalizeExternalUri(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return null;
    final normalized =
        trimmed.startsWith('http://') || trimmed.startsWith('https://')
            ? trimmed
            : 'https://$trimmed';
    final uri = Uri.tryParse(normalized);
    if (uri == null || !uri.hasAuthority) return null;
    return uri;
  }

  static String formatShortDate(DateTime? date) {
    if (date == null) return '';
    final local = date.toLocal();
    final dd = local.day.toString().padLeft(2, '0');
    final mm = local.month.toString().padLeft(2, '0');
    return '$dd/$mm/${local.year}';
  }
}
