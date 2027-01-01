import 'package:nutraite/core/brand/brand.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/providers/text_scale_provider.dart';
import '../../../core/services/api_service.dart';
import '../member_bottom_nav.dart';
import '../member_navigation.dart';
import 'classes_theme.dart';
import 'models/gym_class_model.dart';

class ClassesScreen extends StatefulWidget {
  final int initialTab;
  final ClassesListFetcher? onFetchClasses;
  final MyClassesFetcher? onFetchMyClasses;
  final ClassBooker? onBookClass;
  final DateTime Function()? nowProvider;

  const ClassesScreen({
    super.key,
    this.initialTab = 0,
    this.onFetchClasses,
    this.onFetchMyClasses,
    this.onBookClass,
    this.nowProvider,
  });

  @override
  State<ClassesScreen> createState() => _ClassesScreenState();
}

class _ClassesScreenState extends State<ClassesScreen> {
  static const List<String> _tabTitles = [
    'Schedule',
    'My Classes',
    'Book Class',
  ];

  static const List<String> _dayFilterOptions = [
    'All days',
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static const List<String> _myClassesFilterOptions = [
    'All classes',
    'Today',
    'Upcoming',
    'Past',
  ];

  late int _activeTab;
  double _textScaleChoice = 1.0;

  // Data state shared across all 3 tabs
  bool _isLoading = true;
  String? _loadError;
  List<GymClass> _allClasses = [];
  List<GymClass> _myClasses = [];
  Set<String> _myEnrolledIds = {};
  final Set<String> _bookingIds = {};
  String? _bookingError;

  // Schedule tab state
  late DateTime _selectedDate;

  // Book Class tab state
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String _dayFilter = 'All days';
  String _difficultyFilter = 'All levels';

  // My Classes tab state
  String _myClassesFilter = 'All classes';

  DateTime _now() => widget.nowProvider?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab.clamp(0, 2);
    final now = _now();
    _selectedDate = DateTime(now.year, now.month, now.day);
    _loadTextScaleChoice();
    _fetchAllData();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadTextScaleChoice() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final val = prefs.getDouble('nutra_member_text_scale') ?? 1.0;
      if (mounted) {
        setState(() => _textScaleChoice = val);
      }
    } catch (_) {}
  }

  List<GymClass> _parseClassList(List<dynamic> raw) {
    final List<GymClass> out = [];
    final Set<String> seenIds = {};
    for (final item in raw) {
      if (item is! Map) continue;
      final cls = GymClass.fromJson(Map<String, dynamic>.from(item));
      if (cls.id.isNotEmpty) {
        if (seenIds.contains(cls.id)) continue;
        seenIds.add(cls.id);
      }
      out.add(cls);
    }
    return out;
  }

  List<dynamic> _extractDataList(dynamic body) {
    if (body is List) return List<dynamic>.from(body);
    if (body is Map) {
      if (body['success'] == false) {
        throw Exception(
          body['message']?.toString() ?? 'Failed to load classes.',
        );
      }
      final raw = body['data'] ?? body['classes'] ?? body['result'];
      if (raw is List) return List<dynamic>.from(raw);
    }
    return const [];
  }

  Future<void> _fetchAllData({bool silent = false}) async {
    if (!mounted) return;
    if (!silent) {
      setState(() {
        _isLoading = true;
        _loadError = null;
      });
    }

    try {
      final classesFuture = widget.onFetchClasses != null
          ? widget.onFetchClasses!()
          : ApiService.get(
              ApiConstants.gymClasses,
            ).then((res) => _extractDataList(res.data));

      final myFuture = widget.onFetchMyClasses != null
          ? widget.onFetchMyClasses!()
          : ApiService.get(ApiConstants.gymMyClasses)
                .then((res) => _extractDataList(res.data))
                .catchError((_) => <dynamic>[]);

      final results = await Future.wait([classesFuture, myFuture]);
      if (!mounted) return;

      final parsedAll = _parseClassList(results[0]);
      final parsedMy = _parseClassList(results[1]);
      final enrolledIds = parsedMy
          .map((c) => c.id)
          .where((id) => id.isNotEmpty)
          .toSet();

      setState(() {
        _allClasses = parsedAll;
        _myClasses = parsedMy;
        _myEnrolledIds = enrolledIds;
        _loadError = null;
      });
    } catch (e) {
      if (!mounted) return;
      if (!silent) {
        setState(() {
          _loadError = e.toString().replaceFirst('Exception: ', '');
          if (_loadError == null || _loadError!.trim().isEmpty) {
            _loadError = 'Failed to load classes. Please try again.';
          }
        });
      }
    } finally {
      if (mounted && !silent) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _handleBookClass(GymClass cls) async {
    if (cls.id.isEmpty) return;
    if (_bookingIds.contains(cls.id) ||
        _myEnrolledIds.contains(cls.id) ||
        cls.isFull) {
      return;
    }

    setState(() {
      _bookingIds.add(cls.id);
      _bookingError = null;
    });

    try {
      Map<String, dynamic>? responseMap;
      if (widget.onBookClass != null) {
        responseMap = await widget.onBookClass!(cls.id);
      } else {
        final res = await ApiService.post(ApiConstants.gymBookClass(cls.id));
        if (res.data is Map) {
          responseMap = Map<String, dynamic>.from(res.data as Map);
        }
      }

      if (!mounted) return;

      if (responseMap == null || responseMap['success'] == false) {
        final reason =
            responseMap?['message']?.toString() ??
            responseMap?['error']?.toString() ??
            'Could not complete booking.';
        setState(() => _bookingError = reason);
        _showSnack(reason, isError: true);
        return;
      }

      // Booking succeeded: update shared state immediately and refresh all tabs.
      final updatedClass = cls.copyWith(
        enrolledMembersCount: cls.enrolledMembersCount + 1,
      );
      setState(() {
        _myEnrolledIds = {..._myEnrolledIds, cls.id};
        _allClasses = _allClasses
            .map((c) => c.id == cls.id ? updatedClass : c)
            .toList();
        if (!_myClasses.any((c) => c.id == cls.id)) {
          _myClasses = [updatedClass, ..._myClasses];
        }
        _bookingError = null;
      });

      _showSnack('Booked "${cls.className}"!');
      await _fetchAllData(silent: true);
    } on DioException catch (err) {
      if (!mounted) return;
      final reason = err.response?.data is Map
          ? (err.response?.data['message'] ??
                    err.response?.data['error'] ??
                    err.message ??
                    'Booking failed.')
                .toString()
          : (err.message ?? 'Booking failed.');
      setState(() => _bookingError = reason);
      _showSnack(reason, isError: true);
    } catch (e) {
      if (!mounted) return;
      final reason = e.toString().replaceFirst('Exception: ', '');
      setState(() => _bookingError = reason);
      _showSnack(reason, isError: true);
    } finally {
      if (mounted) {
        setState(() => _bookingIds.remove(cls.id));
      }
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: isError
              ? ClassesTheme.coralText
              : ClassesTheme.forestGreen,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Row(
            children: [
              Icon(
                isError
                    ? Icons.error_outline_rounded
                    : Icons.check_circle_rounded,
                color: Colors.white,
                size: 19,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
  }

  void _switchTab(int index) {
    final target = index.clamp(0, 2);
    if (_activeTab != target) {
      setState(() => _activeTab = target);
    }
  }

  void _openBookAllDays() {
    setState(() {
      _dayFilter = 'All days';
      _activeTab = 2;
    });
  }

  // ── Schedule Helpers ──────────────────────────────────────────────────────

  void _shiftWeek(int weeks) {
    setState(() {
      _selectedDate = _selectedDate.add(Duration(days: weeks * 7));
    });
  }

  List<GymClass> _classesForDate(DateTime date) {
    return _allClasses.where((c) => c.isScheduledOnDate(date)).toList();
  }

  /// Finds the soonest upcoming class after [_selectedDate] (preferring unbooked).
  _NextAvailableResult? _findNextAvailableClass() {
    if (_allClasses.isEmpty) return null;
    _NextAvailableResult? firstAny;

    for (int offset = 1; offset <= 14; offset++) {
      final candidateDate = _selectedDate.add(Duration(days: offset));
      final matches = _classesForDate(candidateDate);
      if (matches.isEmpty) continue;

      for (final cls in matches) {
        firstAny ??= _NextAvailableResult(cls, candidateDate);
        if (!_myEnrolledIds.contains(cls.id) && !cls.isFull) {
          return _NextAvailableResult(cls, candidateDate);
        }
      }
    }
    return firstAny;
  }

  // ── Book Class Filtering Helpers ──────────────────────────────────────────

  List<String> get _difficultyOptions {
    final Set<String> levels = {'Low', 'Medium', 'High'};
    for (final c in _allClasses) {
      final d = c.difficulty.trim();
      if (d.isNotEmpty) levels.add(d);
    }
    return ['All levels', ...levels];
  }

  bool get _hasActiveBookFilters =>
      _searchQuery.trim().isNotEmpty ||
      _dayFilter != 'All days' ||
      _difficultyFilter != 'All levels';

  void _clearBookFilters() {
    _searchCtrl.clear();
    setState(() {
      _searchQuery = '';
      _dayFilter = 'All days';
      _difficultyFilter = 'All levels';
    });
  }

  List<GymClass> get _filteredBookClasses {
    final q = _searchQuery.toLowerCase().trim();
    return _allClasses.where((cls) {
      final matchesSearch =
          q.isEmpty ||
          cls.className.toLowerCase().contains(q) ||
          cls.trainerName.toLowerCase().contains(q);
      final matchesDay =
          _dayFilter == 'All days' || cls.isScheduledForDay(_dayFilter);
      final matchesDiff =
          _difficultyFilter == 'All levels' ||
          cls.difficulty.toLowerCase() == _difficultyFilter.toLowerCase();
      return matchesSearch && matchesDay && matchesDiff;
    }).toList();
  }

  // ── My Classes Helpers ────────────────────────────────────────────────────

  List<GymClass> _sortedFilteredMyClasses(DateTime now) {
    final filtered = _myClasses.where((cls) {
      switch (_myClassesFilter) {
        case 'Today':
          return cls.isScheduledTodayFrom(now);
        case 'Upcoming':
          return cls.isUpcomingThisWeekFrom(now);
        case 'Past':
          return cls.isPastThisWeekFrom(now);
        default:
          return true;
      }
    }).toList();

    filtered.sort((a, b) {
      final aToday = a.isScheduledTodayFrom(now) ? 0 : 1;
      final bToday = b.isScheduledTodayFrom(now) ? 0 : 1;
      if (aToday != bToday) return aToday.compareTo(bToday);

      final aNext = a.nextOccurrenceFrom(now, includeToday: true);
      final bNext = b.nextOccurrenceFrom(now, includeToday: true);
      if (aNext != null && bNext != null) {
        return aNext.compareTo(bNext);
      }
      if (aNext != null) return -1;
      if (bNext != null) return 1;
      return 0;
    });

    return filtered;
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final bool globalActive = GlobalTextScaleScope.isActive(context);
    final phoneScale = MediaQuery.textScalerOf(context).scale(1.0);
    final effectiveScale = globalActive
        ? phoneScale
        : phoneScale * _textScaleChoice;

    return MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(effectiveScale)),
      child: Scaffold(
        backgroundColor: ClassesTheme.warmIvory,
        drawer: const NutraMemberDrawer(currentRoute: 'Classes'),
        bottomNavigationBar: const MemberBottomNav(activeIndex: -1),
        appBar: AppBar(
          backgroundColor: ClassesTheme.forestGreen,
          foregroundColor: Colors.white,
          elevation: 0,
          leading: Builder(
            builder: (ctx) => IconButton(
              icon: const Icon(Icons.menu_rounded, color: Colors.white),
              onPressed: () => Scaffold.of(ctx).openDrawer(),
              tooltip: 'Menu',
            ),
          ),
          title: const Text(
            'Classes',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 20,
            ),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh_rounded, color: Colors.white),
              onPressed: _isLoading ? null : () => _fetchAllData(),
              tooltip: 'Refresh',
            ),
          ],
        ),
        body: Column(
          children: [
            _buildSegmentedTabBar(),
            Expanded(
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: ClassesTheme.forestGreen,
                      ),
                    )
                  : _loadError != null && _allClasses.isEmpty
                  ? _buildLoadErrorState()
                  : IndexedStack(
                      index: _activeTab,
                      children: [
                        _buildScheduleTab(),
                        _buildMyClassesTab(),
                        _buildBookClassTab(),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSegmentedTabBar() {
    return Container(
      color: ClassesTheme.warmIvory,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: ClassesTheme.tabTrackBg,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: List.generate(_tabTitles.length, (i) {
            final selected = _activeTab == i;
            return Expanded(
              child: GestureDetector(
                onTap: () => _switchTab(i),
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  constraints: const BoxConstraints(minHeight: 40),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? ClassesTheme.forestGreen
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _tabTitles[i],
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w600,
                        color: selected
                            ? Colors.white
                            : ClassesTheme.darkGreenText,
                      ),
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  Widget _buildLoadErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: ClassesTheme.warmWhite,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: ClassesTheme.cardBorder),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                size: 42,
                color: ClassesTheme.coralText,
              ),
              const SizedBox(height: 12),
              Text(
                _loadError ?? 'Could not load classes.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: ClassesTheme.darkGreenText,
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 46,
                child: ElevatedButton.icon(
                  onPressed: () => _fetchAllData(),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text(
                    'Retry',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ClassesTheme.forestGreen,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Tab 0: Schedule ───────────────────────────────────────────────────────

  Widget _buildScheduleTab() {
    final monday = _selectedDate.subtract(
      Duration(days: _selectedDate.weekday - 1),
    );
    final dayClasses = _classesForDate(_selectedDate);
    final nextAvail = _findNextAvailableClass();
    final weekdayName = DateFormat('EEEE').format(_selectedDate);
    final monthYearLabel = DateFormat('MMMM yyyy').format(_selectedDate);

    return RefreshIndicator(
      onRefresh: () => _fetchAllData(),
      color: ClassesTheme.forestGreen,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 48),
        children: [
          // Week calendar card
          Container(
            padding: const EdgeInsets.fromLTRB(10, 12, 10, 14),
            decoration: BoxDecoration(
              color: ClassesTheme.warmWhite,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: ClassesTheme.cardBorder),
            ),
            child: Column(
              children: [
                // Month & Year + Prev/Next week arrows
                Row(
                  children: [
                    IconButton(
                      onPressed: () => _shiftWeek(-1),
                      icon: const Icon(
                        Icons.chevron_left_rounded,
                        color: ClassesTheme.darkGreenText,
                      ),
                      tooltip: 'Previous week',
                    ),
                    Expanded(
                      child: Text(
                        monthYearLabel,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: ClassesTheme.darkGreenText,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => _shiftWeek(1),
                      icon: const Icon(
                        Icons.chevron_right_rounded,
                        color: ClassesTheme.darkGreenText,
                      ),
                      tooltip: 'Next week',
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // Monday .. Sunday 7-day strip
                Row(
                  children: List.generate(7, (i) {
                    final date = monday.add(Duration(days: i));
                    final isSelected =
                        date.year == _selectedDate.year &&
                        date.month == _selectedDate.month &&
                        date.day == _selectedDate.day;
                    final hasClasses = _classesForDate(date).isNotEmpty;

                    return Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _selectedDate = date),
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? ClassesTheme.forestGreen
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  DateFormat('EEE').format(date),
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: isSelected
                                        ? Colors.white.withValues(alpha: 0.9)
                                        : ClassesTheme.mutedText,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '${date.day}',
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: isSelected
                                        ? Colors.white
                                        : ClassesTheme.darkGreenText,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 5),
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: hasClasses
                                      ? (isSelected
                                            ? Colors.white
                                            : ClassesTheme.limeAccent)
                                      : Colors.transparent,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          if (dayClasses.isEmpty)
            _emptyDayCard(weekdayName)
          else
            ...dayClasses.map((cls) => _scheduleClassCard(cls)),

          if (nextAvail != null) ...[
            const SizedBox(height: 14),
            _nextAvailableCard(nextAvail),
          ],
        ],
      ),
    );
  }

  Widget _emptyDayCard(String weekdayName) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      decoration: BoxDecoration(
        color: ClassesTheme.warmWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: ClassesTheme.cardBorder),
      ),
      child: Column(
        children: [
          const EmptyScheduleCalendarIllustration(size: 64),
          const SizedBox(height: 14),
          Text(
            'No classes on $weekdayName',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: ClassesTheme.darkGreenText,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 46,
            child: ElevatedButton(
              onPressed: _openBookAllDays,
              style: ElevatedButton.styleFrom(
                backgroundColor: ClassesTheme.forestGreen,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 24),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text(
                'Browse all days',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _scheduleClassCard(GymClass cls) {
    final isBooked = _myEnrolledIds.contains(cls.id);
    final isBooking = _bookingIds.contains(cls.id);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: ClassesTheme.warmWhite,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: () => ClassDetailsSheet.show(
            context,
            gymClass: cls,
            referenceNow: _selectedDate,
            isBooked: isBooked,
            isBooking: isBooking,
            onBook: () => _handleBookClass(cls),
          ),
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: ClassesTheme.cardBorder),
            ),
            child: Row(
              children: [
                ClassThumbnail(gymClass: cls, size: 64, radius: 12),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        cls.className,
                        softWrap: true,
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                          color: ClassesTheme.darkGreenText,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'With ${cls.trainerName}',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          color: ClassesTheme.mutedText,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            cls.startTime,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: ClassesTheme.forestGreen,
                            ),
                          ),
                          if (isBooked)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: ClassesTheme.mintSelectedFill,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.check_circle_rounded,
                                    size: 13,
                                    color: ClassesTheme.forestGreen,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'Booked',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: ClassesTheme.forestGreen,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: ClassesTheme.forestGreen,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _nextAvailableCard(_NextAvailableResult next) {
    final isBooked = _myEnrolledIds.contains(next.gymClass.id);
    final isBooking = _bookingIds.contains(next.gymClass.id);
    final dateStr = DateFormat('EEE, d MMM').format(next.date);

    return Material(
      color: ClassesTheme.warmWhite,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: () => ClassDetailsSheet.show(
          context,
          gymClass: next.gymClass,
          referenceNow: _now(),
          isBooked: isBooked,
          isBooking: isBooking,
          onBook: () => _handleBookClass(next.gymClass),
        ),
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: ClassesTheme.cardBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Next available',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: ClassesTheme.darkGreenText,
                ),
              ),
              const SizedBox(height: 10),
              IntrinsicHeight(
                child: Row(
                  children: [
                    Container(
                      width: 4,
                      decoration: BoxDecoration(
                        color: ClassesTheme.limeAccent,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(width: 10),
                    ClassThumbnail(
                      gymClass: next.gymClass,
                      size: 56,
                      radius: 10,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            next.gymClass.className,
                            softWrap: true,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: ClassesTheme.darkGreenText,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '$dateStr · ${next.gymClass.startTime}',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: ClassesTheme.mutedText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: ClassesTheme.forestGreen,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Tab 1: My Classes ─────────────────────────────────────────────────────

  Widget _buildMyClassesTab() {
    final now = _now();
    final int enrolledCount = _myClasses.length;
    final int todayCount = _myClasses
        .where((c) => c.isScheduledTodayFrom(now))
        .length;
    final int upcomingCount = _myClasses
        .where((c) => c.isUpcomingThisWeekFrom(now))
        .length;
    final List<GymClass> list = _sortedFilteredMyClasses(now);

    return RefreshIndicator(
      onRefresh: () => _fetchAllData(),
      color: ClassesTheme.forestGreen,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 48),
        children: [
          // 3 compact count cards
          Row(
            children: [
              _summaryCountCard(
                count: enrolledCount,
                label: 'Enrolled',
                bg: const Color(BrandHex.tintLeaf),
                border: const Color(BrandHex.tintStrong),
                countColor: ClassesTheme.forestGreen,
              ),
              const SizedBox(width: 10),
              _summaryCountCard(
                count: todayCount,
                label: 'Today',
                bg: const Color(BrandHex.tint9),
                border: const Color(BrandHex.tint2),
                countColor: ClassesTheme.forestGreen,
              ),
              const SizedBox(width: 10),
              _summaryCountCard(
                count: upcomingCount,
                label: 'Upcoming',
                bg: const Color(0xFFFEF4DC),
                border: const Color(0xFFF6DCA0),
                countColor: ClassesTheme.darkGreenText,
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Show dropdown filter
          Row(
            children: [
              const Text(
                'Show',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: ClassesTheme.darkGreenText,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: ClinicClassDropdown(
                  semanticLabel: 'Show',
                  value: _myClassesFilter,
                  options: _myClassesFilterOptions,
                  onChanged: (val) => setState(() => _myClassesFilter = val),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          if (_myClasses.isEmpty)
            _emptyMyClassesCard()
          else if (list.isEmpty)
            _emptyFilteredMyClassesCard()
          else ...[
            if (_myClassesFilter != 'Past') ...[
              const Text(
                'Next class',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: ClassesTheme.darkGreenText,
                ),
              ),
              const SizedBox(height: 10),
            ],
            ...list.map((cls) => _myClassCard(cls, now)),
          ],
        ],
      ),
    );
  }

  Widget _summaryCountCard({
    required int count,
    required String label,
    required Color bg,
    required Color border,
    required Color countColor,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border),
        ),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: countColor,
                  height: 1.05,
                ),
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: ClassesTheme.darkGreenText,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _myClassCard(GymClass cls, DateTime now) {
    final dateLabel = cls.formatDateLabelFrom(now);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: ClassesTheme.warmWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: ClassesTheme.cardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 5, color: ClassesTheme.limeAccent),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClassThumbnail(gymClass: cls, size: 78, radius: 12),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                cls.className,
                                softWrap: true,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: ClassesTheme.darkGreenText,
                                  height: 1.2,
                                ),
                              ),
                              const SizedBox(height: 5),
                              const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.check_circle_rounded,
                                    size: 16,
                                    color: ClassesTheme.limeAccent,
                                  ),
                                  SizedBox(width: 5),
                                  Text(
                                    'Booked',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: ClassesTheme.forestGreen,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              Text(
                                '$dateLabel · ${cls.startTime}',
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: ClassesTheme.darkGreenText,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'With ${cls.trainerName}',
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                  color: ClassesTheme.mutedText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: OutlinedButton(
                        onPressed: () => ClassDetailsSheet.show(
                          context,
                          gymClass: cls,
                          referenceNow: now,
                          isBooked: true,
                          isBooking: false,
                        ),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: ClassesTheme.warmWhite,
                          foregroundColor: ClassesTheme.darkGreenText,
                          side: const BorderSide(
                            color: ClassesTheme.sageBorder,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text(
                          'View details',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyMyClassesCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 30),
      decoration: BoxDecoration(
        color: ClassesTheme.warmWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: ClassesTheme.cardBorder),
      ),
      child: Column(
        children: [
          const EmptyScheduleCalendarIllustration(size: 62),
          const SizedBox(height: 14),
          const Text(
            'No booked classes yet',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: ClassesTheme.darkGreenText,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Explore available classes and reserve your spot.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.5, color: ClassesTheme.mutedText),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 46,
            child: ElevatedButton(
              onPressed: () => _switchTab(2),
              style: ElevatedButton.styleFrom(
                backgroundColor: ClassesTheme.forestGreen,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 24),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text(
                'Find a class',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyFilteredMyClassesCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      decoration: BoxDecoration(
        color: ClassesTheme.warmWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: ClassesTheme.cardBorder),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.event_busy_rounded,
            size: 42,
            color: ClassesTheme.mutedText,
          ),
          const SizedBox(height: 12),
          Text(
            'No classes for $_myClassesFilter',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w800,
              color: ClassesTheme.darkGreenText,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 44,
            child: OutlinedButton(
              onPressed: () => setState(() => _myClassesFilter = 'All classes'),
              style: OutlinedButton.styleFrom(
                foregroundColor: ClassesTheme.darkGreenText,
                side: const BorderSide(color: ClassesTheme.sageBorder),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Show all classes',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Tab 2: Book Class ─────────────────────────────────────────────────────

  Widget _buildBookClassTab() {
    final now = _now();
    final filtered = _filteredBookClasses;
    final countLabel =
        '${filtered.length} ${filtered.length == 1 ? 'class' : 'classes'} available';

    return RefreshIndicator(
      onRefresh: () => _fetchAllData(),
      color: ClassesTheme.forestGreen,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 48),
        children: [
          // Search input
          TextField(
            controller: _searchCtrl,
            onChanged: (v) => setState(() => _searchQuery = v),
            style: const TextStyle(
              fontSize: 15,
              color: ClassesTheme.darkGreenText,
              fontWeight: FontWeight.w500,
            ),
            decoration: InputDecoration(
              hintText: 'Search classes or trainers',
              hintStyle: const TextStyle(
                color: ClassesTheme.mutedText,
                fontSize: 14.5,
              ),
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: ClassesTheme.mutedText,
                size: 21,
              ),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _searchQuery = '');
                      },
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 19,
                        color: ClassesTheme.mutedText,
                      ),
                      tooltip: 'Clear search',
                    )
                  : null,
              filled: true,
              fillColor: ClassesTheme.warmWhite,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: ClassesTheme.sageBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: ClassesTheme.sageBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(
                  color: ClassesTheme.forestGreen,
                  width: 1.8,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Day & Difficulty dropdowns side by side
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Day',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: ClassesTheme.darkGreenText,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ClinicClassDropdown(
                      semanticLabel: 'Day',
                      value: _dayFilter,
                      options: _dayFilterOptions,
                      onChanged: (v) => setState(() => _dayFilter = v),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Difficulty',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: ClassesTheme.darkGreenText,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ClinicClassDropdown(
                      semanticLabel: 'Difficulty',
                      value: _difficultyFilter,
                      options: _difficultyOptions,
                      onChanged: (v) => setState(() => _difficultyFilter = v),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Live result count + Clear filters
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                countLabel,
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: ClassesTheme.darkGreenText,
                ),
              ),
              if (_hasActiveBookFilters)
                InkWell(
                  onTap: _clearBookFilters,
                  borderRadius: BorderRadius.circular(8),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    child: Text(
                      'Clear filters',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: ClassesTheme.forestGreen,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ),
            ],
          ),

          if (_bookingError != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: ClassesTheme.coralBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFCA5A5)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    color: ClassesTheme.coralText,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _bookingError!,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: ClassesTheme.coralText,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => setState(() => _bookingError = null),
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: ClassesTheme.coralText,
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 12),

          if (filtered.isEmpty)
            _emptyBookResultsCard()
          else
            ...filtered.map((cls) => _bookClassCard(cls, now)),
        ],
      ),
    );
  }

  Widget _bookClassCard(GymClass cls, DateTime now) {
    final isBooked = _myEnrolledIds.contains(cls.id);
    final isBooking = _bookingIds.contains(cls.id);
    final isFull = cls.isFull;
    final dateLabel = cls.formatDateLabelFrom(now);
    final stripeColor = ClassesTheme.difficultyStripe(
      cls.difficulty,
      isBooked: isBooked,
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: ClassesTheme.warmWhite,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: () => ClassDetailsSheet.show(
            context,
            gymClass: cls,
            referenceNow: now,
            isBooked: isBooked,
            isBooking: isBooking,
            onBook: () => _handleBookClass(cls),
          ),
          borderRadius: BorderRadius.circular(18),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: ClassesTheme.cardBorder),
            ),
            clipBehavior: Clip.antiAlias,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(width: 5, color: stripeColor),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClassThumbnail(gymClass: cls, size: 78, radius: 12),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  cls.className,
                                  softWrap: true,
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: ClassesTheme.darkGreenText,
                                    height: 1.2,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'With ${cls.trainerName}',
                                  softWrap: true,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w500,
                                    color: ClassesTheme.mutedText,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '$dateLabel · ${cls.startTime}',
                                  softWrap: true,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: ClassesTheme.darkGreenText,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  alignment: WrapAlignment.spaceBetween,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: ClassesTheme.difficultyBg(
                                          cls.difficulty,
                                        ),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        cls.difficulty,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: ClassesTheme.difficultyText(
                                            cls.difficulty,
                                          ),
                                        ),
                                      ),
                                    ),
                                    GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () {},
                                      child: _bookActionButton(
                                        cls: cls,
                                        isBooked: isBooked,
                                        isBooking: isBooking,
                                        isFull: isFull,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _bookActionButton({
    required GymClass cls,
    required bool isBooked,
    required bool isBooking,
    required bool isFull,
  }) {
    if (isBooked) {
      return Container(
        constraints: const BoxConstraints(minHeight: 38),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: ClassesTheme.mintSelectedFill,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: ClassesTheme.forestGreen),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.check_rounded,
              size: 16,
              color: ClassesTheme.forestGreen,
            ),
            SizedBox(width: 4),
            Text(
              'Booked',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: ClassesTheme.forestGreen,
              ),
            ),
          ],
        ),
      );
    }

    return SizedBox(
      height: 38,
      child: ElevatedButton(
        onPressed: (isFull || isBooking) ? null : () => _handleBookClass(cls),
        style: ElevatedButton.styleFrom(
          backgroundColor: ClassesTheme.forestGreen,
          foregroundColor: Colors.white,
          disabledBackgroundColor: isBooking
              ? ClassesTheme.forestGreen.withValues(alpha: 0.7)
              : const Color(0xFFE2E8E2),
          disabledForegroundColor: isBooking
              ? Colors.white
              : ClassesTheme.mutedText,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(11),
          ),
        ),
        child: Text(
          isBooking ? 'Booking...' : (isFull ? 'Class Full' : 'Book class'),
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  Widget _emptyBookResultsCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 30),
      decoration: BoxDecoration(
        color: ClassesTheme.warmWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: ClassesTheme.cardBorder),
      ),
      child: Column(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: const BoxDecoration(
              color: ClassesTheme.paleSage,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.search_off_rounded,
              size: 28,
              color: ClassesTheme.forestGreen,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'No matching classes',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: ClassesTheme.darkGreenText,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Try adjusting your search or clearing the active filters.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.5, color: ClassesTheme.mutedText),
          ),
          if (_hasActiveBookFilters) ...[
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: _clearBookFilters,
              style: OutlinedButton.styleFrom(
                foregroundColor: ClassesTheme.darkGreenText,
                side: const BorderSide(color: ClassesTheme.sageBorder),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Clear filters',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _NextAvailableResult {
  final GymClass gymClass;
  final DateTime date;
  const _NextAvailableResult(this.gymClass, this.date);
}
