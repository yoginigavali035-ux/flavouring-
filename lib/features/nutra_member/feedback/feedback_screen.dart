import 'package:nutraite/core/brand/brand.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';
import '../member_navigation.dart';
import 'models/feedback_model.dart';
import 'tabs/feedback_history_tab.dart';
import 'tabs/submit_feedback_tab.dart';

class FeedbackScreen extends StatefulWidget {
  final int initialTab;
  final List<String>? categories;
  final FeedbackSubmitter? onSubmitFeedback;
  final FeedbackTrainersFetcher? onFetchTrainers;
  final FeedbackHistoryFetcher? onFetchHistory;

  const FeedbackScreen({
    super.key,
    this.initialTab = 0,
    this.categories,
    this.onSubmitFeedback,
    this.onFetchTrainers,
    this.onFetchHistory,
  });

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen>
    with SingleTickerProviderStateMixin {
  static const Color _forestGreen = Color(BrandHex.primary);
  static const Color _ivoryBg = Color(0xFFF7F7F2);
  static const Color _mutedInk = Color(0xFF5D6C63);
  static const Color _tabDivider = Color(BrandHex.tint6);

  late final TabController _tabCtrl;

  List<FeedbackModel> _historyList = const [];
  bool _isLoadingHistory = true;
  String? _historyError;

  @override
  void initState() {
    super.initState();
    final safeInitial = widget.initialTab.clamp(0, 1);
    _tabCtrl = TabController(
      length: 2,
      vsync: this,
      initialIndex: safeInitial,
    );
    _loadHistory();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    if (mounted) {
      setState(() {
        _isLoadingHistory = true;
        _historyError = null;
      });
    }

    try {
      final items =
          await (widget.onFetchHistory?.call() ?? _fetchHistoryFromApi());
      if (!mounted) return;
      setState(() {
        _historyList = items;
        _isLoadingHistory = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingHistory = false;
        _historyError = _extractHistoryError(e);
      });
    }
  }

  Future<List<FeedbackModel>> _fetchHistoryFromApi() async {
    final res = await ApiService.get(ApiConstants.nutraMemberFeedbackMy);
    final body = res.data;
    if (body is! Map) {
      throw const FormatException('Unexpected support history response.');
    }
    if (body['success'] == false) {
      throw Exception(
        body['message']?.toString() ?? 'Could not load support history.',
      );
    }
    final raw = body['data'];
    if (raw == null) return const [];
    if (raw is! List) {
      throw const FormatException('Unexpected support history list format.');
    }
    return raw
        .whereType<Map>()
        .map((e) => FeedbackModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  String _extractHistoryError(Object error) {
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
    return cleaned.isNotEmpty
        ? cleaned
        : 'Please check your connection and try again.';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _ivoryBg,
      drawer: const NutraMemberDrawer(currentRoute: 'Feedback'),
      appBar: AppBar(
        backgroundColor: _forestGreen,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        title: const Text(
          'Feedback & Complaints',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18.5,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(46),
          child: Container(
            color: Colors.white,
            child: TabBar(
              controller: _tabCtrl,
              indicatorSize: TabBarIndicatorSize.label,
              indicatorWeight: 2.5,
              indicatorColor: _forestGreen,
              dividerColor: _tabDivider,
              labelColor: _forestGreen,
              unselectedLabelColor: _mutedInk,
              labelPadding: const EdgeInsets.symmetric(horizontal: 10),
              labelStyle: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
              ),
              unselectedLabelStyle: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
              ),
              tabs: const [
                Tab(
                  height: 44,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('New submission'),
                  ),
                ),
                Tab(
                  height: 44,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('History'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabCtrl,
        children: [
          SubmitFeedbackTab(
            categories:
                widget.categories ?? SubmitFeedbackTab.defaultCategories,
            onSubmitFeedback: widget.onSubmitFeedback,
            onFetchTrainers: widget.onFetchTrainers,
            onSubmissionSuccess: (_) => _loadHistory(),
          ),
          FeedbackHistoryTab(
            items: _historyList,
            isLoading: _isLoadingHistory,
            errorDetail: _historyError,
            onRefresh: _loadHistory,
          ),
        ],
      ),
    );
  }
}
