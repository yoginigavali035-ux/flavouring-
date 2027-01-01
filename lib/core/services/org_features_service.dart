import '../constants/api_constants.dart';
import 'api_service.dart';

class OrgFeatureAccess {
  final bool bloodTestTracking;
  final bool exerciseLibrary;
  final String exerciseLibraryAccessMode;
  final List<String> exerciseLibraryMemberIds;
  final bool defaultMealPlans;
  final bool defaultWorkoutPlans;
  final String mealPlanMetricsDisplay;
  final Map<String, dynamic> selfService;

  const OrgFeatureAccess({
    this.bloodTestTracking = false,
    this.exerciseLibrary = false,
    this.exerciseLibraryAccessMode = 'all',
    this.exerciseLibraryMemberIds = const [],
    this.defaultMealPlans = false,
    this.defaultWorkoutPlans = false,
    this.mealPlanMetricsDisplay = 'both',
    this.selfService = const <String, dynamic>{},
  });

  bool get selfServiceEnabled => selfService['enabled'] == true;

  bool get selfServiceLocked => selfService['locked'] == true;

  bool get selfServiceCanViewOrgPlans =>
      selfServiceEnabled &&
      (selfService['canViewOrgPlans'] == true ||
          selfService['enquiryViewOrgPlans'] == true ||
          // Members with an assigned/active org can browse org catalogue when enabled
          (!selfService.containsKey('canViewOrgPlans') &&
              selfService['enabled'] == true));

  bool get selfServiceCanCreatePlans =>
      selfServiceEnabled &&
      (selfService['canCreatePlans'] == true ||
          selfService['memberCreatePlans'] == true ||
          selfService['enquiryCreatePlans'] == true);

  bool get showSelfServiceEntry =>
      selfServiceEnabled &&
      !selfServiceLocked &&
      (selfServiceCanViewOrgPlans || selfServiceCanCreatePlans);

  bool get showMealPlanCalories =>
      mealPlanMetricsDisplay == 'both' ||
      mealPlanMetricsDisplay == 'calories_only';

  bool get showMealPlanProtein =>
      mealPlanMetricsDisplay == 'both' ||
      mealPlanMetricsDisplay == 'protein_only';

  bool canMemberViewExerciseLibrary(String? memberId) {
    if (!exerciseLibrary) return false;
    if (exerciseLibraryAccessMode != 'specific') return true;
    final cleanId = (memberId ?? '').trim();
    if (cleanId.isEmpty) return false;
    return exerciseLibraryMemberIds.contains(cleanId);
  }

  Map<String, bool> toBoolMap({String? memberId}) => <String, bool>{
        'bloodTestTracking': bloodTestTracking,
        'defaultMealPlans': defaultMealPlans,
        'defaultWorkoutPlans': defaultWorkoutPlans,
        'exerciseLibrary': memberId != null
            ? canMemberViewExerciseLibrary(memberId)
            : exerciseLibrary,
        'selfService': selfServiceEnabled,
      };
}

class OrgFeaturesService {
  static OrgFeatureAccess? _cachedAccess;
  static String? _cachedScopeKey;

  static String normalizeMetricsDisplay(dynamic raw) {
    final v = (raw ?? 'both').toString().trim().toLowerCase();
    if (v == 'calories_only' || v == 'protein_only' || v == 'both') {
      return v;
    }
    return 'both';
  }

  static bool _asBool(dynamic value, {bool fallback = false}) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final lower = value.trim().toLowerCase();
      if (lower == 'true' || lower == '1') return true;
      if (lower == 'false' || lower == '0') return false;
    }
    return fallback;
  }

  static List<String> _extractIdList(dynamic raw) {
    if (raw is! List) return const [];
    final out = <String>[];
    for (final item in raw) {
      if (item is Map) {
        final id = (item['_id'] ?? item['id'] ?? '').toString().trim();
        if (id.isNotEmpty) out.add(id);
      } else if (item != null) {
        final id = item.toString().trim();
        if (id.isNotEmpty) out.add(id);
      }
    }
    return out;
  }

  /// Resolves organization & member access settings using the backend and web
  /// `nutraFeatures` schema (`member/feature-access`, `hr/settings`, `profile`).
  static OrgFeatureAccess resolveFromPayloads({
    Map<String, dynamic>? memberFeatureAccess,
    Map<String, dynamic>? hrSettingsData,
    Map<String, dynamic>? profileData,
    String? memberId,
  }) {
    final hrFeatures = hrSettingsData?['nutraFeatures'] is Map
        ? Map<String, dynamic>.from(hrSettingsData!['nutraFeatures'] as Map)
        : (hrSettingsData != null &&
                (hrSettingsData.containsKey('bloodTestTracking') ||
                    hrSettingsData.containsKey('exerciseLibrary') ||
                    hrSettingsData.containsKey('mealPlanMetricsDisplay'))
            ? Map<String, dynamic>.from(hrSettingsData)
            : <String, dynamic>{});

    final memberAccess = memberFeatureAccess != null
        ? (memberFeatureAccess['data'] is Map
            ? Map<String, dynamic>.from(memberFeatureAccess['data'] as Map)
            : Map<String, dynamic>.from(memberFeatureAccess))
        : <String, dynamic>{};

    final bloodTestTracking = memberAccess.containsKey('bloodTestTracking')
        ? _asBool(memberAccess['bloodTestTracking'])
        : hrFeatures.containsKey('bloodTestTracking')
            ? _asBool(hrFeatures['bloodTestTracking'])
            : _asBool(profileData?['bloodTestTrackingEnabled']);

    final defaultMealPlans = memberAccess.containsKey('defaultMealPlans')
        ? _asBool(memberAccess['defaultMealPlans'])
        : hrFeatures.containsKey('defaultMealPlans')
            ? _asBool(hrFeatures['defaultMealPlans'])
            : false;

    final defaultWorkoutPlans = memberAccess.containsKey('defaultWorkoutPlans')
        ? _asBool(memberAccess['defaultWorkoutPlans'])
        : hrFeatures.containsKey('defaultWorkoutPlans')
            ? _asBool(hrFeatures['defaultWorkoutPlans'])
            : false;

    final accessMode = (hrFeatures['exerciseLibraryAccessMode'] ??
            memberAccess['exerciseLibraryAccessMode'] ??
            'all')
        .toString()
        .trim()
        .toLowerCase();
    final memberIds = _extractIdList(
      hrFeatures['exerciseLibraryMemberIds'] ??
          memberAccess['exerciseLibraryMemberIds'],
    );

    bool exerciseLibrary;
    if (memberAccess.containsKey('exerciseLibrary')) {
      // Backend `/member/feature-access` already evaluates `specific` mode.
      // If `hrFeatures` also defines `specific` with an explicit ID list and
      // we know `memberId`, honor it consistently when testing/mocking too.
      exerciseLibrary = _asBool(memberAccess['exerciseLibrary']);
      if (exerciseLibrary &&
          accessMode == 'specific' &&
          memberIds.isNotEmpty &&
          (memberId ?? '').trim().isNotEmpty) {
        exerciseLibrary = memberIds.contains(memberId!.trim());
      }
    } else if (hrFeatures.containsKey('exerciseLibrary')) {
      exerciseLibrary = _asBool(hrFeatures['exerciseLibrary']);
      if (exerciseLibrary && accessMode == 'specific') {
        final effectiveMemberId = (memberId ??
                profileData?['_id'] ??
                profileData?['id'] ??
                '')
            .toString()
            .trim();
        exerciseLibrary = effectiveMemberId.isNotEmpty &&
            memberIds.contains(effectiveMemberId);
      }
    } else if (profileData != null &&
        profileData.containsKey('exerciseLibraryEnabled')) {
      exerciseLibrary = _asBool(profileData['exerciseLibraryEnabled']);
    } else {
      exerciseLibrary = false;
    }

    final rawMetrics = memberAccess['mealPlanMetricsDisplay'] ??
        hrFeatures['mealPlanMetricsDisplay'] ??
        profileData?['mealPlanMetricsDisplay'];
    final metricsDisplay = normalizeMetricsDisplay(rawMetrics);

    Map<String, dynamic> selfService = const <String, dynamic>{};
    if (memberAccess['selfService'] is Map) {
      selfService = Map<String, dynamic>.from(
        memberAccess['selfService'] as Map,
      );
    } else if (hrFeatures['selfService'] is Map) {
      final rawSelf = Map<String, dynamic>.from(
        hrFeatures['selfService'] as Map,
      );
      selfService = <String, dynamic>{
        ...rawSelf,
        'canViewOrgPlans': rawSelf['canViewOrgPlans'] == true ||
            rawSelf['enabled'] == true,
        'canCreatePlans': rawSelf['canCreatePlans'] == true ||
            rawSelf['memberCreatePlans'] == true,
      };
    }

    return OrgFeatureAccess(
      bloodTestTracking: bloodTestTracking,
      exerciseLibrary: exerciseLibrary,
      exerciseLibraryAccessMode: accessMode == 'specific' ? 'specific' : 'all',
      exerciseLibraryMemberIds: memberIds,
      defaultMealPlans: defaultMealPlans,
      defaultWorkoutPlans: defaultWorkoutPlans,
      mealPlanMetricsDisplay: metricsDisplay,
      selfService: selfService,
    );
  }

  /// Fetches the full Organization Access settings for the signed-in user.
  static Future<OrgFeatureAccess> getMemberAccess({
    bool forceRefresh = false,
    String? memberId,
    String? scopeKey,
    Map<String, dynamic>? profileData,
  }) async {
    if (scopeKey != null && scopeKey != _cachedScopeKey) {
      _cachedAccess = null;
      _cachedScopeKey = scopeKey;
    }

    if (!forceRefresh && _cachedAccess != null) {
      return _cachedAccess!;
    }

    Map<String, dynamic>? featureAccessPayload;
    Map<String, dynamic>? hrSettingsPayload;

    Future<Map<String, dynamic>?> safeGetMap(String endpoint) async {
      try {
        final res = await ApiService.get(endpoint);
        if (res.data is Map) {
          return Map<String, dynamic>.from(res.data as Map);
        }
      } catch (_) {}
      return null;
    }

    final results = await Future.wait<Map<String, dynamic>?>([
      safeGetMap(ApiConstants.nutraMemberFeatureAccess),
      safeGetMap(ApiConstants.hrSettings),
    ]);

    if (results[0] != null && results[0]!['success'] == true) {
      featureAccessPayload = results[0];
    }
    if (results[1] != null &&
        (results[1]!['status'] == 1 || results[1]!['success'] == true)) {
      final inner = results[1]!['data'];
      if (inner is Map) {
        hrSettingsPayload = Map<String, dynamic>.from(inner);
      }
    }

    if (featureAccessPayload == null && hrSettingsPayload == null) {
      // Do not falsely enable bloodTestTracking if access resolution failed.
      return OrgFeatureAccess(
        bloodTestTracking: profileData?['bloodTestTrackingEnabled'] == true,
        exerciseLibrary: profileData?['exerciseLibraryEnabled'] == true,
        defaultMealPlans: true,
        defaultWorkoutPlans: true,
      );
    }

    final resolved = resolveFromPayloads(
      memberFeatureAccess: featureAccessPayload,
      hrSettingsData: hrSettingsPayload,
      profileData: profileData,
      memberId: memberId,
    );
    _cachedAccess = resolved;
    if (scopeKey != null) _cachedScopeKey = scopeKey;
    return resolved;
  }

  /// Backwards-compatible boolean map helper used by member, trainer, and admin tabs.
  static Future<Map<String, bool>> getFeatures({
    bool forceRefresh = false,
    String? memberId,
    String? scopeKey,
  }) async {
    final access = await getMemberAccess(
      forceRefresh: forceRefresh,
      memberId: memberId,
      scopeKey: scopeKey,
    );
    return access.toBoolMap(memberId: memberId);
  }

  static void clearCache() {
    _cachedAccess = null;
    _cachedScopeKey = null;
  }
}
