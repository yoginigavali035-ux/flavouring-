import 'package:nutraite/core/brand/brand.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';
import '../member_navigation.dart';
import 'models/rewards_model.dart';
import 'widgets/daily_checkin_card.dart';

class RewardsBundle {
  final RewardsSummaryModel summary;
  final List<LeaderboardItemModel> leaderboard;
  final DailyCheckInStatusModel dailyStatus;

  const RewardsBundle({
    required this.summary,
    required this.leaderboard,
    required this.dailyStatus,
  });
}

typedef RewardsBundleFetcher = Future<RewardsBundle> Function();
typedef DailyWinsLogger = Future<String?> Function({
  required bool workoutCompleted,
  required bool dietCompleted,
});

class RewardsScreen extends StatefulWidget {
  final RewardsBundleFetcher? onFetchRewards;
  final DailyWinsLogger? onLogDailyWins;

  const RewardsScreen({
    super.key,
    this.onFetchRewards,
    this.onLogDailyWins,
  });

  @override
  State<RewardsScreen> createState() => _RewardsScreenState();
}

class _RewardsScreenState extends State<RewardsScreen> {
  static const Color _forestGreen = Color(BrandHex.primary);
  static const Color _ivoryBg = Color(0xFFF7F7F2);
  static const Color _cardBg = Colors.white;
  static const Color _milestoneCardBg = Color(BrandHex.tint5);
  static const Color _milestoneBorder = Color(BrandHex.tint7);
  static const Color _sageTint = Color(BrandHex.tint5);
  static const Color _borderColor = Color(BrandHex.tint7);
  static const Color _headingInk = Color(BrandHex.ink);
  static const Color _mutedInk = Color(0xFF5D6C63);
  static const Color _coinPillBg = Color(0xFFF6E9B9);
  static const Color _coinPillBorder = Color(0xFFE2CC7D);
  static const Color _coinText = Color(0xFF6B4E08);

  final NumberFormat _numFmt = NumberFormat('#,##0');

  RewardsSummaryModel _rewards = RewardsSummaryModel(
    points: 0,
    coins: 0,
    level: 1,
    streak: 0,
  );
  List<LeaderboardItemModel> _leaderboard = const [];
  DailyCheckInStatusModel _dailyStatus = DailyCheckInStatusModel(
    workoutCompleted: false,
    dietCompleted: false,
    alreadyLogged: false,
  );

  bool _unsavedWorkoutSelected = false;
  bool _unsavedDietSelected = false;

  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _fetchAll();
  }

  Future<void> _fetchAll({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _isLoading = true;
        _loadError = null;
      });
    }

    try {
      final bundle =
          await (widget.onFetchRewards?.call() ?? _fetchBundleFromApi());
      if (!mounted) return;
      setState(() {
        _rewards = bundle.summary;
        _leaderboard = bundle.leaderboard;
        _dailyStatus = bundle.dailyStatus;
        // Clear unsaved flags once server state confirms today's saved wins,
        // while keeping both boxes unchecked on a fresh day unless recorded.
        if (_dailyStatus.workoutCompleted) {
          _unsavedWorkoutSelected = false;
        } else if (!silent) {
          _unsavedWorkoutSelected = false;
        }
        if (_dailyStatus.dietCompleted) {
          _unsavedDietSelected = false;
        } else if (!silent) {
          _unsavedDietSelected = false;
        }
        _loadError = null;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = _extractErrorMessage(
          e,
          fallback: 'Couldn’t load rewards data. Please retry.',
        );
      });
    }
  }

  Future<RewardsBundle> _fetchBundleFromApi() async {
    Future<Response<dynamic>?> optionalGet(String endpoint) async {
      try {
        return await ApiService.get(endpoint);
      } catch (_) {
        return null;
      }
    }

    final results = await Future.wait<dynamic>([
      ApiService.get(ApiConstants.nutraMemberEngagement),
      optionalGet(ApiConstants.nutraMemberLeaderboard),
      optionalGet(ApiConstants.nutraMemberEngagementDailyStatus),
    ]);

    final summaryRes = results[0] as Response<dynamic>;
    final summaryBody = summaryRes.data;
    if (summaryBody is! Map || summaryBody['success'] == false) {
      throw Exception(
        (summaryBody is Map ? summaryBody['message'] : null)?.toString() ??
            'Failed to load rewards summary.',
      );
    }
    final summaryData = summaryBody['data'];
    if (summaryData is! Map) {
      throw const FormatException('Unexpected rewards summary format.');
    }
    final summary = RewardsSummaryModel.fromJson(
      Map<String, dynamic>.from(summaryData),
    );

    final lbRes = results[1] as Response<dynamic>?;
    final lbBody = lbRes?.data;
    final leaderboard = <LeaderboardItemModel>[];
    if (lbBody is Map && lbBody['data'] is List) {
      for (final item in lbBody['data'] as List) {
        if (item is Map) {
          leaderboard.add(
            LeaderboardItemModel.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }

    DailyCheckInStatusModel dailyStatus;
    final statusRes = results[2] as Response<dynamic>?;
    final statusBody = statusRes?.data;
    if (statusBody is Map && statusBody['data'] is Map) {
      dailyStatus = DailyCheckInStatusModel.fromJson(
        Map<String, dynamic>.from(statusBody['data'] as Map),
      );
    } else {
      dailyStatus = DailyCheckInStatusModel(
        workoutCompleted: summary.todayWorkoutCompleted ?? false,
        dietCompleted: summary.todayMealCompleted ?? false,
        alreadyLogged: (summary.todayWorkoutCompleted ?? false) &&
            (summary.todayMealCompleted ?? false),
      );
    }

    return RewardsBundle(
      summary: summary,
      leaderboard: leaderboard,
      dailyStatus: dailyStatus,
    );
  }

  Future<String?> _logDailyToApi({
    required bool workoutCompleted,
    required bool dietCompleted,
  }) async {
    final res = await ApiService.post(
      ApiConstants.nutraMemberEngagementLogDaily,
      data: {
        'workoutCompleted': workoutCompleted,
        'dietCompleted': dietCompleted,
      },
    );
    final body = res.data;
    if (body is Map && body['success'] == false) {
      throw Exception(
        body['message']?.toString() ?? 'Failed to submit log.',
      );
    }
    return body is Map ? body['message']?.toString() : null;
  }

  Future<void> _handleLogWins() async {
    if (_isSubmitting || _dailyStatus.alreadyLogged) return;

    final sendWorkout =
        !_dailyStatus.workoutCompleted && _unsavedWorkoutSelected;
    final sendDiet = !_dailyStatus.dietCompleted && _unsavedDietSelected;
    if (!sendWorkout && !sendDiet) return;

    setState(() => _isSubmitting = true);

    try {
      final message = await (widget.onLogDailyWins?.call(
            workoutCompleted: sendWorkout,
            dietCompleted: sendDiet,
          ) ??
          _logDailyToApi(
            workoutCompleted: sendWorkout,
            dietCompleted: sendDiet,
          ));

      if (!mounted) return;
      await _fetchAll(silent: true);
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _unsavedWorkoutSelected = false;
        _unsavedDietSelected = false;
      });

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              message != null && message.trim().isNotEmpty
                  ? message
                  : 'Today’s wins logged!',
            ),
            backgroundColor: _forestGreen,
            behavior: SnackBarBehavior.floating,
          ),
        );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      final errMsg = _extractErrorMessage(
        e,
        fallback: 'Failed to submit log. Please try again.',
      );
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(errMsg),
            backgroundColor: const Color(0xFFB42318),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  String _extractErrorMessage(Object error, {required String fallback}) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map && data['message'] != null) {
        return data['message'].toString().trim();
      }
      if (error.type == DioExceptionType.connectionError ||
          error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.sendTimeout) {
        return 'Please check your connection and try again.';
      }
    }
    final cleaned = error.toString().replaceFirst('Exception: ', '').trim();
    return cleaned.isNotEmpty ? cleaned : fallback;
  }

  int? get _resolvedRank {
    if (_rewards.rank != null && _rewards.rank! > 0) {
      return _rewards.rank;
    }
    for (var i = 0; i < _leaderboard.length; i++) {
      if (_leaderboard[i].isCurrentUser) {
        final r = _leaderboard[i].rank;
        return (r != null && r > 0) ? r : i + 1;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _ivoryBg,
      drawer: const NutraMemberDrawer(currentRoute: 'Rewards'),
      appBar: AppBar(
        backgroundColor: _forestGreen,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        title: const Text(
          'Rewards & Milestones',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18.5,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
          ),
        ),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: _forestGreen),
            )
          : RefreshIndicator(
              color: _forestGreen,
              backgroundColor: _cardBg,
              onRefresh: _fetchAll,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_loadError != null) ...[
                      _buildErrorBanner(_loadError!),
                      const SizedBox(height: 16),
                    ],
                    _buildMilestoneCard(),
                    const SizedBox(height: 12),
                    _buildStreakAndRankRow(),
                    const SizedBox(height: 14),
                    DailyCheckInCard(
                      status: _dailyStatus,
                      unsavedWorkoutSelected: _unsavedWorkoutSelected,
                      unsavedDietSelected: _unsavedDietSelected,
                      isLoading: false,
                      isSubmitting: _isSubmitting,
                      onToggleWorkout: () {
                        if (_dailyStatus.workoutCompleted || _isSubmitting) {
                          return;
                        }
                        setState(
                          () => _unsavedWorkoutSelected =
                              !_unsavedWorkoutSelected,
                        );
                      },
                      onToggleDiet: () {
                        if (_dailyStatus.dietCompleted || _isSubmitting) return;
                        setState(
                          () => _unsavedDietSelected = !_unsavedDietSelected,
                        );
                      },
                      onSubmit: _handleLogWins,
                    ),
                    const SizedBox(height: 16),
                    _buildConsistencyBanner(),
                    const SizedBox(height: 18),
                    _buildLeaderboardSection(),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE7CACA)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            color: Color(0xFFB42318),
            size: 22,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 13.5,
                color: _headingInk,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(
            onPressed: _fetchAll,
            style: TextButton.styleFrom(foregroundColor: _forestGreen),
            child: const Text(
              'Retry',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMilestoneCard() {
    final xpFormatted = _numFmt.format(_rewards.points);
    final nextTargetFormatted = _numFmt.format(_rewards.resolvedLevelTarget);
    final coinsFormatted = _numFmt.format(_rewards.coins);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _milestoneCardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _milestoneBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const _GoldTrophyGraphic(),
              const SizedBox(width: 12),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Level ${_rewards.level}',
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            color: _headingInk,
                            letterSpacing: -0.3,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(BrandHex.tint6),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            _rewards.tier,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _forestGreen,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _coinPillBg,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: _coinPillBorder),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 20,
                            height: 20,
                            decoration: const BoxDecoration(
                              color: Color(0xFFE0A422),
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: const Text(
                              '\$',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              '$coinsFormatted coins',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: _coinText,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      style: const TextStyle(
                        fontSize: 14,
                        color: _headingInk,
                      ),
                      children: [
                        TextSpan(
                          text: '$xpFormatted ',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        const TextSpan(
                          text: 'lifetime XP',
                          style: TextStyle(fontWeight: FontWeight.w500),
                        ),
                      ],
                    ),
                  ),
                ),
                Container(
                  width: 1,
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                  color: const Color(BrandHex.tintStrong),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Next level at',
                        style: TextStyle(
                          fontSize: 12,
                          color: _mutedInk,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Text(
                        '$nextTargetFormatted XP',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: _headingInk,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            height: 9,
            decoration: BoxDecoration(
              color: const Color(BrandHex.tint10),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFFB7C7B9)),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: LinearProgressIndicator(
                value: _rewards.levelProgress,
                backgroundColor: Colors.transparent,
                valueColor: const AlwaysStoppedAnimation<Color>(_forestGreen),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStreakAndRankRow() {
    final streakUnit = _rewards.streak == 1 ? 'day' : 'days';
    final rankLabel = _resolvedRank != null ? '#${_resolvedRank!}' : '—';

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _CompactStatCard(
              title: 'Active streak',
              value: '${_rewards.streak} $streakUnit',
              icon: Icons.local_fire_department_rounded,
              iconBg: const Color(0xFFFFF0DE),
              iconColor: const Color(0xFFF97316),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _CompactStatCard(
              title: 'Your rank',
              value: rankLabel,
              icon: Icons.leaderboard_rounded,
              iconBg: _sageTint,
              iconColor: const Color(0xFF1F7A4D),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConsistencyBanner() {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0E5A4C),
        borderRadius: BorderRadius.circular(20),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            right: 8,
            top: 0,
            bottom: 0,
            child: Center(
              child: Icon(
                Icons.bolt_rounded,
                size: 100,
                color: Colors.white.withValues(alpha: 0.10),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 48, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Consistency is Key!',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Logging your activity daily helps you maintain your streak and reach your fitness goals 2x faster. Keep the momentum going!',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.92),
                    fontSize: 13.5,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLeaderboardSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Row(
          children: [
            Icon(Icons.groups_rounded, color: _forestGreen, size: 22),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Top performers',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: _headingInk,
                  letterSpacing: -0.2,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: _cardBg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _borderColor),
          ),
          clipBehavior: Clip.antiAlias,
          child: _leaderboard.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20, vertical: 32),
                  child: Text(
                    'No rankings available yet.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: _mutedInk,
                    ),
                  ),
                )
              : Column(
                  children: List.generate(_leaderboard.length, (index) {
                    final item = _leaderboard[index];
                    final displayRank =
                        (item.rank != null && item.rank! > 0)
                            ? item.rank!
                            : index + 1;
                    final isFirst = index == 0 || displayRank == 1;
                    final highlightRow = isFirst || item.isCurrentUser;

                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: highlightRow
                            ? const Color(BrandHex.tint9)
                            : Colors.white,
                        border: index == _leaderboard.length - 1
                            ? null
                            : const Border(
                                bottom: BorderSide(color: Color(BrandHex.tint5)),
                              ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 30,
                            child: isFirst
                                ? const Icon(
                                    Icons.workspace_premium_rounded,
                                    color: Color(0xFFD99B16),
                                    size: 24,
                                  )
                                : Text(
                                    '$displayRank',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700,
                                      color: _mutedInk,
                                    ),
                                  ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: _headingInk,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${item.streak}-day streak · Level ${item.level}',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: _mutedInk,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            '${_numFmt.format(item.points)} XP',
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: _headingInk,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ),
        ),
      ],
    );
  }
}

class _CompactStatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;

  const _CompactStatCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(BrandHex.tint7)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: iconBg,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF5D6C63),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: Color(BrandHex.ink),
                    ),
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

class _GoldTrophyGraphic extends StatelessWidget {
  const _GoldTrophyGraphic();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFFE07D), Color(0xFFE09F1F)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFD08F14)),
      ),
      child: const Icon(
        Icons.emoji_events_rounded,
        color: Colors.white,
        size: 32,
      ),
    );
  }
}
