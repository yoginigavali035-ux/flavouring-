import 'package:nutraite/core/brand/brand.dart';
import 'dart:typed_data';
import 'package:excel/excel.dart' hide Border;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/constants/api_constants.dart';

/// Filter selection driven by tapping the top directory summary cards.
enum PatientSummaryFilter { all, active, unassigned }

/// Shared palette and helper functions for Admin Patient Management.
class AdminPatientsPalette {
  static const Color forestGreen = Color(BrandHex.primary);
  static const Color background = Color(0xFFF7F7F2);
  static const Color surface = Colors.white;
  static const Color sageBorder = Color(BrandHex.tint3);
  static const Color sageSoft = Color(BrandHex.tint1);
  static const Color sagePill = Color(BrandHex.tint6);
  static const Color amber = Color(0xFFD97706);
  static const Color darkText = Color(BrandHex.ink);
  static const Color mutedText = Color(BrandHex.inkSubtle);
  static const Color inactivePillBg = Color(0xFFF3F4F6);
  static const Color inactivePillText = Color(0xFF4B5563);
  static const Color danger = Color(0xFFB42318);
}

class PatientSelectOption<T> {
  final T value;
  final String label;

  const PatientSelectOption({required this.value, required this.label});
}

/// Themed single-select field whose opened popup menu uses a white surface,
/// readable dark text, and a forest-green checkmark for the selected option.
class ThemedPatientDropdown<T> extends StatelessWidget {
  final Key? fieldKey;
  final FocusNode? focusNode;
  final T? value;
  final String hint;
  final List<PatientSelectOption<T>> options;
  final ValueChanged<T?>? onChanged;
  final bool enabled;
  final bool hasError;
  final String? semanticLabel;

  const ThemedPatientDropdown({
    super.key,
    this.fieldKey,
    this.focusNode,
    required this.value,
    required this.hint,
    required this.options,
    this.onChanged,
    this.enabled = true,
    this.hasError = false,
    this.semanticLabel,
  });

  String? get _selectedLabel {
    for (final opt in options) {
      if (opt.value == value) return opt.label;
    }
    return null;
  }

  Future<void> _openMenu(BuildContext context) async {
    if (!enabled || options.isEmpty || onChanged == null) return;
    focusNode?.requestFocus();
    final renderBox = context.findRenderObject() as RenderBox?;
    final overlayBox =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (renderBox == null || overlayBox == null) return;

    final fieldTopLeft =
        renderBox.localToGlobal(Offset.zero, ancestor: overlayBox);
    final fieldBottomRight = renderBox.localToGlobal(
      renderBox.size.bottomRight(Offset.zero),
      ancestor: overlayBox,
    );

    final position = RelativeRect.fromRect(
      Rect.fromLTRB(
        fieldTopLeft.dx,
        fieldBottomRight.dy + 4,
        fieldBottomRight.dx,
        fieldBottomRight.dy + 4,
      ),
      Offset.zero & overlayBox.size,
    );

    final picked = await showMenu<T>(
      context: context,
      position: position,
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 4,
      constraints: BoxConstraints(
        minWidth: renderBox.size.width,
        maxWidth: renderBox.size.width,
        maxHeight: 280,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AdminPatientsPalette.sageBorder),
      ),
      items: options.map((opt) {
        final isSelected = opt.value == value;
        return PopupMenuItem<T>(
          value: opt.value,
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Semantics(
            selected: isSelected,
            child: Container(
              width: double.infinity,
              color: Colors.white,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      opt.label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight:
                            isSelected ? FontWeight.w700 : FontWeight.w500,
                        color: AdminPatientsPalette.darkText,
                      ),
                    ),
                  ),
                  if (isSelected) ...[
                    const SizedBox(width: 8),
                    const Icon(
                      Icons.check_rounded,
                      size: 18,
                      color: AdminPatientsPalette.forestGreen,
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );

    if (picked != null) {
      onChanged!(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedLabel = _selectedLabel;
    final borderColor = hasError
        ? AdminPatientsPalette.danger
        : AdminPatientsPalette.sageBorder;

    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticLabel ?? selectedLabel ?? hint,
      child: Focus(
        focusNode: focusNode,
        child: Builder(
          builder: (innerCtx) => InkWell(
            key: fieldKey,
            onTap: enabled ? () => _openMenu(innerCtx) : null,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: enabled ? Colors.white : const Color(0xFFF6F8F6),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: borderColor,
                  width: hasError ? 1.5 : 1,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      selectedLabel ?? hint,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: selectedLabel != null
                            ? FontWeight.w500
                            : FontWeight.w400,
                        color: selectedLabel != null
                            ? AdminPatientsPalette.darkText
                            : const Color(0xFF7D8B83),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: AdminPatientsPalette.darkText,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PatientStaffOption {
  final String key;
  final String label;
  final String? id;
  final String? name;

  const PatientStaffOption({
    required this.key,
    required this.label,
    this.id,
    this.name,
  });
}

class PatientPlanOption {
  final String key;
  final String label;
  final String? id;
  final String? name;

  const PatientPlanOption({
    required this.key,
    required this.label,
    this.id,
    this.name,
  });
}

class AdminPatientsHelper {
  static const Set<String> _unassignedTokens = {
    '',
    'unassigned',
    'none',
    'null',
    'n/a',
    '-',
  };

  static bool isValidAssignedValue(dynamic value) {
    if (value == null) return false;
    final normalized = value.toString().trim();
    if (normalized.isEmpty) return false;
    return !_unassignedTokens.contains(normalized.toLowerCase());
  }

  static String getMemberId(Map<String, dynamic> m) {
    return (m['_id'] ?? m['id'] ?? '').toString().trim();
  }

  static String getConsultationUserId(Map<String, dynamic> m) {
    final directUserId = m['userId'];
    if (directUserId is Map) {
      final nested = (directUserId['_id'] ?? directUserId['id'] ?? '').toString().trim();
      if (nested.isNotEmpty) return nested;
    } else if (directUserId != null && directUserId.toString().trim().isNotEmpty) {
      return directUserId.toString().trim();
    }
    final userMap = m['user'];
    if (userMap is Map) {
      final nested = (userMap['_id'] ?? userMap['id'] ?? '').toString().trim();
      if (nested.isNotEmpty) return nested;
    }
    return getMemberId(m);
  }

  static String getMemberName(Map<String, dynamic> m) {
    final user = m['user'] is Map ? Map<String, dynamic>.from(m['user']) : null;
    for (final candidate in [
      m['name'],
      m['fullName'],
      user?['fullName'],
      user?['name'],
    ]) {
      final str = candidate?.toString().trim() ?? '';
      if (str.isNotEmpty && str.toLowerCase() != 'null') {
        return str;
      }
    }
    return 'Unknown';
  }

  static String getMemberEmail(Map<String, dynamic> m) {
    final user = m['user'] is Map ? Map<String, dynamic>.from(m['user']) : null;
    for (final candidate in [m['email'], user?['email']]) {
      final str = candidate?.toString().trim() ?? '';
      if (str.isNotEmpty && str.toLowerCase() != 'null') {
        return str;
      }
    }
    return '';
  }

  static String getMemberPhone(Map<String, dynamic> m) {
    final user = m['user'] is Map ? Map<String, dynamic>.from(m['user']) : null;
    for (final candidate in [
      m['phone'],
      m['mobileNumber'],
      m['mobile'],
      m['contact'],
      user?['phone'],
      user?['mobileNumber'],
      user?['mobile'],
    ]) {
      final str = candidate?.toString().trim() ?? '';
      if (str.isNotEmpty && str.toLowerCase() != 'null') {
        return str;
      }
    }
    return '';
  }

  static String getMemberStatus(Map<String, dynamic> m) {
    final str = (m['status'] ?? '').toString().trim();
    if (str.isEmpty || str.toLowerCase() == 'null') {
      return 'Active';
    }
    return str;
  }

  static bool isMemberActive(Map<String, dynamic> m) {
    return getMemberStatus(m).toLowerCase() == 'active';
  }

  static String getMemberInitials(String name) {
    final cleaned = name.trim();
    if (cleaned.isEmpty) return '?';
    final parts = cleaned.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first[0].toUpperCase();
    }
    return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
  }

  static String? resolveMemberPhotoUrl(Map<String, dynamic> m) {
    final user = m['user'] is Map ? Map<String, dynamic>.from(m['user']) : null;
    String? raw;
    for (final candidate in [
      m['profilePicture'],
      m['photo'],
      m['avatar'],
      m['image'],
      user?['profilePicture'],
      user?['photo'],
      user?['avatar'],
    ]) {
      final str = candidate?.toString().trim() ?? '';
      if (str.isNotEmpty && str.toLowerCase() != 'null') {
        raw = str;
        break;
      }
    }
    if (raw == null) return null;
    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      return raw;
    }
    final normalizedPath = raw.startsWith('/') ? raw : '/$raw';
    final base = ApiConstants.imageBaseUrl.endsWith('/')
        ? ApiConstants.imageBaseUrl.substring(0, ApiConstants.imageBaseUrl.length - 1)
        : ApiConstants.imageBaseUrl;
    return '$base$normalizedPath';
  }

  static String? _extractEntityName(dynamic entity) {
    if (entity == null) return null;
    if (entity is String) {
      return isValidAssignedValue(entity) ? entity.trim() : null;
    }
    if (entity is Map) {
      final user = entity['user'] is Map ? entity['user'] as Map : null;
      for (final candidate in [
        user?['fullName'],
        user?['name'],
        entity['fullName'],
        entity['name'],
        entity['username'],
        entity['email'],
      ]) {
        if (isValidAssignedValue(candidate)) {
          return candidate.toString().trim();
        }
      }
    }
    return null;
  }

  static String? _extractEntityId(dynamic entity) {
    if (entity == null) return null;
    if (entity is String) {
      final s = entity.trim();
      return s.isEmpty || s.toLowerCase() == 'null' ? null : s;
    }
    if (entity is Map) {
      final user = entity['user'] is Map ? entity['user'] as Map : null;
      for (final candidate in [
        entity['_id'],
        entity['id'],
        user?['_id'],
        user?['id'],
      ]) {
        final s = candidate?.toString().trim() ?? '';
        if (s.isNotEmpty && s.toLowerCase() != 'null') {
          return s;
        }
      }
    }
    return null;
  }

  static String getTrainerOptionDisplayName(Map<String, dynamic> trainer) {
    return _extractEntityName(trainer) ?? 'Staff';
  }

  static List<String> _getTrainerReferenceIds(dynamic trainer) {
    final ids = <String>[];
    if (trainer is! Map) return ids;
    void addIfPresent(dynamic raw) {
      final s = raw?.toString().trim() ?? '';
      if (s.isNotEmpty && s.toLowerCase() != 'null' && !ids.contains(s)) {
        ids.add(s);
      }
    }

    addIfPresent(trainer['_id']);
    addIfPresent(trainer['id']);
    if (trainer['user'] is Map) {
      addIfPresent(trainer['user']['_id']);
      addIfPresent(trainer['user']['id']);
    }
    return ids;
  }

  static String? _lookupTrainerNameById(String? id, List<dynamic> trainers) {
    if (id == null || id.isEmpty || trainers.isEmpty) return null;
    for (final t in trainers) {
      if (t is Map) {
        final ids = _getTrainerReferenceIds(t);
        if (ids.contains(id)) {
          final name = _extractEntityName(t);
          if (name != null) return name;
        }
      }
    }
    return null;
  }

  static List<String> getAssignedTrainerNames(
    Map<String, dynamic> m, [
    List<dynamic> trainers = const [],
  ]) {
    final names = <String>[];

    void addName(String? value) {
      if (value == null || !isValidAssignedValue(value)) return;
      final trimmed = value.trim();
      final exists = names.any((n) => n.toLowerCase() == trimmed.toLowerCase());
      if (!exists) names.add(trimmed);
    }

    // Primary trainer resolution (explicit name fields first, then trainerId map or ID lookup)
    String? primary = _extractEntityName(m['assignedTrainer']) ??
        _extractEntityName(m['assignTrainer']) ??
        _extractEntityName(m['trainerName']);
    if (primary == null) {
      if (m['trainerId'] is Map) {
        primary = _extractEntityName(m['trainerId']);
      } else if (m['trainerId'] is String) {
        primary = _lookupTrainerNameById(m['trainerId'] as String, trainers);
      }
    }
    if (primary == null && m['assignedTrainerId'] != null) {
      primary = _extractEntityName(m['assignedTrainerId']) ??
          _lookupTrainerNameById(_extractEntityId(m['assignedTrainerId']), trainers);
    }
    addName(primary);

    // Secondary trainer resolution
    String? secondary = _extractEntityName(m['assignedTrainer2']) ??
        _extractEntityName(m['assignTrainer2']) ??
        _extractEntityName(m['trainer2Name']);
    if (secondary == null) {
      if (m['trainer2Id'] is Map) {
        secondary = _extractEntityName(m['trainer2Id']);
      } else if (m['trainer2Id'] is String) {
        secondary = _lookupTrainerNameById(m['trainer2Id'] as String, trainers);
      }
    }
    if (secondary == null && m['assignedTrainer2Id'] != null) {
      secondary = _extractEntityName(m['assignedTrainer2Id']) ??
          _lookupTrainerNameById(_extractEntityId(m['assignedTrainer2Id']), trainers);
    }
    addName(secondary);

    return names;
  }

  /// Single source of truth for assigned trainer label and Unassigned status.
  static String getAssignedTrainerLabel(
    Map<String, dynamic> m, [
    List<dynamic> trainers = const [],
  ]) {
    final names = getAssignedTrainerNames(m, trainers);
    if (names.isEmpty) return 'Unassigned';
    return names.join(', ');
  }

  static bool isMemberUnassigned(
    Map<String, dynamic> m, [
    List<dynamic> trainers = const [],
  ]) {
    return getAssignedTrainerNames(m, trainers).isEmpty;
  }

  static List<String> getMemberTrainerIds(Map<String, dynamic> m) {
    final ids = <String>[];
    void addId(dynamic source) {
      final extracted = _extractEntityId(source);
      if (extracted != null && !ids.contains(extracted)) {
        ids.add(extracted);
      }
      if (source is Map && source['user'] is Map) {
        final userId = _extractEntityId(source['user']);
        if (userId != null && !ids.contains(userId)) {
          ids.add(userId);
        }
      }
    }

    addId(m['trainerId']);
    addId(m['trainer2Id']);
    addId(m['assignedTrainerId']);
    addId(m['assignedTrainer2Id']);
    if (m['assignedTrainer'] is Map) addId(m['assignedTrainer']);
    if (m['assignedTrainer2'] is Map) addId(m['assignedTrainer2']);
    return ids;
  }

  static String? _getRawPlanName(dynamic planField) {
    if (planField == null) return null;
    if (planField is String) {
      final trimmed = planField.trim();
      if (trimmed.isEmpty || trimmed.toLowerCase() == 'null') return null;
      // Ignore bare 24-char ObjectId strings as display names
      if (RegExp(r'^[a-fA-F0-9]{24}$').hasMatch(trimmed)) return null;
      return trimmed;
    }
    if (planField is Map) {
      for (final key in ['name', 'planName', 'title']) {
        final s = planField[key]?.toString().trim() ?? '';
        if (s.isNotEmpty && s.toLowerCase() != 'null') return s;
      }
    }
    return null;
  }

  static List<String> getMemberPlanIds(Map<String, dynamic> m) {
    final ids = <String>[];
    void addId(dynamic source) {
      final id = _extractEntityId(source);
      if (id != null && !ids.contains(id)) {
        ids.add(id);
      }
    }

    addId(m['membershipPlanId']);
    addId(m['planId']);
    if (m['membershipPlan'] is Map) addId(m['membershipPlan']);
    return ids;
  }

  static String getMemberPlanLabel(
    Map<String, dynamic> m, [
    List<dynamic> plans = const [],
  ]) {
    for (final candidate in [
      m['membershipPlan'],
      m['membershipPlanId'],
      m['planName'],
      m['plan'],
      m['planId'],
    ]) {
      final name = _getRawPlanName(candidate);
      if (name != null) return name;
    }

    final ids = getMemberPlanIds(m);
    for (final p in plans) {
      if (p is Map) {
        final pid = _extractEntityId(p);
        if (pid != null && ids.contains(pid)) {
          final name = _getRawPlanName(p);
          if (name != null) return name;
        }
      }
    }
    return 'No Plan';
  }

  static DateTime? getMemberJoinDate(Map<String, dynamic> m) {
    for (final candidate in [
      m['joinDate'],
      m['membershipStartDate'],
      m['startDate'],
      m['createdAt'],
    ]) {
      if (candidate == null) continue;
      final parsed = DateTime.tryParse(candidate.toString().trim());
      if (parsed != null) {
        return parsed.isUtc ? parsed.toLocal() : parsed;
      }
    }
    return null;
  }

  static String formatJoinDate(DateTime? date) {
    if (date == null) return '-';
    return DateFormat('dd MMM yyyy').format(date);
  }

  static String formatFilterDate(DateTime? date) {
    if (date == null) return 'Select date';
    return DateFormat('dd MMM yyyy').format(date);
  }

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Validates that [fromDate] <= [toDate] when both are selected.
  static String? validateDateRange(DateTime? fromDate, DateTime? toDate) {
    if (fromDate != null && toDate != null) {
      if (_dateOnly(fromDate).isAfter(_dateOnly(toDate))) {
        return 'From date cannot be after To date';
      }
    }
    return null;
  }

  static List<PatientPlanOption> buildPlanOptions(
    List<dynamic> plans,
    List<dynamic> members,
  ) {
    final options = <PatientPlanOption>[
      const PatientPlanOption(key: 'all', label: 'All plans'),
    ];
    final seenNames = <String>{};
    final seenIds = <String>{};

    for (final raw in plans) {
      if (raw is! Map) continue;
      final p = Map<String, dynamic>.from(raw);
      final name = _getRawPlanName(p);
      final id = _extractEntityId(p);
      if (name == null && id == null) continue;
      final label = name ?? id!;
      final key = id != null ? 'id:$id' : 'name:${label.toLowerCase()}';
      if (id != null) seenIds.add(id);
      seenNames.add(label.toLowerCase());
      options.add(PatientPlanOption(key: key, label: label, id: id, name: label));
    }

    for (final raw in members) {
      if (raw is! Map) continue;
      final m = Map<String, dynamic>.from(raw);
      final label = getMemberPlanLabel(m, plans);
      if (label == 'No Plan') continue;
      if (seenNames.contains(label.toLowerCase())) continue;
      final ids = getMemberPlanIds(m);
      final firstId = ids.isNotEmpty ? ids.first : null;
      if (firstId != null && seenIds.contains(firstId)) continue;
      seenNames.add(label.toLowerCase());
      if (firstId != null) seenIds.add(firstId);
      options.add(
        PatientPlanOption(
          key: 'name:${label.toLowerCase()}',
          label: label,
          id: firstId,
          name: label,
        ),
      );
    }

    return options;
  }

  static List<PatientStaffOption> buildStaffOptions(
    List<dynamic> trainers,
    List<dynamic> members,
  ) {
    final options = <PatientStaffOption>[
      const PatientStaffOption(key: 'all', label: 'All staff'),
      const PatientStaffOption(key: 'unassigned', label: 'Unassigned'),
    ];
    final seenIds = <String>{};
    final seenNames = <String>{};

    for (final raw in trainers) {
      if (raw is! Map) continue;
      final t = Map<String, dynamic>.from(raw);
      final name = _extractEntityName(t);
      final ids = _getTrainerReferenceIds(t);
      final primaryId = ids.isNotEmpty ? ids.first : null;
      if (name == null && primaryId == null) continue;
      if (primaryId != null && seenIds.contains(primaryId)) continue;
      if (primaryId == null && name != null && seenNames.contains(name.toLowerCase())) {
        continue;
      }
      for (final id in ids) {
        seenIds.add(id);
      }
      if (name != null) seenNames.add(name.toLowerCase());
      final label = name ?? primaryId!;
      options.add(
        PatientStaffOption(
          key: primaryId != null ? 'id:$primaryId' : 'name:${label.toLowerCase()}',
          label: label,
          id: primaryId,
          name: name,
        ),
      );
    }

    // Include staff names present on member records even if not returned by trainers endpoint
    for (final raw in members) {
      if (raw is! Map) continue;
      final m = Map<String, dynamic>.from(raw);
      final names = getAssignedTrainerNames(m, trainers);
      for (final name in names) {
        if (seenNames.contains(name.toLowerCase())) continue;
        seenNames.add(name.toLowerCase());
        options.add(
          PatientStaffOption(
            key: 'name:${name.toLowerCase()}',
            label: name,
            name: name,
          ),
        );
      }
    }

    return options;
  }

  static List<dynamic> filterMembers({
    required List<dynamic> members,
    required String searchQuery,
    String selectedPlanKey = 'all',
    List<PatientPlanOption> planOptions = const [],
    String selectedStaffKey = 'all',
    List<PatientStaffOption> staffOptions = const [],
    DateTime? fromDate,
    DateTime? toDate,
    PatientSummaryFilter summaryFilter = PatientSummaryFilter.all,
    List<dynamic> trainers = const [],
    List<dynamic> plans = const [],
  }) {
    final q = searchQuery.trim().toLowerCase();

    PatientPlanOption? chosenPlan;
    if (selectedPlanKey != 'all') {
      for (final opt in planOptions) {
        if (opt.key == selectedPlanKey) {
          chosenPlan = opt;
          break;
        }
      }
    }

    PatientStaffOption? chosenStaff;
    if (selectedStaffKey != 'all' && selectedStaffKey != 'unassigned') {
      for (final opt in staffOptions) {
        if (opt.key == selectedStaffKey) {
          chosenStaff = opt;
          break;
        }
      }
    }

    final List<String> matchingTrainerRefs = [];
    if (chosenStaff != null) {
      if (chosenStaff.id != null) matchingTrainerRefs.add(chosenStaff.id!);
      for (final raw in trainers) {
        if (raw is Map) {
          final refs = _getTrainerReferenceIds(raw);
          final tName = _extractEntityName(raw);
          if ((chosenStaff.id != null && refs.contains(chosenStaff.id)) ||
              (chosenStaff.name != null &&
                  tName != null &&
                  tName.toLowerCase() == chosenStaff.name!.toLowerCase())) {
            for (final id in refs) {
              if (!matchingTrainerRefs.contains(id)) matchingTrainerRefs.add(id);
            }
          }
        }
      }
    }

    return members.where((raw) {
      if (raw is! Map) return false;
      final m = Map<String, dynamic>.from(raw);

      // 1. Search by name, phone, or email
      if (q.isNotEmpty) {
        final name = getMemberName(m).toLowerCase();
        final email = getMemberEmail(m).toLowerCase();
        final phone = getMemberPhone(m).toLowerCase();
        if (!name.contains(q) && !email.contains(q) && !phone.contains(q)) {
          return false;
        }
      }

      // 2. Plan filter
      if (selectedPlanKey != 'all') {
        final memberPlanIds = getMemberPlanIds(m);
        final memberPlanName = getMemberPlanLabel(m, plans).toLowerCase();
        bool matchesPlan = false;

        if (chosenPlan != null) {
          if (chosenPlan.id != null && memberPlanIds.contains(chosenPlan.id)) {
            matchesPlan = true;
          }
          if (!matchesPlan &&
              chosenPlan.name != null &&
              memberPlanName == chosenPlan.name!.toLowerCase()) {
            matchesPlan = true;
          }
        } else if (selectedPlanKey.startsWith('id:')) {
          matchesPlan = memberPlanIds.contains(selectedPlanKey.substring(3));
        } else if (selectedPlanKey.startsWith('name:')) {
          matchesPlan = memberPlanName == selectedPlanKey.substring(5).toLowerCase();
        } else {
          matchesPlan = memberPlanIds.contains(selectedPlanKey) ||
              memberPlanName == selectedPlanKey.toLowerCase();
        }
        if (!matchesPlan) return false;
      }

      // 3. Staff filter
      if (selectedStaffKey == 'unassigned') {
        if (!isMemberUnassigned(m, trainers)) return false;
      } else if (selectedStaffKey != 'all') {
        final memberTrainerIds = getMemberTrainerIds(m);
        final memberTrainerNames =
            getAssignedTrainerNames(m, trainers).map((n) => n.toLowerCase()).toList();
        bool matchesStaff = false;

        for (final refId in matchingTrainerRefs) {
          if (memberTrainerIds.contains(refId)) {
            matchesStaff = true;
            break;
          }
        }
        if (!matchesStaff && chosenStaff?.name != null) {
          matchesStaff = memberTrainerNames.contains(chosenStaff!.name!.toLowerCase());
        }
        if (!matchesStaff && selectedStaffKey.startsWith('id:')) {
          matchesStaff = memberTrainerIds.contains(selectedStaffKey.substring(3));
        } else if (!matchesStaff && selectedStaffKey.startsWith('name:')) {
          matchesStaff =
              memberTrainerNames.contains(selectedStaffKey.substring(5).toLowerCase());
        }
        if (!matchesStaff) return false;
      }

      // 4. Join date range filter
      if (fromDate != null || toDate != null) {
        final joinDate = getMemberJoinDate(m);
        if (joinDate == null) return false;
        final joinDay = _dateOnly(joinDate);
        if (fromDate != null && joinDay.isBefore(_dateOnly(fromDate))) {
          return false;
        }
        if (toDate != null && joinDay.isAfter(_dateOnly(toDate))) {
          return false;
        }
      }

      // 5. Summary card selection filter
      if (summaryFilter == PatientSummaryFilter.active && !isMemberActive(m)) {
        return false;
      }
      if (summaryFilter == PatientSummaryFilter.unassigned &&
          !isMemberUnassigned(m, trainers)) {
        return false;
      }

      return true;
    }).toList();
  }

  /// Generates an .xlsx workbook containing all filtered [members].
  static Uint8List buildPatientsExcelBytes(
    List<dynamic> members, {
    List<dynamic> trainers = const [],
    List<dynamic> plans = const [],
  }) {
    final excel = Excel.createExcel();
    const sheetName = 'Nutra Patients';
    final defaultSheet = excel.getDefaultSheet();
    if (defaultSheet != null && defaultSheet != sheetName) {
      excel.rename(defaultSheet, sheetName);
    }
    final sheet = excel[sheetName];

    sheet.appendRow([
      TextCellValue('Name'),
      TextCellValue('Phone'),
      TextCellValue('Email'),
      TextCellValue('Trainer'),
      TextCellValue('Membership Plan'),
      TextCellValue('Status'),
      TextCellValue('Join Date'),
      TextCellValue('City'),
      TextCellValue('Gender'),
    ]);

    for (final raw in members) {
      if (raw is! Map) continue;
      final m = Map<String, dynamic>.from(raw);
      final name = getMemberName(m);
      final phone = getMemberPhone(m);
      final email = getMemberEmail(m);
      final trainer = getAssignedTrainerLabel(m, trainers);
      final plan = getMemberPlanLabel(m, plans);
      final status = getMemberStatus(m);
      final joinDate = formatJoinDate(getMemberJoinDate(m));
      final city = (m['city'] ?? '').toString().trim();
      final gender = (m['gender'] ?? '').toString().trim();

      sheet.appendRow([
        TextCellValue(name),
        TextCellValue(phone.isEmpty ? '-' : phone),
        TextCellValue(email.isEmpty ? '-' : email),
        TextCellValue(trainer),
        TextCellValue(plan),
        TextCellValue(status),
        TextCellValue(joinDate),
        TextCellValue(city.isEmpty ? '-' : city),
        TextCellValue(gender.isEmpty ? '-' : gender),
      ]);
    }

    final encoded = excel.encode();
    if (encoded == null) {
      return Uint8List(0);
    }
    return Uint8List.fromList(encoded);
  }
}
