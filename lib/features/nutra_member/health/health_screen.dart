import 'package:dio/dio.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/providers/text_scale_provider.dart';
import '../../../core/services/api_service.dart';
import 'health_theme.dart';
import 'models/body_composition_model.dart';
import 'models/health_model.dart';
import 'widgets/body_composition_section.dart';

class HealthScreen extends StatefulWidget {
  final HealthDataFetcher? onFetchHealth;
  final HealthMetricsSaver? onSaveMetrics;
  final BodyCompositionFetcher? onFetchBodyComposition;
  final BodyCompositionSaver? onSaveBodyComposition;
  final BodyCompositionReportsFetcher? onFetchBodyCompositionReports;
  final BodyCompositionReportOpener? onOpenReport;

  const HealthScreen({
    super.key,
    this.onFetchHealth,
    this.onSaveMetrics,
    this.onFetchBodyComposition,
    this.onSaveBodyComposition,
    this.onFetchBodyCompositionReports,
    this.onOpenReport,
  });

  @override
  State<HealthScreen> createState() => _HealthScreenState();
}

class _HealthScreenState extends State<HealthScreen> {
  bool _isLoading = true;
  String? _loadError;
  HealthDataModel _healthData = HealthDataModel.empty();
  double _textScale = 1.0;

  List<BodyCompositionEntry> _compEntries = const [];
  List<BodyCompositionReportItem> _compReports = const [];
  bool _isLoadingComp = true;
  bool _isLoadingReports = true;
  String? _compError;
  String? _reportsError;

  @override
  void initState() {
    super.initState();
    _loadSavedTextScale();
    _fetchAll();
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

  Future<void> _fetchAll({bool showSpinner = true}) async {
    await Future.wait([
      _fetchHealthData(showSpinner: showSpinner),
      _fetchBodyComposition(showSpinner: showSpinner),
      _fetchBodyCompositionReports(showSpinner: showSpinner),
    ]);
  }

  Future<void> _fetchBodyComposition({bool showSpinner = false}) async {
    if (showSpinner && mounted) {
      setState(() {
        _isLoadingComp = true;
        _compError = null;
      });
    }
    try {
      List<dynamic> rawList = const [];
      if (widget.onFetchBodyComposition != null) {
        rawList = await widget.onFetchBodyComposition!();
      } else if (widget.onFetchHealth == null) {
        final res = await ApiService.get(
          ApiConstants.nutraMemberBodyComposition,
        );
        if (res.data is Map && res.data['success'] == false) {
          throw Exception(res.data['message']?.toString() ?? 'Failed to load');
        }
        final data = res.data is Map ? res.data['data'] : res.data;
        if (data is List) rawList = data;
      }

      final parsed = rawList
          .whereType<Map>()
          .map(
            (e) => BodyCompositionEntry.fromJson(Map<String, dynamic>.from(e)),
          )
          .toList();
      if (mounted) {
        setState(() {
          _compEntries = parsed;
          _compError = null;
          _isLoadingComp = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoadingComp = false;
          _compError = 'Unable to load body composition logs.';
        });
      }
    }
  }

  Future<void> _fetchBodyCompositionReports({bool showSpinner = false}) async {
    if (showSpinner && mounted) {
      setState(() {
        _isLoadingReports = true;
        _reportsError = null;
      });
    }
    try {
      List<dynamic> rawList = const [];
      if (widget.onFetchBodyCompositionReports != null) {
        rawList = await widget.onFetchBodyCompositionReports!();
      } else if (widget.onFetchHealth == null) {
        final res = await ApiService.get(
          ApiConstants.nutraMemberBodyCompositionReports,
        );
        if (res.statusCode == 204 || res.data == null || res.data == '') {
          rawList = const [];
        } else if (res.data is Map) {
          if (res.data['success'] == false) {
            throw Exception(
              res.data['message']?.toString() ?? 'Failed to load reports',
            );
          }
          if (res.data['data'] is List) {
            rawList = res.data['data'] as List;
          }
        } else if (res.data is List) {
          rawList = res.data as List;
        }
      }

      final parsed = rawList
          .whereType<Map>()
          .map(
            (e) => BodyCompositionReportItem.fromJson(
              Map<String, dynamic>.from(e),
            ),
          )
          .toList();
      if (mounted) {
        setState(() {
          _compReports = parsed;
          _reportsError = null;
          _isLoadingReports = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoadingReports = false;
          _reportsError = 'Unable to load uploaded reports.';
        });
      }
    }
  }

  Future<void> _openReport(BodyCompositionReportItem report) async {
    final resolved = report.pdfUrl.trim();
    if (resolved.isEmpty) return;

    if (widget.onOpenReport != null) {
      await widget.onOpenReport!(resolved);
      return;
    }

    try {
      final uri = Uri.parse(resolved);
      bool launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        launched = await launchUrl(uri, mode: LaunchMode.platformDefault);
      }
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: HealthTheme.errorText,
            content: Text('Unable to open report.'),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: HealthTheme.errorText,
            content: Text('Unable to open report.'),
          ),
        );
      }
    }
  }

  Map<String, dynamic>? _extractMap(dynamic raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    if (map['success'] == false) {
      throw Exception(map['message']?.toString() ?? 'Failed to load data');
    }
    if (map['data'] is Map) {
      return Map<String, dynamic>.from(map['data'] as Map);
    }
    return map;
  }

  Future<HealthDataModel?> _fetchHealthData({bool showSpinner = true}) async {
    if (showSpinner && mounted) {
      setState(() {
        _isLoading = true;
        _loadError = null;
      });
    }
    try {
      Map<String, dynamic>? body;
      if (widget.onFetchHealth != null) {
        final res = await widget.onFetchHealth!();
        body = _extractMap(res);
      } else {
        final res = await ApiService.get(ApiConstants.nutraMemberHealth);
        body = _extractMap(res.data);
      }

      final parsed = body != null
          ? HealthDataModel.fromJson(body)
          : HealthDataModel.empty();

      if (mounted) {
        setState(() {
          _healthData = parsed;
          _loadError = null;
          _isLoading = false;
        });
      }
      return parsed;
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          if (_healthData.weight == null &&
              _healthData.bmi == null &&
              _healthData.weightHistory.isEmpty) {
            _loadError = 'Failed to load health measurements.';
          } else {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                const SnackBar(
                  behavior: SnackBarBehavior.floating,
                  backgroundColor: HealthTheme.errorText,
                  content: Text('Failed to refresh health metrics.'),
                ),
              );
          }
        });
      }
      return null;
    }
  }

  Future<void> _openCalculator() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => BmiBmrCalculatorScreen(
          initialData: _healthData,
          onSaveMetrics: widget.onSaveMetrics,
          onSavedRefresh: () => _fetchHealthData(showSpinner: false),
        ),
      ),
    );
  }

  Future<void> _openWeightHistory() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => WeightHistoryScreen(
          initialData: _healthData,
          onRefreshData: () => _fetchHealthData(showSpinner: false),
          onSaveMetrics: widget.onSaveMetrics,
        ),
      ),
    );
  }

  void _openBmiGuide(String? currentCategory) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => BmiGuideScreen(currentCategory: currentCategory),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final double? latestWeight =
        _healthData.weight ??
        (_healthData.weightHistory.isNotEmpty
            ? _healthData.weightHistory.last.weight
            : null);

    final computedFallback = HealthCalculator.compute(
      weightKg: latestWeight,
      ageYears: _healthData.age,
      heightCm: _healthData.height,
      gender: _healthData.gender,
    );

    final double? dispBmi = _healthData.bmi ?? computedFallback?.bmi;
    final int? dispBmr = _healthData.bmr ?? computedFallback?.bmr;
    final String? dispCat = (dispBmi != null && dispBmi > 0)
        ? HealthCalculator.classifyBmi(dispBmi)
        : (_healthData.category.trim().isNotEmpty
              ? _healthData.category.trim()
              : null);

    final int entryCount = _healthData.weightHistory.length;
    final parentMq = MediaQuery.of(context);
    final bool globalActive = GlobalTextScaleScope.isActive(context);
    final effectiveTextScale = globalActive || _textScale == 1.0
        ? parentMq.textScaler
        : TextScaler.linear(_textScale);

    return MediaQuery(
      data: parentMq.copyWith(textScaler: effectiveTextScale),
      child: Scaffold(
        backgroundColor: HealthTheme.warmIvory,
        appBar: AppBar(
          backgroundColor: HealthTheme.forestGreen,
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: true,
          leading: IconButton(
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          title: const Text(
            'My Health',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 19,
            ),
          ),
          actions: [
            IconButton(
              tooltip: 'Refresh',
              icon: const Icon(Icons.refresh_rounded, color: Colors.white),
              onPressed: () => _fetchAll(),
            ),
          ],
        ),
        body: _isLoading
            ? const Center(
                child: CircularProgressIndicator(
                  color: HealthTheme.forestGreen,
                ),
              )
            : _loadError != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: HealthTheme.warmWhite,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: HealthTheme.errorBorder),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.cloud_off_rounded,
                          size: 40,
                          color: HealthTheme.errorText,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _loadError!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: HealthTheme.darkGreenText,
                          ),
                        ),
                        const SizedBox(height: 14),
                        ElevatedButton.icon(
                          onPressed: () => _fetchHealthData(),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: HealthTheme.forestGreen,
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
              )
            : RefreshIndicator(
                onRefresh: () => _fetchAll(showSpinner: false),
                color: HealthTheme.forestGreen,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Saved measurements',
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          color: HealthTheme.darkGreenText,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Pale sage Saved measurements hero card
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: HealthTheme.heroMintBg,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: HealthTheme.sageBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Current weight',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: HealthTheme.mutedText,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerLeft,
                                        child: Text(
                                          latestWeight != null &&
                                                  latestWeight > 0
                                              ? '${latestWeight.toStringAsFixed(1)} kg'
                                              : 'Not recorded',
                                          maxLines: 1,
                                          style: TextStyle(
                                            fontSize:
                                                latestWeight != null &&
                                                    latestWeight > 0
                                                ? 32
                                                : 22,
                                            fontWeight: FontWeight.w800,
                                            color: HealthTheme.darkGreenText,
                                            height: 1.1,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                const HealthScaleIllustration(size: 74),
                              ],
                            ),
                            const SizedBox(height: 14),
                            const Divider(
                              height: 1,
                              color: HealthTheme.sageBorder,
                            ),
                            const SizedBox(height: 14),
                            IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'BMI',
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w600,
                                            color: HealthTheme.mutedText,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            dispBmi != null && dispBmi > 0
                                                ? dispBmi.toStringAsFixed(1)
                                                : '--',
                                            maxLines: 1,
                                            style: const TextStyle(
                                              fontSize: 25,
                                              fontWeight: FontWeight.w800,
                                              color: HealthTheme.darkGreenText,
                                            ),
                                          ),
                                        ),
                                        if (dispCat != null) ...[
                                          const SizedBox(height: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 9,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: HealthTheme.categoryBg(
                                                dispCat,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              dispCat,
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w700,
                                                color: HealthTheme.categoryFg(
                                                  dispCat,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  const VerticalDivider(
                                    width: 24,
                                    thickness: 1,
                                    color: HealthTheme.sageBorder,
                                  ),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'Est. BMR',
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w600,
                                            color: HealthTheme.mutedText,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            dispBmr != null && dispBmr > 0
                                                ? HealthTheme.formatBmr(dispBmr)
                                                : '--',
                                            maxLines: 1,
                                            style: const TextStyle(
                                              fontSize: 25,
                                              fontWeight: FontWeight.w800,
                                              color: HealthTheme.darkGreenText,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        const Text(
                                          'kcal/day',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color: HealthTheme.mutedText,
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
                      ),
                      const SizedBox(height: 16),

                      // Update measurements primary button
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: _openCalculator,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: HealthTheme.forestGreen,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 15),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: const Text(
                            'Update measurements',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Weight history navigation card
                      _overviewNavCard(
                        title: 'Weight history',
                        subtitle:
                            '$entryCount ${entryCount == 1 ? 'saved entry' : 'saved entries'}',
                        onTap: _openWeightHistory,
                      ),
                      const SizedBox(height: 12),

                      // BMI guide navigation card
                      _overviewNavCard(
                        title: 'BMI guide',
                        subtitle: 'View adult BMI ranges',
                        onTap: () => _openBmiGuide(dispCat),
                      ),
                      const SizedBox(height: 14),

                      // Body composition section (Trends and Logs + Uploaded Reports)
                      BodyCompositionSection(
                        entries: _compEntries,
                        reports: _compReports,
                        isLoadingHistory: _isLoadingComp,
                        isLoadingReports: _isLoadingReports,
                        historyError: _compError,
                        reportsError: _reportsError,
                        onRetryHistory: () =>
                            _fetchBodyComposition(showSpinner: true),
                        onRetryReports: () =>
                            _fetchBodyCompositionReports(showSpinner: true),
                        onEntrySavedRefresh: () async {
                          await Future.wait([
                            _fetchBodyComposition(showSpinner: false),
                            _fetchHealthData(showSpinner: false),
                          ]);
                        },
                        onSaveBodyComposition: widget.onSaveBodyComposition,
                        onOpenReport: _openReport,
                        textScale: globalActive ? 1.0 : _textScale,
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _overviewNavCard({
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        decoration: BoxDecoration(
          color: HealthTheme.warmWhite,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: HealthTheme.cardBorder),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: HealthTheme.darkGreenText,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: HealthTheme.mutedText,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(
              Icons.chevron_right_rounded,
              color: HealthTheme.forestGreen,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }
}

/// BMI & BMR calculator screen opened from "Update measurements" or "Add measurement".
class BmiBmrCalculatorScreen extends StatefulWidget {
  final HealthDataModel initialData;
  final HealthMetricsSaver? onSaveMetrics;
  final Future<HealthDataModel?> Function() onSavedRefresh;

  const BmiBmrCalculatorScreen({
    super.key,
    required this.initialData,
    this.onSaveMetrics,
    required this.onSavedRefresh,
  });

  @override
  State<BmiBmrCalculatorScreen> createState() => _BmiBmrCalculatorScreenState();
}

class _BmiBmrCalculatorScreenState extends State<BmiBmrCalculatorScreen> {
  late String _gender;
  final TextEditingController _ageCtrl = TextEditingController();
  final TextEditingController _weightCtrl = TextEditingController();
  final TextEditingController _heightCtrl = TextEditingController();
  String _heightUnit = 'cm';
  double? _canonicalHeightCm;
  bool _isSaving = false;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    final d = widget.initialData;
    _gender = d.gender.toLowerCase() == 'female' ? 'female' : 'male';
    if (d.age != null && d.age! > 0) {
      _ageCtrl.text = d.age.toString();
    }
    final latestW =
        d.weight ??
        (d.weightHistory.isNotEmpty ? d.weightHistory.last.weight : null);
    if (latestW != null && latestW > 0) {
      _weightCtrl.text = latestW.toStringAsFixed(1);
    }
    if (d.height != null && d.height! > 0) {
      _canonicalHeightCm = d.height;
      _heightCtrl.text = d.height!.toStringAsFixed(1);
    }
  }

  @override
  void dispose() {
    _ageCtrl.dispose();
    _weightCtrl.dispose();
    _heightCtrl.dispose();
    super.dispose();
  }

  void _onHeightUnitChanged(String newUnit) {
    if (newUnit == _heightUnit) return;
    final double? currentCm =
        _canonicalHeightCm ??
        HealthCalculator.parseHeightToCm(_heightCtrl.text, _heightUnit);

    setState(() {
      _heightUnit = newUnit;
      if (currentCm != null && currentCm > 0) {
        _canonicalHeightCm = currentCm;
        _heightCtrl.text = HealthCalculator.formatHeightForUnit(
          currentCm,
          newUnit,
        );
      }
      _saveError = null;
    });
  }

  HealthMetricsResult? _computePreview() {
    final w = double.tryParse(_weightCtrl.text.trim());
    final a = int.tryParse(_ageCtrl.text.trim());
    final hCm =
        _canonicalHeightCm ??
        HealthCalculator.parseHeightToCm(_heightCtrl.text, _heightUnit);

    return HealthCalculator.compute(
      weightKg: w,
      ageYears: a,
      heightCm: hCm,
      gender: _gender,
    );
  }

  String _extractErrorMessage(Object e) {
    if (e is DioException) {
      final data = e.response?.data;
      if (data is Map && data['message'] != null) {
        return data['message'].toString();
      }
      if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.connectionError) {
        return 'Connection error while saving. Please retry.';
      }
    }
    final s = e.toString().replaceFirst('Exception: ', '').trim();
    return s.isNotEmpty && !s.startsWith('Instance of ')
        ? s
        : 'Failed to save measurements. Please retry.';
  }

  Future<void> _saveMetrics() async {
    if (_isSaving) return;
    final metrics = _computePreview();
    if (metrics == null) {
      setState(() {
        _saveError = 'Please enter valid age, weight, and height.';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _saveError = null;
    });

    final payload = <String, dynamic>{
      'weight': double.tryParse(_weightCtrl.text.trim()),
      'height': metrics.heightCm,
      'age': int.tryParse(_ageCtrl.text.trim()),
      'gender': _gender,
      'bmi': metrics.bmi,
      'bmr': metrics.bmr,
      'category': metrics.category,
    };

    try {
      Map<String, dynamic>? body;
      if (widget.onSaveMetrics != null) {
        body = await widget.onSaveMetrics!(payload);
      } else {
        final res = await ApiService.post(
          ApiConstants.nutraMemberBmiSubmit,
          data: payload,
        );
        if (res.data is Map) {
          body = Map<String, dynamic>.from(res.data as Map);
        }
      }

      if (!mounted) return;
      if (body != null && body['success'] == false) {
        setState(() {
          _saveError =
              body!['message']?.toString() ?? 'Failed to update metrics.';
        });
        return;
      }

      await widget.onSavedRefresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: HealthTheme.forestGreen,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            content: const Row(
              children: [
                Icon(Icons.check_circle_outline_rounded, color: Colors.white),
                SizedBox(width: 10),
                Expanded(child: Text('Health metrics saved & synced!')),
              ],
            ),
          ),
        );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _saveError = _extractErrorMessage(e));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = _computePreview();

    return Scaffold(
      backgroundColor: HealthTheme.warmIvory,
      appBar: AppBar(
        backgroundColor: HealthTheme.forestGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(false),
        ),
        title: const Text(
          'BMI & BMR calculator',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 18.5,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: HealthTheme.warmWhite,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: HealthTheme.cardBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Sex used for BMR',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: HealthTheme.darkGreenText,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _genderOption(
                      label: 'Male',
                      value: 'male',
                      icon: Icons.male_rounded,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _genderOption(
                      label: 'Female',
                      value: 'female',
                      icon: Icons.female_rounded,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _numberFieldWithSuffix(
                      label: 'Age',
                      controller: _ageCtrl,
                      suffix: 'years',
                      hint: '25',
                      allowDecimal: false,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _numberFieldWithSuffix(
                      label: 'Weight',
                      controller: _weightCtrl,
                      suffix: 'kg',
                      hint: '70.0',
                      allowDecimal: true,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              const Text(
                'Height',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: HealthTheme.darkGreenText,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _heightCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (_) {
                        setState(() {
                          _canonicalHeightCm = null;
                          _saveError = null;
                        });
                      },
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: HealthTheme.darkGreenText,
                      ),
                      decoration: InputDecoration(
                        hintText: _heightUnit == 'cm'
                            ? '175.0'
                            : (_heightUnit == 'ft' ? '5.9' : '69.0'),
                        hintStyle: const TextStyle(
                          color: HealthTheme.mutedText,
                          fontWeight: FontWeight.w500,
                        ),
                        filled: true,
                        fillColor: Colors.white,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 14,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(
                            color: HealthTheme.sageBorder,
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(
                            color: HealthTheme.sageBorder,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(
                            color: HealthTheme.forestGreen,
                            width: 1.6,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ClinicHealthUnitDropdown(
                    value: _heightUnit,
                    onChanged: _onHeightUnitChanged,
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // Live preview container
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: HealthTheme.heroMintBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: HealthTheme.sageBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Live preview',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: HealthTheme.darkGreenText,
                      ),
                    ),
                    const SizedBox(height: 10),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'BMI',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: HealthTheme.mutedText,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    preview != null ? preview.bmiString : '--',
                                    maxLines: 1,
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                      color: HealthTheme.darkGreenText,
                                    ),
                                  ),
                                ),
                                if (preview != null) ...[
                                  const SizedBox(height: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: HealthTheme.categoryBg(
                                        preview.category,
                                      ),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      preview.category,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: HealthTheme.categoryFg(
                                          preview.category,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const VerticalDivider(
                            width: 20,
                            thickness: 1,
                            color: HealthTheme.sageBorder,
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Est. BMR',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: HealthTheme.mutedText,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    preview != null
                                        ? '${HealthTheme.formatBmr(preview.bmr)} kcal/day'
                                        : '-- kcal/day',
                                    maxLines: 1,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                      color: HealthTheme.darkGreenText,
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
              ),

              if (_saveError != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: HealthTheme.errorBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: HealthTheme.errorBorder),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        color: HealthTheme.errorText,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _saveError!,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: HealthTheme.errorText,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: _isSaving ? null : _saveMetrics,
                        style: TextButton.styleFrom(
                          foregroundColor: HealthTheme.forestGreen,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                        ),
                        child: const Text(
                          'Retry',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isSaving ? null : _saveMetrics,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: HealthTheme.forestGreen,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: HealthTheme.forestGreen.withValues(
                      alpha: 0.55,
                    ),
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: _isSaving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text(
                          'Save & sync',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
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

  Widget _genderOption({
    required String label,
    required String value,
    required IconData icon,
  }) {
    final bool selected = _gender == value;
    return InkWell(
      onTap: () => setState(() => _gender = value),
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
          color: selected ? HealthTheme.forestGreen : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? HealthTheme.forestGreen : HealthTheme.sageBorder,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 18,
              color: selected ? Colors.white : HealthTheme.mutedText,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : HealthTheme.darkGreenText,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _numberFieldWithSuffix({
    required String label,
    required TextEditingController controller,
    required String suffix,
    required String hint,
    required bool allowDecimal,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
            color: HealthTheme.darkGreenText,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          keyboardType: TextInputType.numberWithOptions(decimal: allowDecimal),
          onChanged: (_) => setState(() => _saveError = null),
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: HealthTheme.darkGreenText,
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(
              color: HealthTheme.mutedText,
              fontWeight: FontWeight.w500,
            ),
            suffixText: suffix,
            suffixStyle: const TextStyle(
              color: HealthTheme.mutedText,
              fontWeight: FontWeight.w600,
              fontSize: 13.5,
            ),
            filled: true,
            fillColor: Colors.white,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 14,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: HealthTheme.sageBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: HealthTheme.sageBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(
                color: HealthTheme.forestGreen,
                width: 1.6,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Weight history screen opened from My Health overview.
class WeightHistoryScreen extends StatefulWidget {
  final HealthDataModel initialData;
  final Future<HealthDataModel?> Function() onRefreshData;
  final HealthMetricsSaver? onSaveMetrics;

  const WeightHistoryScreen({
    super.key,
    required this.initialData,
    required this.onRefreshData,
    this.onSaveMetrics,
  });

  @override
  State<WeightHistoryScreen> createState() => _WeightHistoryScreenState();
}

class _WeightHistoryScreenState extends State<WeightHistoryScreen> {
  late HealthDataModel _healthData;
  bool _isRefreshing = false;

  @override
  void initState() {
    super.initState();
    _healthData = widget.initialData;
  }

  Future<void> _refresh() async {
    if (_isRefreshing) return;
    setState(() => _isRefreshing = true);
    final updated = await widget.onRefreshData();
    if (mounted) {
      setState(() {
        if (updated != null) _healthData = updated;
        _isRefreshing = false;
      });
    }
  }

  Future<void> _openAddMeasurement() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => BmiBmrCalculatorScreen(
          initialData: _healthData,
          onSaveMetrics: widget.onSaveMetrics,
          onSavedRefresh: () async {
            final updated = await widget.onRefreshData();
            if (mounted && updated != null) {
              setState(() => _healthData = updated);
            }
            return updated;
          },
        ),
      ),
    );
  }

  List<WeightHistoryItem> _chronologicalHistory() {
    final indexed = _healthData.weightHistory.asMap().entries.toList();
    indexed.sort((a, b) {
      final da = a.value.parsedDate;
      final db = b.value.parsedDate;
      if (da != null && db != null) {
        final cmp = da.compareTo(db);
        if (cmp != 0) return cmp;
      }
      return a.key.compareTo(b.key);
    });
    return indexed.map((e) => e.value).toList();
  }

  @override
  Widget build(BuildContext context) {
    final entries = _chronologicalHistory();

    return Scaffold(
      backgroundColor: HealthTheme.warmIvory,
      appBar: AppBar(
        backgroundColor: HealthTheme.forestGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text(
          'Weight history',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 19,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            onPressed: _refresh,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        color: HealthTheme.forestGreen,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
          children: [
            if (entries.isEmpty) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 28,
                ),
                decoration: BoxDecoration(
                  color: HealthTheme.warmWhite,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: HealthTheme.cardBorder),
                ),
                child: Column(
                  children: [
                    const HealthScaleIllustration(size: 76),
                    const SizedBox(height: 14),
                    const Text(
                      'Add your first measurement',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: HealthTheme.darkGreenText,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Save your current weight, BMI, and BMR to start tracking.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13.5,
                        color: HealthTheme.mutedText,
                      ),
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _openAddMeasurement,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: HealthTheme.forestGreen,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text(
                          'Add measurement',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (entries.length == 1) ...[
              const Text(
                'Saved entries',
                style: TextStyle(
                  fontSize: 18.5,
                  fontWeight: FontWeight.w800,
                  color: HealthTheme.darkGreenText,
                ),
              ),
              const SizedBox(height: 10),
              _savedEntryCard(entries.first),
              const SizedBox(height: 14),

              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: HealthTheme.heroMintBg,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: HealthTheme.sageBorder),
                ),
                child: Stack(
                  children: [
                    const Positioned(
                      top: 0,
                      right: 0,
                      child: HealthLeafAccent(),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Weight trend',
                          style: TextStyle(
                            fontSize: 17.5,
                            fontWeight: FontWeight.w800,
                            color: HealthTheme.darkGreenText,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Add a second measurement to see your trend.',
                          style: TextStyle(
                            fontSize: 14,
                            color: HealthTheme.mutedText,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton(
                            onPressed: _openAddMeasurement,
                            style: OutlinedButton.styleFrom(
                              backgroundColor: HealthTheme.warmWhite,
                              foregroundColor: HealthTheme.darkGreenText,
                              side: const BorderSide(
                                color: HealthTheme.sageBorder,
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text(
                              'Add measurement',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ] else ...[
              // Two or more entries -> chronological chart with date labels & kg units + saved entries list
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: HealthTheme.warmWhite,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: HealthTheme.cardBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Weight trend',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: HealthTheme.darkGreenText,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: HealthTheme.mintSelectedFill,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Text(
                            'kg',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: HealthTheme.forestGreen,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    _buildTrendChart(entries),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Saved entries',
                      style: TextStyle(
                        fontSize: 18.5,
                        fontWeight: FontWeight.w800,
                        color: HealthTheme.darkGreenText,
                      ),
                    ),
                  ),
                  Text(
                    '${entries.length} total',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: HealthTheme.mutedText,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              for (int i = entries.length - 1; i >= 0; i--) ...[
                if (i < entries.length - 1) const SizedBox(height: 10),
                _savedEntryCard(entries[i]),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _openAddMeasurement,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: HealthTheme.forestGreen,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'Add measurement',
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _savedEntryCard(WeightHistoryItem item) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: HealthTheme.warmWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: HealthTheme.cardBorder),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.calendar_today_outlined,
            size: 19,
            color: HealthTheme.forestGreen,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              HealthTheme.formatHistoryDate(item.date),
              softWrap: true,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: HealthTheme.darkGreenText,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            '${item.weight.toStringAsFixed(1)} kg',
            style: const TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w800,
              color: HealthTheme.darkGreenText,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTrendChart(List<WeightHistoryItem> entries) {
    final spots = entries
        .asMap()
        .entries
        .map((e) => FlSpot(e.key.toDouble(), e.value.weight))
        .toList();

    final double minVal = spots.map((s) => s.y).reduce((a, b) => a < b ? a : b);
    final double maxVal = spots.map((s) => s.y).reduce((a, b) => a > b ? a : b);
    final double minY = (minVal - 2).clamp(0.0, double.infinity);
    final double maxY = maxVal + 2;

    return SizedBox(
      height: 210,
      child: LineChart(
        LineChartData(
          minX: 0,
          maxX: (entries.length - 1).toDouble(),
          minY: minY,
          maxY: maxY,
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            getDrawingHorizontalLine: (_) =>
                const FlLine(color: HealthTheme.paleSage, strokeWidth: 1),
          ),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            rightTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 42,
                getTitlesWidget: (val, _) => Text(
                  '${val.toStringAsFixed(0)} kg',
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: HealthTheme.mutedText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 28,
                interval: 1,
                getTitlesWidget: (val, _) {
                  if ((val - val.round()).abs() > 0.01) {
                    return const SizedBox.shrink();
                  }
                  final idx = val.round();
                  if (idx < 0 || idx >= entries.length) {
                    return const SizedBox.shrink();
                  }
                  if (entries.length > 5 &&
                      idx != 0 &&
                      idx != entries.length - 1 &&
                      idx % 2 != 0) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      HealthTheme.formatShortAxisDate(entries[idx].date),
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: HealthTheme.mutedText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              isCurved: true,
              preventCurveOverShooting: true,
              color: HealthTheme.forestGreen,
              barWidth: 3,
              isStrokeCapRound: true,
              dotData: FlDotData(
                show: true,
                getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                  radius: 4.5,
                  color: HealthTheme.forestGreen,
                  strokeWidth: 2,
                  strokeColor: HealthTheme.warmWhite,
                ),
              ),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    HealthTheme.forestGreen.withValues(alpha: 0.22),
                    HealthTheme.forestGreen.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Adult BMI classification ranges & clinical screening note screen.
class BmiGuideScreen extends StatelessWidget {
  final String? currentCategory;

  const BmiGuideScreen({super.key, this.currentCategory});

  @override
  Widget build(BuildContext context) {
    final String normalizedCurrent =
        currentCategory?.trim().toLowerCase() ?? '';

    return Scaffold(
      backgroundColor: HealthTheme.warmIvory,
      appBar: AppBar(
        backgroundColor: HealthTheme.forestGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text(
          'BMI guide',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 19,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: HealthTheme.warmWhite,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: HealthTheme.cardBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Adult BMI ranges',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: HealthTheme.darkGreenText,
                  ),
                ),
                const SizedBox(height: 12),
                for (
                  int i = 0;
                  i < HealthCalculator.bmiCategories.length;
                  i++
                ) ...[
                  if (i > 0)
                    const Divider(height: 16, color: HealthTheme.paleSage),
                  _guideCategoryRow(
                    spec: HealthCalculator.bmiCategories[i],
                    isCurrent:
                        normalizedCurrent ==
                            HealthCalculator.bmiCategories[i].label
                                .toLowerCase() ||
                        normalizedCurrent ==
                            HealthCalculator.bmiCategories[i].guideLabel
                                .toLowerCase(),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: HealthTheme.heroMintBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: HealthTheme.sageBorder),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  color: HealthTheme.forestGreen,
                  size: 20,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    HealthCalculator.screeningNote,
                    style: TextStyle(
                      fontSize: 14,
                      color: HealthTheme.darkGreenText,
                      fontWeight: FontWeight.w500,
                      height: 1.4,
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

  Widget _guideCategoryRow({
    required BmiCategorySpec spec,
    required bool isCurrent,
  }) {
    final dotColor = HealthTheme.categoryDot(spec.label);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isCurrent ? HealthTheme.mintSelectedFill : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  spec.guideLabel,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: HealthTheme.darkGreenText,
                  ),
                ),
                if (isCurrent)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: HealthTheme.warmWhite,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: HealthTheme.sageBorder),
                    ),
                    child: const Text(
                      'Your category',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: HealthTheme.forestGreen,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            spec.rangeLabel,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              color: HealthTheme.mutedText,
            ),
          ),
        ],
      ),
    );
  }
}
