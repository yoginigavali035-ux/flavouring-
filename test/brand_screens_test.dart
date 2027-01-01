// Renders real screens with demo data, in one brand's name, logo and colours, to
// build/brand_screens/<id>/*.png (1080 x 2400). The people and numbers are made up.
//
//   flutter test test/brand_screens_test.dart --flavor <id> --dart-define-from-file=brands/<id>/defines.json
//
// Paths to the Flutter SDK fonts and the pub cache are for this PC.

import 'package:nutraite/core/brand/brand.dart';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:nutraite/core/services/health_connect_service.dart';
import 'package:nutraite/core/services/org_features_service.dart';
import 'package:nutraite/features/auth/nutra_login_screen.dart';
import 'package:nutraite/features/nutra_member/health/health_screen.dart';
import 'package:nutraite/features/nutra_member/member_dashboard.dart';
import 'package:nutraite/features/nutra_member/nutrition/meal_plan_detail_screen.dart';
import 'package:nutraite/features/nutra_member/nutrition/nutrition_screen.dart';
import 'package:nutraite/features/nutra_member/rewards/models/rewards_model.dart';
import 'package:nutraite/features/nutra_member/rewards/rewards_screen.dart';
import 'package:nutraite/features/nutra_member/sessions/sessions_screen.dart';
import 'package:nutraite/features/nutra_member/water_tracker_screen.dart';
import 'package:nutraite/features/nutra_member/workouts/workout_plan_screen.dart';
import 'package:nutraite/features/nutra_receptionist/receptionist_bottom_nav.dart';
import 'package:nutraite/features/nutra_trainer/trainer_bottom_nav.dart';
import 'package:nutraite/features/splash/brand_splash_screen.dart';

const _out = 'build/brand_screens/${Brand.id}';
// 1080 x 2400 px is a 393 x 873 dp phone, a common Android size. The images
// show only the top 2060 px or so, so the bottom bar stays out of sight.
const _dpr = 2.75;
// Room for the status bar.
const _statusBarDp = 40.0;
const _sdkFonts = 'C:/src/flutter/bin/cache/artifacts/material_fonts';
const _pubCache = 'C:/Users/Acer/AppData/Local/Pub/Cache/hosted/pub.dev';

// A fixed "now" so dates in the shots are stable.
final _now = DateTime(2026, 12, 15, 10, 5);
String _iso(DateTime d) => d.toIso8601String();
String _day(int daysAgo) => _iso(_now.subtract(Duration(days: daysAgo)));

class _DemoAuth extends AuthProvider {
  _DemoAuth(this.role, this.name, SharedPreferences prefs)
      : super(initialPrefs: prefs);
  final String role;
  final String name;
  @override
  bool get isInitialized => true;
  @override
  bool get isLoading => false;
  @override
  String? get initError => null;
  @override
  String? get nutraToken => 'demo-token';
  @override
  String? get currentRole => role;
  @override
  Map<String, dynamic>? get nutraUser => {
        'id': 'demo_user',
        '_id': 'demo_user',
        'name': name,
        'email': 'demo@example.com',
        'role': role,
        'status': 'active',
      };
}

class _DemoHealthConnect implements HealthConnectBridge {
  @override
  bool get isAndroidSupported => true;
  @override
  Future<HealthConnectAvailability> checkAvailability() async =>
      HealthConnectAvailability.available;
  @override
  Future<bool> hasStepsPermission() async => true;
  @override
  Future<bool> requestStepsPermission() async => true;
  @override
  Future<StepsPermissionRequestResult> requestStepsPermissionDetailed() async =>
      const StepsPermissionRequestResult(granted: true);
  @override
  Future<StepsConnectionStatus> resolveStepsConnectionStatus() async =>
      StepsConnectionStatus.connected;
  @override
  Future<TodayGoogleFitStepsResult> readTodayGoogleFitSteps() async =>
      const TodayGoogleFitStepsResult(status: TodayStepsReadStatus.ok, steps: 6240);
  @override
  Future<bool> openHealthConnectStore() async => true;
  @override
  Future<bool> openHealthConnectSettings() async => true;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _loadFonts() async {
  Future<void> load(String family, Iterable<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      if (!File(f).existsSync()) continue;
      final bytes = File(f).readAsBytesSync();
      loader.addFont(Future.value(ByteData.view(Uint8List.fromList(bytes).buffer)));
    }
    await loader.load();
  }

  final roboto = [
    'roboto-regular', 'roboto-medium', 'roboto-bold', 'roboto-black',
    'roboto-light', 'roboto-italic', 'roboto-mediumitalic', 'roboto-bolditalic',
  ].map((n) => '$_sdkFonts/$n.ttf').toList();
  for (final family in ['Inter', 'Roboto', 'monospace', 'Segoe UI', 'sans-serif', 'Arial', 'Helvetica', 'FlutterTest', 'Ahem']) {
    await load(family, roboto);
  }
  await load('MaterialIcons', ['$_sdkFonts/materialicons-regular.otf']);
  await load('Segoe UI Emoji', ['C:/Windows/Fonts/seguiemj.ttf']);

  // Icon fonts that come with packages are registered as packages/<pkg>/<family>.
  for (final pkg in ['phosphor_flutter-2.1.0', 'phosphoricons_flutter-1.1.1']) {
    final dir = '$_pubCache/$pkg';
    final name = pkg.substring(0, pkg.lastIndexOf('-'));
    final lines = File('$dir/pubspec.yaml').readAsLinesSync();
    String? family;
    for (final l in lines) {
      final f = RegExp(r'-\s*family:\s*(\S+)').firstMatch(l);
      if (f != null) family = f.group(1);
      final a = RegExp(r'-\s*asset:\s*(\S+)').firstMatch(l);
      if (a != null && family != null) {
        await load('packages/$name/$family', ['$dir/${a.group(1)}']);
      }
    }
  }
}

Widget _app(Widget screen, AuthProvider auth) => ChangeNotifierProvider<AuthProvider>.value(
      value: auth,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          primarySwatch: Colors.indigo,
          scaffoldBackgroundColor: const Color(0xFFf6f8fd),
          fontFamily: 'Inter',
          fontFamilyFallback: const ['Segoe UI Emoji'],
          appBarTheme: const AppBarTheme(
            elevation: 0,
            backgroundColor: Colors.white,
            iconTheme: IconThemeData(color: Colors.black),
            titleTextStyle: TextStyle(
              fontFamily: 'Inter',
              color: Colors.black,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        home: screen,
      ),
    );

Future<void> _shot(
  WidgetTester tester,
  String name,
  Widget screen, {
  String role = 'nutramember',
  String user = 'Priya Kulkarni',
  Future<void> Function(WidgetTester tester)? afterLoad,
}) async {
  SharedPreferences.setMockInitialValues({'nutra_token': 'demo-token', 'nutra_role': role});
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = _dpr;
  tester.view.padding = const FakeViewPadding(top: _statusBarDp * _dpr);
  tester.view.viewPadding = const FakeViewPadding(top: _statusBarDp * _dpr);
  debugDisableShadows = false;

  final key = GlobalKey();
  await tester.pumpWidget(_app(RepaintBoundary(key: key, child: screen), _DemoAuth(role, user, prefs)));
  for (var i = 0; i < 25; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 120));
  }
  if (afterLoad != null) {
    await afterLoad(tester);
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
  }

  await tester.runAsync(() async {
    final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: _dpr);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_out/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });

  await tester.pumpWidget(const SizedBox.shrink());
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
  debugDisableShadows = true;
  tester.view.reset();
}

// ── demo data ────────────────────────────────────────────────────────────────

final _mealPlan = <String, dynamic>{
  '_id': 'plan_demo',
  'name': 'Weight Loss - Vegetarian',
  'version': '2',
  'status': 'active',
  'sameMealsForAllDays': true,
  'description': 'Balanced vegetarian plan for steady weight loss.',
  'goal': 'weight_loss',
  'clinicName': Brand.appName,
  'creatorName': 'Dr. Meera Joshi',
  'targetCalories': 1450,
  'targetProtein': 75,
  'targetCarbs': 170,
  'targetFats': 45,
  'targetWater': 2.5,
  'durationNumberOfDays': 30,
  'meals': [
    {
      'mealType': 'early_morning', 'time': '07:00',
      'items': [
        {'name': 'Warm lemon water', 'quantity': '1 glass', 'calories': 10},
        {'name': 'Soaked almonds', 'quantity': '5 nos', 'calories': 35},
      ],
    },
    {
      'mealType': 'breakfast', 'time': '09:00',
      'items': [
        {'name': 'Vegetable poha', 'quantity': '1 bowl', 'calories': 250},
        {'name': 'Green tea', 'quantity': '1 cup', 'calories': 5},
      ],
    },
    {
      'mealType': 'mid_morning', 'time': '11:30',
      'items': [
        {'name': 'Papaya', 'quantity': '1 bowl', 'calories': 60},
      ],
    },
    {
      'mealType': 'lunch', 'time': '13:30',
      'items': [
        {'name': 'Jowar roti', 'quantity': '2 nos', 'calories': 220},
        {'name': 'Moong dal', 'quantity': '1 bowl', 'calories': 150},
        {'name': 'Cucumber salad', 'quantity': '1 plate', 'calories': 40},
      ],
    },
    {
      'mealType': 'evening_snack', 'time': '17:00',
      'items': [
        {'name': 'Roasted chana', 'quantity': '30 g', 'calories': 120},
        {'name': 'Buttermilk', 'quantity': '1 glass', 'calories': 45},
      ],
    },
    {
      'mealType': 'dinner', 'time': '20:00',
      'items': [
        {'name': 'Moong dal khichdi', 'quantity': '1 bowl', 'calories': 300},
        {'name': 'Curd', 'quantity': '1 small bowl', 'calories': 60},
      ],
    },
  ],
};

final _weights = [74.2, 73.6, 73.1, 72.4, 71.9, 71.5, 70.8, 70.3, 69.9, 69.4, 69.0, 68.5];

final _health = <String, dynamic>{
  'success': true,
  'data': {
    'weight': 68.5,
    'height': 162.0,
    'age': 34,
    'gender': 'female',
    'bmi': 26.1,
    'bmr': 1380,
    'category': 'Overweight',
    'weightHistory': [
      for (var i = 0; i < _weights.length; i++)
        {'date': _day((_weights.length - 1 - i) * 7), 'weight': _weights[i]},
    ],
  },
};

List<dynamic> _sessions() => [
      {
        '_id': 's1',
        'title': 'Diet follow-up consultation',
        'startTime': _iso(DateTime(2026, 12, 15, 10, 0)),
        'endTime': _iso(DateTime(2026, 12, 15, 10, 30)),
        'status': 'LIVE',
        'sessionUrl': 'https://example.com/live',
        'trainer': {'name': 'Dr. Meera Joshi'},
      },
      {
        '_id': 's2',
        'title': 'Yoga for better digestion',
        'startTime': _iso(DateTime(2026, 12, 17, 7, 0)),
        'endTime': _iso(DateTime(2026, 12, 17, 8, 0)),
        'status': 'SCHEDULED',
        'trainer': {'name': 'Coach Rohan Patil'},
      },
      {
        '_id': 's3',
        'title': 'Healthy cooking workshop',
        'startTime': _iso(DateTime(2026, 12, 19, 17, 0)),
        'endTime': _iso(DateTime(2026, 12, 19, 18, 0)),
        'status': 'SCHEDULED',
        'trainer': {'name': 'Dr. Meera Joshi'},
      },
      {
        '_id': 's4',
        'title': 'Monthly body composition review',
        'startTime': _iso(DateTime(2026, 12, 8, 11, 0)),
        'endTime': _iso(DateTime(2026, 12, 8, 11, 30)),
        'status': 'COMPLETED',
        'trainer': {'name': 'Dr. Meera Joshi'},
      },
    ];

// Some text (a RichText on Rewards, a TextButton label on Workouts) has no font family. flutter_test
// draws that as black boxes, so give it the app font before the shot.
void _fontForPlainRichText(WidgetTester tester) {
  for (final p in tester.renderObjectList<RenderParagraph>(find.byType(RichText))) {
    final t = p.text;
    if (t is! TextSpan || t.style?.fontFamily != null) continue;
    p.text = TextSpan(
      text: t.text,
      style: (t.style ?? const TextStyle()).copyWith(fontFamily: 'Inter'),
      children: t.children,
    );
  }
}

Map<String, dynamic> _ex(String name, int sets, String reps, String bodyPart, String equipment) =>
    {'name': name, 'sets': sets, 'reps': reps, 'bodyPart': bodyPart, 'equipment': equipment};

final _workoutProgram = <String, dynamic>{
  '_id': 'wp_demo',
  'name': 'Fat Loss',
  'goal': 'Weight Loss',
  'level': 'Beginner',
  'totalDays': 30,
  'activeDays': ['Tue', 'Wed', 'Fri', 'Sat'],
  'notes': 'Warm up for 5 minutes first. Sip water between sets.',
  'routines': {
    'Tue': [
      _ex('Cycling', 1, '15 min', 'cardio', 'stationary bike'),
      _ex('Glute bridge', 3, '15', 'upper legs', 'body weight'),
      _ex('Plank', 3, '30 sec', 'waist', 'body weight'),
    ],
    'Wed': [
      _ex('Brisk walk', 1, '25 min', 'cardio', 'body weight'),
      _ex('Lunges', 3, '10', 'upper legs', 'body weight'),
    ],
    'Fri': [
      _ex('Skipping', 3, '1 min', 'cardio', 'rope'),
      _ex('Dumbbell row', 3, '12', 'back', 'dumbbell'),
    ],
    'Sat': [
      _ex('Yoga flow', 1, '30 min', 'waist', 'body weight'),
    ],
  },
};

const _access = OrgFeatureAccess(defaultMealPlans: true, mealPlanMetricsDisplay: 'both');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await _loadFonts();
  });

  testWidgets('splash', (tester) async {
    await _shot(tester, 'splash', const BrandSplashScreen());
  });

  testWidgets('login', (tester) async {
    await _shot(tester, 'login', const NutraLoginScreen());
  });

  testWidgets('staff bars', (tester) async {
    await _shot(
      tester,
      'staff-bars',
      Scaffold(
        body: Column(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            ReceptionistBottomNav(activeIndex: 0, onTap: (_) {}),
            const TrainerBottomNav(activeIndex: 0),
          ],
        ),
      ),
    );
  });

  testWidgets('1 home', (tester) async {
    await _shot(
      tester,
      'member-home',
      MemberDashboardScreen(
        autoFetch: false,
        initialProfile: const {'name': 'Priya Kulkarni', 'status': 'active', 'weight': 68.5, 'bmi': 26.1},
        initialHealthData: const {'bmi': 26.1, 'category': 'Overweight'},
        initialWaterData: const {'totalGlasses': 6, 'goal': 8},
        initialActivityData: const {'steps': 6240, 'caloriesBurned': 280},
        initialMealLogs: const [
          {'mealType': 'breakfast', 'name': 'Vegetable poha', 'calories': 255},
          {'mealType': 'mid_morning', 'name': 'Papaya', 'calories': 60},
          {'mealType': 'lunch', 'name': 'Jowar roti, moong dal, salad', 'calories': 410},
        ],
        initialSessions: _sessions().take(3).toList(),
        initialPlans: const {},
        initialAdvertisements: const [],
        initialBloodTestTrackingEnabled: false,
        healthConnectService: _DemoHealthConnect(),
      ),
    );
  });

  testWidgets('2 meal check', (tester) async {
    await _shot(
      tester,
      'member-meals',
      NutritionScreen(
        nowProvider: () => _now,
        initialTab: 0,
        initialMealsSubTab: 1,
        mealPlansEnabledOverride: true,
        selfServiceEnabledOverride: true,
        metricsDisplayOverride: 'both',
        onFetchAccess: () async => _access,
        onFetchActivePlans: () async => [_mealPlan],
        onFetchDayMeals: (_) async => const [
          {'mealType': 'early_morning', 'name': 'Warm lemon water', 'calories': 10, 'status': 'completed'},
          {'mealType': 'breakfast', 'name': 'Vegetable poha', 'calories': 250, 'status': 'completed'},
        ],
        onFetchRecipeLibrary: () async => const [],
        onFetchRecipes: () async => const [],
        onFetchHistory: (_, _) async => const [],
        onFetchNutritionGoals: () async => null,
      ),
    );
  });

  testWidgets('3 plan detail', (tester) async {
    await _shot(tester, 'member-plan-detail', MealPlanDetailScreen(plan: _mealPlan));
  });

  testWidgets('4 health', (tester) async {
    await _shot(
      tester,
      'member-health',
      HealthScreen(
        onFetchHealth: () async => _health,
        onFetchBodyComposition: () async => const [],
        onFetchBodyCompositionReports: () async => const [],
      ),
    );
  });

  testWidgets('5 sessions', (tester) async {
    await _shot(
      tester,
      'member-sessions',
      SessionsScreen(
        currentTimeOverride: _now,
        onFetchSessions: () async => _sessions(),
        onFetchAppointments: () async => const [],
        onJoinSession: (_) async => null,
      ),
    );
  });

  testWidgets('6 water and activity', (tester) async {
    await _shot(
      tester,
      'member-water',
      WaterTrackerScreen(
        initialTab: 1,
        nowProvider: () => _now,
        onFetchWaterData: () async => {
          'totalGlasses': 6.0,
          'goal': 8.0,
          'history': [
            for (var i = 6; i >= 0; i--)
              {'date': _day(i), 'glasses': [7.0, 8.0, 6.0, 8.0, 5.0, 7.0, 6.0][6 - i]},
          ],
        },
        onAddWater: (_) async => true,
        onFetchActivityData: () async => {'steps': 6240, 'workoutDuration': 30, 'caloriesBurned': 280},
        onAddActivity: (_, _) async => true,
      ),
    );
  });
  testWidgets('7 workouts', (tester) async {
    await _shot(
      tester,
      'member-workouts',
      WorkoutPlanScreen(
        initialTab: 0,
        exerciseLibraryEnabledOverride: false,
        memberIdOverride: 'demo_user',
        onFetchActiveProgram: () async => _workoutProgram,
        onFetchWorkoutDetails: (_) async => null,
        onFetchExercisesPage: (_, _) async => null,
        // The screen marks today's logged exercises by the real clock.
        onFetchCompletedWorkouts: () async => [
          {
            'completedAt': DateTime.now().toIso8601String(),
            'duration': 15,
            'exercises': [
              {'name': 'Cycling', 'duration': 900, 'sets': 1, 'reps': 1},
            ],
          },
        ],
        onSaveCompletedWorkout: (_, _) async => null,
      ),
      afterLoad: (tester) async {
        await tester.tap(find.text('Open Weekly Schedule'));
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 120));
        }
        _fontForPlainRichText(tester);
      },
    );
  });

  testWidgets('8 rewards', (tester) async {
    await _shot(
      tester,
      'member-rewards',
      RewardsScreen(
        onFetchRewards: () async => RewardsBundle(
          summary: RewardsSummaryModel(
            points: 2450,
            coins: 180,
            level: 3,
            streak: 12,
            rank: 2,
            nextLevelAt: 3000,
          ),
          leaderboard: [
            for (final e in [
              [1, 'Anita Deshmukh', 21, 4, 3120, false],
              [2, 'Priya Kulkarni', 12, 3, 2450, true],
              [3, 'Rahul Shinde', 9, 3, 2210, false],
              [4, 'Sneha Pawar', 7, 2, 1840, false],
              [5, 'Vikram Joshi', 5, 2, 1520, false],
            ])
              LeaderboardItemModel.fromJson({
                'rank': e[0],
                'name': e[1],
                'streak': e[2],
                'level': e[3],
                'points': e[4],
                'isCurrentUser': e[5],
              }),
          ],
          dailyStatus: DailyCheckInStatusModel(
            workoutCompleted: true,
            dietCompleted: false,
            alreadyLogged: false,
          ),
        ),
        onLogDailyWins: ({required workoutCompleted, required dietCompleted}) async => null,
      ),
      afterLoad: (tester) async => _fontForPlainRichText(tester),
    );
  });
}
