// Typed data layer for Admin → Workout Plans.
//
// Everything that arrives from the API is `dynamic`. These helpers convert it
// into concrete Dart types up front, so widgets never call extension members
// (such as the terminology `.t` getter) on `dynamic` values — the cause of
// "NoSuchMethodError: Class 'String' has no instance getter 't'".
//
// Save payloads and counting rules mirror the web WorkoutPlanBuilder.jsx.

const List<String> kWorkoutDays = <String>[
  'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun',
];
const List<String> kWorkoutLevels = <String>[
  'Beginner', 'Intermediate', 'Advanced',
];
const String kDefaultWorkoutDuration = '4 Weeks';
const int kDefaultValidityDays = 30;
const String kMasterRoutineKey = 'master';

/// Sentinel used by the goal picker for "Other / Custom". Never sent to the
/// API, and cannot collide with an organization goal name.
const String kCustomGoalKey = '\u0000custom-goal';

const Map<String, String> _dayAliases = <String, String>{
  '1': 'Mon', 'mon': 'Mon', 'monday': 'Mon',
  '2': 'Tue', 'tue': 'Tue', 'tues': 'Tue', 'tuesday': 'Tue',
  '3': 'Wed', 'wed': 'Wed', 'wednesday': 'Wed',
  '4': 'Thu', 'thu': 'Thu', 'thur': 'Thu', 'thurs': 'Thu', 'thursday': 'Thu',
  '5': 'Fri', 'fri': 'Fri', 'friday': 'Fri',
  '6': 'Sat', 'sat': 'Sat', 'saturday': 'Sat',
  '7': 'Sun', 'sun': 'Sun', 'sunday': 'Sun',
};

/// `Mon`…`Sun` for a stored day (short/long names, 1–7, or {label|name|day}).
String? normalizeWorkoutDay(dynamic value) {
  dynamic v = value;
  if (v is Map) v = v['label'] ?? v['name'] ?? v['day'];
  if (v == null) return null;
  return _dayAliases['$v'.trim().toLowerCase()];
}

/// Unique days in Mon→Sun order.
List<String> sortWorkoutDays(Iterable<dynamic> raw) {
  final set = raw.map(normalizeWorkoutDay).whereType<String>().toSet();
  return kWorkoutDays.where(set.contains).toList();
}

/// Plain text for a scalar API value (`null` → '', objects → '').
String workoutText(dynamic value) {
  if (value == null) return '';
  if (value is String) return value.trim();
  if (value is num || value is bool) return '$value';
  return '';
}

/// A goal as stored on a template or listed by `/plan-goals`: normally plain
/// text ("Weight loss"); older records may hold an object such as
/// `{_id, name}` or `{label}` / `{value}`.
String workoutGoalText(dynamic value) {
  if (value is Map) {
    for (final key in const ['name', 'label', 'title', 'value', 'goal']) {
      final text = workoutGoalText(value[key]);
      if (text.isNotEmpty) return text;
    }
    return '';
  }
  return workoutText(value);
}

int? workoutInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(workoutText(value));
}

bool workoutBool(dynamic value) =>
    value == true || (value is String && value.toLowerCase() == 'true') || value == 1;

String workoutId(dynamic json) {
  if (json is! Map) return '';
  final id = json['_id'] ?? json['id'];
  if (id is Map) return workoutText(id[r'$oid'] ?? id['_id']);
  return workoutText(id);
}

class WorkoutGoalOption {
  const WorkoutGoalOption({required this.id, required this.name});
  final String id;
  final String name;
}

/// Parses `/plan-goals` data: `[{_id, name}]`, plain strings, or older
/// object shapes. Blank entries are skipped and names de-duplicated.
List<WorkoutGoalOption> parseWorkoutGoalOptions(dynamic raw) {
  final list = raw is List ? raw : const <dynamic>[];
  final seen = <String>{};
  final out = <WorkoutGoalOption>[];
  for (final item in list) {
    final name = workoutGoalText(item);
    if (name.isEmpty || !seen.add(name.toLowerCase())) continue;
    out.add(WorkoutGoalOption(id: item is Map ? workoutId(item) : '', name: name));
  }
  return out;
}

// ── Exercises ───────────────────────────────────────────────────────────────

class WorkoutSetRow {
  WorkoutSetRow({this.set = '1', this.reps = '10-12', this.weight = ''});
  String set;
  String reps;
  String weight;

  WorkoutSetRow copy() => WorkoutSetRow(set: set, reps: reps, weight: weight);
  Map<String, dynamic> toJson() =>
      <String, dynamic>{'set': set, 'reps': reps, 'weight': weight};
}

int _exerciseSeq = 0;
String newWorkoutExerciseId() =>
    '${DateTime.now().microsecondsSinceEpoch}${_exerciseSeq++}';

class WorkoutExercise {
  WorkoutExercise({
    String? id,
    required this.name,
    List<WorkoutSetRow>? sets,
    this.rest = '60s',
    this.time = '',
    this.video = '',
    this.instructions = '',
    this.gifUrl = '',
    Map<String, dynamic>? extra,
  })  : id = (id == null || id.isEmpty) ? newWorkoutExerciseId() : id,
        sets = (sets == null || sets.isEmpty) ? [WorkoutSetRow()] : sets,
        extra = extra ?? <String, dynamic>{};

  final String id;
  String name;
  List<WorkoutSetRow> sets;
  String rest;
  String time;
  String video;
  String instructions;
  String gifUrl;

  /// Fields the app does not edit, kept so a save does not drop them.
  final Map<String, dynamic> extra;

  static const _known = {
    'id', 'name', 'sets', 'reps', 'repsPerSet', 'setRepPairs', 'weight',
    'rest', 'time', 'video', 'instructions', 'gifUrl', '_id',
  };

  /// Reads a routine item (web `getExerciseSetRows` semantics for sets).
  factory WorkoutExercise.fromJson(Map json) {
    final fallbackReps = workoutText(json['repsPerSet']).isNotEmpty
        ? workoutText(json['repsPerSet'])
        : (workoutText(json['reps']).isNotEmpty ? workoutText(json['reps']) : '10-12');
    final fallbackWeight = workoutText(json['weight']);
    final rows = <WorkoutSetRow>[];
    final pairs = json['setRepPairs'];
    if (pairs is List && pairs.isNotEmpty) {
      for (var i = 0; i < pairs.length; i++) {
        final p = pairs[i] is Map ? pairs[i] as Map : const {};
        final set = workoutText(p['set']);
        final reps = workoutText(p['reps']);
        final weight = workoutText(p['weight']);
        rows.add(WorkoutSetRow(
          set: set.isEmpty ? '${i + 1}' : set,
          reps: reps.isEmpty ? fallbackReps : reps,
          weight: weight.isEmpty ? fallbackWeight : weight,
        ));
      }
    } else {
      final count = (workoutInt(json['sets']) ?? 1).clamp(1, 50);
      for (var i = 0; i < count; i++) {
        rows.add(WorkoutSetRow(set: '${i + 1}', reps: fallbackReps, weight: fallbackWeight));
      }
    }
    final extra = <String, dynamic>{};
    json.forEach((k, v) {
      if (!_known.contains('$k')) extra['$k'] = v;
    });
    return WorkoutExercise(
      id: workoutText(json['id']).isNotEmpty ? workoutText(json['id']) : workoutText(json['_id']),
      name: workoutText(json['name']),
      sets: rows,
      rest: workoutText(json['rest']),
      time: workoutText(json['time']),
      video: workoutText(json['video']),
      instructions: _instructionsText(json['instructions']),
      gifUrl: workoutText(json['gifUrl']),
      extra: extra,
    );
  }

  /// A routine entry pre-filled from a library exercise (web
  /// `handleExerciseSelect` defaults).
  factory WorkoutExercise.fromCatalogue(Map ex) {
    final count = (workoutInt(ex['defaultSets'] ?? ex['sets']) ?? 1).clamp(1, 50);
    var reps = workoutText(ex['defaultRepsPerSet']);
    if (reps.isEmpty) reps = workoutText(ex['defaultReps']);
    if (reps.isEmpty) reps = '10-12';
    var weight = workoutText(ex['defaultWeight']);
    if (weight.isEmpty) weight = workoutText(ex['weight']);
    final rest = workoutText(ex['defaultRest']);
    var instructions = workoutText(ex['description']);
    if (instructions.isEmpty) instructions = _instructionsText(ex['instructions']);
    return WorkoutExercise(
      name: workoutText(ex['name']),
      sets: [
        for (var i = 0; i < count; i++)
          WorkoutSetRow(set: '${i + 1}', reps: reps, weight: weight),
      ],
      rest: rest.isEmpty ? '60s' : rest,
      video: workoutText(ex['videoUrl']),
      instructions: instructions,
      gifUrl: workoutText(ex['gifUrl']),
    );
  }

  static String _instructionsText(dynamic v) =>
      v is List ? v.map(workoutText).where((s) => s.isNotEmpty).join('\n') : workoutText(v);

  String get firstReps => sets.first.reps.trim().isEmpty ? '10-12' : sets.first.reps.trim();

  /// Shape saved by the web builder (`handleAddExercise`).
  Map<String, dynamic> toJson() {
    final rows = <WorkoutSetRow>[
      for (var i = 0; i < sets.length; i++)
        WorkoutSetRow(
          set: sets[i].set.trim().isEmpty ? '${i + 1}' : sets[i].set.trim(),
          reps: sets[i].reps.trim().isEmpty ? '10-12' : sets[i].reps.trim(),
          weight: sets[i].weight.trim(),
        ),
    ];
    return <String, dynamic>{
      ...extra,
      'id': id,
      'name': name.trim(),
      'sets': '${rows.length}',
      'reps': rows.first.reps,
      'repsPerSet': rows.first.reps,
      'setRepPairs': rows.map((r) => r.toJson()).toList(),
      'weight': rows.first.weight,
      'rest': rest.trim(),
      'time': time.trim(),
      'video': video.trim(),
      'instructions': instructions.trim(),
      'gifUrl': gifUrl.trim(),
    };
  }

  WorkoutExercise copy({bool newId = false}) => WorkoutExercise(
        id: newId ? null : id,
        name: name,
        sets: sets.map((s) => s.copy()).toList(),
        rest: rest,
        time: time,
        video: video,
        instructions: instructions,
        gifUrl: gifUrl,
        extra: Map<String, dynamic>.from(extra),
      );
}

/// Web `getExerciseCount`: every exercise in every routine list, including
/// the `master` list and each day's copy of it.
int countRoutineExercises(dynamic routines) {
  if (routines is! Map) return 0;
  var count = 0;
  for (final v in routines.values) {
    if (v is List) count += v.length;
  }
  return count;
}

// ── Template form state ─────────────────────────────────────────────────────

class WorkoutFormIssue {
  const WorkoutFormIssue(this.step, this.message);
  final int step;
  final String message;
}

/// Everything the three-step editor edits. Also the local draft format.
class WorkoutTemplateDraft {
  WorkoutTemplateDraft({
    this.templateId,
    this.name = '',
    this.goal = '',
    this.customGoal = '',
    this.level = 'Beginner',
    this.duration = kDefaultWorkoutDuration,
    this.notes = '',
    this.description = '',
    this.validityDays = '$kDefaultValidityDays',
    List<String>? activeDays,
    this.sameRoutine = true,
    Map<String, List<WorkoutExercise>>? routines,
  })  : activeDays = activeDays ?? <String>[],
        routines = routines ?? <String, List<WorkoutExercise>>{};

  /// Set when editing an existing template (`PUT /gym/templates/:id`).
  String? templateId;
  String name;

  /// Selected goal name, or [kCustomGoalKey].
  String goal;
  String customGoal;
  String level;
  String duration;
  String notes;
  String description;
  String validityDays;
  List<String> activeDays;
  bool sameRoutine;
  Map<String, List<WorkoutExercise>> routines;

  String get goalValue => goal == kCustomGoalKey ? customGoal.trim() : goal.trim();

  /// Exercises of the routine shown for [key] (`master` or a day).
  List<WorkoutExercise> routine(String key) => routines.putIfAbsent(key, () => []);

  /// Loads a saved template (web `openEditModal`), keeping the stored goal
  /// text exactly: an organization goal is selected only on an exact match,
  /// anything else is kept as a custom goal.
  factory WorkoutTemplateDraft.fromTemplate(
    Map template,
    List<WorkoutGoalOption> goals,
  ) {
    final rawRoutines = template['routines'] is Map
        ? Map<String, dynamic>.from(template['routines'] as Map)
        : <String, dynamic>{};
    final routineKeys = rawRoutines.keys.where((k) => k != kMasterRoutineKey).toList();

    final rawDays = template['activeDays'] is List && (template['activeDays'] as List).isNotEmpty
        ? template['activeDays'] as List
        : routineKeys;
    final activeDays = sortWorkoutDays(rawDays);

    final same = workoutBool(template['sameRoutineForAllDays']) ||
        routineKeys.length == 1 ||
        rawRoutines.containsKey(kMasterRoutineKey);

    List<WorkoutExercise> parseList(dynamic v) => v is List
        ? v.whereType<Map>().map(WorkoutExercise.fromJson).toList()
        : <WorkoutExercise>[];

    final routines = <String, List<WorkoutExercise>>{};
    for (final entry in rawRoutines.entries) {
      final key = entry.key == kMasterRoutineKey
          ? kMasterRoutineKey
          : normalizeWorkoutDay(entry.key);
      if (key == null || routines.containsKey(key)) continue;
      routines[key] = parseList(entry.value);
    }
    if (same && (routines[kMasterRoutineKey] ?? const []).isEmpty) {
      final first = routines.values.firstWhere((l) => l.isNotEmpty, orElse: () => const []);
      routines[kMasterRoutineKey] = first.map((e) => e.copy(newId: true)).toList();
    }

    final goalText = workoutGoalText(template['goal']);
    final isListed = goals.any((g) => g.name == goalText);

    final validity = workoutInt(template['totalDays']);
    final level = workoutText(template['level']);
    final duration = workoutText(template['duration']);

    return WorkoutTemplateDraft(
      templateId: workoutId(template).isEmpty ? null : workoutId(template),
      name: workoutText(template['name']),
      goal: goalText.isEmpty ? '' : (isListed ? goalText : kCustomGoalKey),
      customGoal: isListed ? '' : goalText,
      level: level.isEmpty ? 'Beginner' : level,
      duration: duration.isEmpty ? kDefaultWorkoutDuration : duration,
      notes: workoutText(template['notes']),
      description: workoutText(template['description']),
      validityDays: '${(validity == null || validity <= 0) ? kDefaultValidityDays : validity}',
      activeDays: activeDays,
      sameRoutine: same,
      routines: routines,
    );
  }

  /// Switches between one master routine and per-day routines without
  /// losing work: the empty side is seeded from the filled one.
  void setSameRoutine(bool value) {
    if (value == sameRoutine) return;
    sameRoutine = value;
    if (value) {
      if ((routines[kMasterRoutineKey] ?? const []).isEmpty) {
        for (final day in activeDays) {
          final list = routines[day] ?? const <WorkoutExercise>[];
          if (list.isNotEmpty) {
            routines[kMasterRoutineKey] = list.map((e) => e.copy(newId: true)).toList();
            break;
          }
        }
      }
    } else {
      final master = routines[kMasterRoutineKey] ?? const <WorkoutExercise>[];
      if (master.isNotEmpty) {
        for (final day in activeDays) {
          if ((routines[day] ?? const []).isEmpty) {
            routines[day] = master.map((e) => e.copy(newId: true)).toList();
          }
        }
      }
    }
  }

  void toggleDay(String day) {
    final next = {...activeDays};
    if (!next.remove(day)) next.add(day);
    activeDays = kWorkoutDays.where(next.contains).toList();
    if (!sameRoutine && (routines[day] ?? const []).isEmpty) {
      final master = routines[kMasterRoutineKey] ?? const <WorkoutExercise>[];
      if (master.isNotEmpty && activeDays.contains(day)) {
        routines[day] = master.map((e) => e.copy(newId: true)).toList();
      }
    }
  }

  /// Problems that block saving, in step order (web `handleSaveTemplate`).
  List<WorkoutFormIssue> validate() {
    final issues = <WorkoutFormIssue>[];
    if (name.trim().isEmpty) {
      issues.add(const WorkoutFormIssue(1, 'Please enter a template name'));
    }
    if (goalValue.isEmpty) {
      issues.add(const WorkoutFormIssue(1, 'Please select or specify a goal'));
    }
    final validity = int.tryParse(validityDays.trim());
    if (validity == null || validity < 1) {
      issues.add(const WorkoutFormIssue(1, 'Validity must be at least 1 day'));
    }
    if (activeDays.isEmpty) {
      issues.add(const WorkoutFormIssue(1, 'Please select at least one active training day'));
    }
    return issues;
  }

  /// Routines exactly as saved: the master list plus a copy per active day
  /// when one routine is shared, otherwise one list per active day.
  Map<String, dynamic> payloadRoutines() {
    if (sameRoutine) {
      final master = routines.containsKey(kMasterRoutineKey)
          ? routines[kMasterRoutineKey]!
          : routines.values.firstWhere((l) => l.isNotEmpty, orElse: () => <WorkoutExercise>[]);
      final json = master.map((e) => e.toJson()).toList();
      return <String, dynamic>{
        kMasterRoutineKey: json,
        for (final day in activeDays) day: json,
      };
    }
    return <String, dynamic>{
      for (final day in activeDays)
        day: (routines[day] ?? const <WorkoutExercise>[]).map((e) => e.toJson()).toList(),
    };
  }

  /// Body for `POST /gym/templates` and `PUT /gym/templates/:id`.
  Map<String, dynamic> toPayload() => <String, dynamic>{
        'name': name.trim(),
        'goal': goalValue,
        'level': level,
        'duration': duration.trim().isEmpty ? kDefaultWorkoutDuration : duration.trim(),
        'totalDays': int.tryParse(validityDays.trim()) ?? kDefaultValidityDays,
        'activeDays': activeDays,
        'daysPerWeek': activeDays.length,
        'notes': notes.trim(),
        'description': description.trim(),
        'sameRoutineForAllDays': sameRoutine,
        'routines': payloadRoutines(),
        'module': 'nutra',
      };

  // Local draft serialization.
  Map<String, dynamic> toJson() => <String, dynamic>{
        'templateId': templateId,
        'name': name,
        'goal': goal == kCustomGoalKey ? null : goal,
        'isCustomGoal': goal == kCustomGoalKey,
        'customGoal': customGoal,
        'level': level,
        'duration': duration,
        'notes': notes,
        'description': description,
        'validityDays': validityDays,
        'activeDays': activeDays,
        'sameRoutine': sameRoutine,
        'routines': routines.map(
          (k, v) => MapEntry(k, v.map((e) => e.toJson()).toList()),
        ),
      };

  factory WorkoutTemplateDraft.fromJson(Map json) {
    final routines = <String, List<WorkoutExercise>>{};
    if (json['routines'] is Map) {
      (json['routines'] as Map).forEach((k, v) {
        if (v is List) {
          routines['$k'] = v.whereType<Map>().map(WorkoutExercise.fromJson).toList();
        }
      });
    }
    final templateId = workoutText(json['templateId']);
    return WorkoutTemplateDraft(
      templateId: templateId.isEmpty ? null : templateId,
      name: workoutText(json['name']),
      goal: workoutBool(json['isCustomGoal']) ? kCustomGoalKey : workoutText(json['goal']),
      customGoal: workoutText(json['customGoal']),
      level: workoutText(json['level']).isEmpty ? 'Beginner' : workoutText(json['level']),
      duration: workoutText(json['duration']).isEmpty
          ? kDefaultWorkoutDuration
          : workoutText(json['duration']),
      notes: workoutText(json['notes']),
      description: workoutText(json['description']),
      validityDays: workoutText(json['validityDays']).isEmpty
          ? '$kDefaultValidityDays'
          : workoutText(json['validityDays']),
      activeDays: json['activeDays'] is List ? sortWorkoutDays(json['activeDays'] as List) : null,
      sameRoutine: json['sameRoutine'] == null ? true : workoutBool(json['sameRoutine']),
      routines: routines,
    );
  }
}

// ── Saved template (list, view) ─────────────────────────────────────────────

/// Read-only view of a saved template, typed for display.
class WorkoutTemplateSummary {
  WorkoutTemplateSummary(this.raw);
  final Map<String, dynamic> raw;

  String get id => workoutId(raw);
  String get name => workoutText(raw['name']).isEmpty ? 'Untitled plan' : workoutText(raw['name']);
  String get goal => workoutGoalText(raw['goal']);
  String get level => workoutText(raw['level']);
  String get duration => workoutText(raw['duration']);
  String get notes => workoutText(raw['notes']);
  String get description => workoutText(raw['description']);
  int? get totalDays => workoutInt(raw['totalDays']);
  int get exerciseCount => countRoutineExercises(raw['routines']);
  List<String> get assignedTo => raw['assignedTo'] is List
      ? (raw['assignedTo'] as List).map((e) => e is Map ? workoutId(e) : workoutText(e)).toList()
      : const <String>[];
  int get usedBy => workoutInt(raw['usageCount']) ?? assignedTo.length;

  /// Exercises per training day, as the web preview groups them: sorted
  /// active days (capped at daysPerWeek), using `master` for every day when
  /// present, else the day's key, short key, or day number.
  List<MapEntry<String, List<WorkoutExercise>>> exercisesByDay() {
    final routines = raw['routines'] is Map ? raw['routines'] as Map : const {};
    final rawDays = raw['activeDays'] is List ? raw['activeDays'] as List : const [];
    final days = sortWorkoutDays(rawDays);
    final cap = workoutInt(raw['daysPerWeek']) ?? days.length;
    final shown = days.take(cap <= 0 ? days.length : cap).toList();

    List<WorkoutExercise> parse(dynamic v) =>
        v is List ? v.whereType<Map>().map(WorkoutExercise.fromJson).toList() : const [];

    final master = routines[kMasterRoutineKey];
    return [
      for (var i = 0; i < shown.length; i++)
        MapEntry(shown[i], () {
          if (master is List) return parse(master);
          final day = shown[i];
          final number = '${kWorkoutDays.indexOf(day) + 1}';
          for (final key in [day, day.toLowerCase(), number, '${i + 1}']) {
            if (routines[key] is List) return parse(routines[key]);
          }
          return <WorkoutExercise>[];
        }()),
    ];
  }
}
