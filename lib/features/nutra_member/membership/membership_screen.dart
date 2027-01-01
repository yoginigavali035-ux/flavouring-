import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:nutraite/core/providers/text_scale_provider.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';
import '../member_bottom_nav.dart';
import '../member_navigation.dart';
import 'membership_theme.dart';
import 'models/nutra_membership_model.dart';
import 'tabs/attendance_tab.dart';
import 'tabs/billing_tab.dart';
import 'tabs/plans_tab.dart';

class MembershipScreen extends StatefulWidget {
  final int initialTab;
  final MembershipProfileFetcher? onFetchProfile;
  final MembershipPlansFetcher? onFetchPlans;
  final MembershipRenewalRequester? onRequestRenewal;
  final MembershipRenewalRequester? onRequestPlanSwitch;
  final MembershipPaymentSubmitter? onSubmitPayment;
  final MembershipAttendanceFetcher? onFetchAttendance;
  final Future<bool> Function()? onCheckPendingRenewal;
  final ReceiptPayloadFetcher? onFetchReceipt;
  final ClinicBrandingFetcher? onFetchBrandingSettings;
  final ReceiptAssetFetcher? onFetchAssetBytes;
  final ReceiptPdfRasterizer? onRasterizePdf;
  final ReceiptPdfDownloader? onDownloadPdf;
  final ReceiptPdfPrinter? onPrintPdf;
  final DateTime? currentDateOverride;

  const MembershipScreen({
    super.key,
    this.initialTab = 0,
    this.onFetchProfile,
    this.onFetchPlans,
    this.onRequestRenewal,
    this.onRequestPlanSwitch,
    this.onSubmitPayment,
    this.onFetchAttendance,
    this.onCheckPendingRenewal,
    this.onFetchReceipt,
    this.onFetchBrandingSettings,
    this.onFetchAssetBytes,
    this.onRasterizePdf,
    this.onDownloadPdf,
    this.onPrintPdf,
    this.currentDateOverride,
  });

  @override
  State<MembershipScreen> createState() => _MembershipScreenState();
}

class _MembershipScreenState extends State<MembershipScreen> {
  static const List<String> _tabLabels = ['Plans', 'Billing', 'Attendance'];

  late int _activeTab;
  bool _isLoading = true;
  String? _error;
  int _attendanceRefreshSignal = 0;
  String? _activeServerRequestStatus;
  double _textScale = 1.0;

  NutraMemberProfileModel _memberProfile = NutraMemberProfileModel.empty();
  List<MembershipPlanModel> _allPlans = [];
  late MembershipStatusResolution _resolvedStatus;

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab.clamp(0, _tabLabels.length - 1);
    _resolvedStatus = MembershipTheme.resolveStatus(
      _memberProfile,
      now: widget.currentDateOverride,
    );
    _loadSavedTextScale();
    _fetchData();
  }

  Future<void> _loadSavedTextScale() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final scale = prefs.getDouble('nutra_member_text_scale') ?? 1.0;
      if (mounted) {
        setState(() => _textScale = scale.clamp(0.85, 1.45));
      }
    } catch (_) {}
  }

  Map<String, dynamic>? _extractMap(dynamic raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    if (map['success'] == false) {
      throw Exception(map['message']?.toString() ?? 'Request failed');
    }
    if (map['data'] is Map) {
      return Map<String, dynamic>.from(map['data'] as Map);
    }
    return map;
  }

  List<dynamic> _extractList(dynamic raw) {
    if (raw is List) return raw;
    if (raw is Map) {
      final map = Map<String, dynamic>.from(raw);
      if (map['success'] == false) {
        throw Exception(map['message']?.toString() ?? 'Request failed');
      }
      final data = map['data'] ?? map['plans'];
      if (data is List) return data;
    }
    return [];
  }

  Future<void> _fetchData() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
      _attendanceRefreshSignal++;
    });

    try {
      final Future<Map<String, dynamic>?> profileFuture =
          widget.onFetchProfile != null
          ? widget.onFetchProfile!()
          : ApiService.get(
              ApiConstants.nutraMemberProfile,
            ).then((res) => _extractMap(res.data));

      final Future<List<dynamic>> plansFuture = widget.onFetchPlans != null
          ? widget.onFetchPlans!()
          : ApiService.get(ApiConstants.nutraMemberMembershipPlans)
                .then((res) => _extractList(res.data))
                .catchError((_) => <dynamic>[]);

      final results = await Future.wait<dynamic>([profileFuture, plansFuture]);
      if (!mounted) return;

      final profileRaw = results[0] as Map<String, dynamic>?;
      final plansRaw = results[1] as List<dynamic>;

      final profile = profileRaw != null
          ? NutraMemberProfileModel.fromJson(profileRaw)
          : NutraMemberProfileModel.empty();

      final plans = plansRaw
          .whereType<Map>()
          .map(
            (e) => MembershipPlanModel.fromJson(Map<String, dynamic>.from(e)),
          )
          .toList();

      setState(() {
        _memberProfile = profile;
        _allPlans = plans;
        _resolvedStatus = MembershipTheme.resolveStatus(
          profile,
          now: widget.currentDateOverride,
        );
        _error = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Failed to load membership details.');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Refreshes membership profile and pending-renewal status ONLY (never
  /// submits a renewal/switch request). Returns true if still pending, false if cleared.
  Future<bool> _refreshMembershipAndPendingStatus() async {
    final Map<String, dynamic>? profileRaw = widget.onFetchProfile != null
        ? await widget.onFetchProfile!()
        : await ApiService.get(
            ApiConstants.nutraMemberProfile,
          ).then((res) => _extractMap(res.data));

    final profile = profileRaw != null
        ? NutraMemberProfileModel.fromJson(profileRaw)
        : NutraMemberProfileModel.empty();

    bool stillPending = profile.hasPendingRenewal;

    if (widget.onCheckPendingRenewal != null) {
      stillPending =
          await widget.onCheckPendingRenewal!() || profile.hasPendingRenewal;
    } else if (!stillPending && widget.onFetchProfile == null) {
      // Check member renewal pending/history endpoints safely when available.
      try {
        final histRes = await ApiService.get(ApiConstants.nutraRenewalHistory);
        final list = _extractList(histRes.data);
        final myId = profile.id;
        stillPending = list.any((e) {
          if (e is! Map) return false;
          final st = e['status']?.toString().trim().toLowerCase() ?? '';
          if (st != 'pending') return false;
          final itemMember =
              e['memberId']?.toString() ??
              (e['member'] is Map ? e['member']['_id']?.toString() ?? '' : '');
          return myId.isEmpty || itemMember.isEmpty || itemMember == myId;
        });
      } catch (_) {}
    }

    if (mounted) {
      setState(() {
        _memberProfile = profile;
        _resolvedStatus = MembershipTheme.resolveStatus(
          profile,
          now: widget.currentDateOverride,
        );
        _activeServerRequestStatus = stillPending
            ? (profile.pendingRenewalStatus ?? 'Pending')
            : null;
        _error = null;
      });
    }

    return stillPending;
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final parentMq = MediaQuery.of(context);
    final effectiveTextScale =
        GlobalTextScaleScope.isActive(context) || _textScale == 1.0
        ? parentMq.textScaler
        : TextScaler.linear(_textScale);

    return MediaQuery(
      data: parentMq.copyWith(textScaler: effectiveTextScale),
      child: Scaffold(
        backgroundColor: MembershipTheme.warmIvory,
        drawer: const NutraMemberDrawer(currentRoute: 'Membership'),
        bottomNavigationBar: const MemberBottomNav(activeIndex: -1),
        appBar: AppBar(
          backgroundColor: MembershipTheme.forestGreen,
          foregroundColor: Colors.white,
          elevation: 0,
          leading: Builder(
            builder: (ctx) => IconButton(
              tooltip: 'Menu',
              icon: const Icon(Icons.menu_rounded, color: Colors.white),
              onPressed: () => Scaffold.of(ctx).openDrawer(),
            ),
          ),
          titleSpacing: 4,
          title: const Row(
            children: [
              Icon(
                Icons.card_membership_outlined,
                color: Colors.white,
                size: 21,
              ),
              SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Membership',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 19,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Refresh',
              icon: const Icon(Icons.refresh_rounded, color: Colors.white),
              onPressed: _fetchData,
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(46),
            child: _buildHeaderTabs(),
          ),
        ),
        body: IndexedStack(
          index: _activeTab,
          children: [
            _buildProfileAwareBody(
              child: PlansTab(
                member: _memberProfile,
                allPlans: _allPlans,
                statusResolution: _resolvedStatus,
                onRefresh: _fetchData,
                onRequestRenewal: widget.onRequestRenewal,
                onRequestPlanSwitch: widget.onRequestPlanSwitch,
                onRetryPendingCheck: _refreshMembershipAndPendingStatus,
                activeServerStatus: _activeServerRequestStatus,
                onRequestStatusChanged: (st) =>
                    setState(() => _activeServerRequestStatus = st),
              ),
            ),
            _buildProfileAwareBody(
              child: BillingTab(
                member: _memberProfile,
                onRefresh: _fetchData,
                onSubmitPayment: widget.onSubmitPayment,
                onFetchReceipt: widget.onFetchReceipt,
                onFetchBrandingSettings: widget.onFetchBrandingSettings,
                onFetchAssetBytes: widget.onFetchAssetBytes,
                onRasterizePdf: widget.onRasterizePdf,
                onDownloadPdf: widget.onDownloadPdf,
                onPrintPdf: widget.onPrintPdf,
              ),
            ),
            AttendanceTab(
              refreshSignal: _attendanceRefreshSignal,
              onFetchAttendance: widget.onFetchAttendance,
              currentDateOverride: widget.currentDateOverride,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderTabs() {
    return Container(
      color: MembershipTheme.forestGreen,
      child: Row(
        children: List.generate(_tabLabels.length, (i) {
          final selected = _activeTab == i;
          return Expanded(
            child: InkWell(
              onTap: () => setState(() => _activeTab = i),
              child: Container(
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: selected
                          ? MembershipTheme.limeAccent
                          : Colors.transparent,
                      width: 3,
                    ),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _tabLabels[i],
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: selected
                            ? FontWeight.w800
                            : FontWeight.w500,
                        color: selected ? Colors.white : Colors.white70,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildProfileAwareBody({required Widget child}) {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: MembershipTheme.forestGreen),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: MembershipTheme.warmWhite,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: MembershipTheme.errorBorder),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.cloud_off_rounded,
                  size: 40,
                  color: MembershipTheme.errorText,
                ),
                const SizedBox(height: 10),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: MembershipTheme.darkGreenText,
                  ),
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: _fetchData,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: MembershipTheme.forestGreen,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text(
                    'Retry',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return child;
  }
}
