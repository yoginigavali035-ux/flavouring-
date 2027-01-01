import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../../../core/constants/api_constants.dart';
import '../../../../core/providers/text_scale_provider.dart';
import '../../../../core/services/api_service.dart';
import '../health_theme.dart';
import '../models/body_composition_model.dart';

/// Displays the "Body composition" section directly below "BMI guide" on My Health
/// with two tabs ("Trends and Logs" and "Uploaded Reports") and Add/Edit Entry.
class BodyCompositionSection extends StatefulWidget {
  final List<BodyCompositionEntry> entries;
  final List<BodyCompositionReportItem> reports;
  final bool isLoadingHistory;
  final bool isLoadingReports;
  final String? historyError;
  final String? reportsError;
  final VoidCallback onRetryHistory;
  final VoidCallback onRetryReports;
  final Future<void> Function() onEntrySavedRefresh;
  final BodyCompositionSaver? onSaveBodyComposition;
  final Future<void> Function(BodyCompositionReportItem report) onOpenReport;
  final double textScale;

  const BodyCompositionSection({
    super.key,
    required this.entries,
    required this.reports,
    required this.isLoadingHistory,
    required this.isLoadingReports,
    this.historyError,
    this.reportsError,
    required this.onRetryHistory,
    required this.onRetryReports,
    required this.onEntrySavedRefresh,
    this.onSaveBodyComposition,
    required this.onOpenReport,
    this.textScale = 1.0,
  });

  @override
  State<BodyCompositionSection> createState() => _BodyCompositionSectionState();
}

class _BodyCompositionSectionState extends State<BodyCompositionSection> {
  int _tabIndex = 0; // 0 = Trends and Logs (default), 1 = Uploaded Reports
  DateTime? _fromDate;
  DateTime? _toDate;
  String _selectedTrendKey = 'weight';

  String? get _fromKey =>
      _fromDate != null ? DateFormat('yyyy-MM-dd').format(_fromDate!) : null;
  String? get _toKey =>
      _toDate != null ? DateFormat('yyyy-MM-dd').format(_toDate!) : null;

  bool get _hasDateFilter => _fromDate != null || _toDate != null;

  void _clearDates() {
    setState(() {
      _fromDate = null;
      _toDate = null;
    });
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final now = DateTime.now();
    final initial = isFrom
        ? (_fromDate ?? _toDate ?? now)
        : (_toDate ?? _fromDate ?? now);

    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isAfter(DateTime(now.year + 1, 12, 31))
          ? now
          : initial,
      firstDate: DateTime(2015),
      lastDate: DateTime(now.year + 1, 12, 31),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: Theme.of(ctx).colorScheme.copyWith(
            primary: HealthTheme.forestGreen,
            onPrimary: Colors.white,
            surface: HealthTheme.warmWhite,
            onSurface: HealthTheme.darkGreenText,
          ),
        ),
        child: child!,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isFrom) {
        _fromDate = picked;
      } else {
        _toDate = picked;
      }
    });
  }

  Future<void> _openEntryForm({BodyCompositionEntry? existing}) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => BodyCompositionEntryScreen(
          initialEntry: existing,
          onSaveBodyComposition: widget.onSaveBodyComposition,
          textScale: widget.textScale,
        ),
      ),
    );
    if (saved == true && mounted) {
      await widget.onEntrySavedRefresh();
    }
  }

  void _openPhotoDialog(String url, String label) {
    if (url.isEmpty) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: HealthTheme.warmWhite,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: HealthTheme.darkGreenText,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: HealthTheme.mutedText,
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.network(
                    url,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(
                        child: Text(
                          'Unable to load photo preview.',
                          style: TextStyle(color: HealthTheme.mutedText),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isTrendsTab = _tabIndex == 0;
    final allTrends = buildBodyCompositionTrends(widget.entries);
    final filteredTrends = allTrends.where((item) {
      final dateKey = item.entry.localDateKey;
      if (_fromKey != null &&
          (dateKey.isEmpty || dateKey.compareTo(_fromKey!) < 0)) {
        return false;
      }
      if (_toKey != null &&
          (dateKey.isEmpty || dateKey.compareTo(_toKey!) > 0)) {
        return false;
      }
      return true;
    }).toList();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: HealthTheme.warmWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: HealthTheme.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header row: "Body composition" + ("+ Add Entry" only on Trends and Logs)
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Body composition',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: HealthTheme.darkGreenText,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              if (isTrendsTab) ...[
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: () => _openEntryForm(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: HealthTheme.forestGreen,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text(
                    'Add Entry',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),

          // Two-tab segmented switcher
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: HealthTheme.paleSage,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _tabPill(
                    label: 'Trends and Logs',
                    selected: isTrendsTab,
                    onTap: () => setState(() => _tabIndex = 0),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _tabPill(
                    label: 'Uploaded Reports',
                    badgeCount: widget.reports.isNotEmpty
                        ? widget.reports.length
                        : null,
                    selected: !isTrendsTab,
                    onTap: () => setState(() => _tabIndex = 1),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          if (isTrendsTab)
            _buildTrendsAndLogsBody(allTrends, filteredTrends)
          else
            _buildUploadedReportsBody(),
        ],
      ),
    );
  }

  Widget _tabPill({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    int? badgeCount,
  }) {
    return Material(
      color: selected ? HealthTheme.forestGreen : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : HealthTheme.darkGreenText,
                  ),
                ),
              ),
              if (badgeCount != null && badgeCount > 0) ...[
                const SizedBox(width: 5),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? Colors.white.withValues(alpha: 0.22)
                        : HealthTheme.forestGreen,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$badgeCount',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTrendsAndLogsBody(
    List<BodyCompositionTrendPoint> allTrends,
    List<BodyCompositionTrendPoint> filteredTrends,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // From & To date filter controls
        Row(
          children: [
            Expanded(
              child: _dateFilterButton(
                label: 'From',
                value: _fromDate,
                onTap: () => _pickDate(isFrom: true),
                onClear: _fromDate != null
                    ? () => setState(() => _fromDate = null)
                    : null,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _dateFilterButton(
                label: 'To',
                value: _toDate,
                onTap: () => _pickDate(isFrom: false),
                onClear: _toDate != null
                    ? () => setState(() => _toDate = null)
                    : null,
              ),
            ),
          ],
        ),

        if (_hasDateFilter && filteredTrends.isNotEmpty) ...[
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _clearDates,
              style: TextButton.styleFrom(
                foregroundColor: HealthTheme.forestGreen,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.clear_rounded, size: 15),
              label: const Text(
                'Clear dates',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],

        const SizedBox(height: 14),

        if (widget.isLoadingHistory && allTrends.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(
              child: CircularProgressIndicator(color: HealthTheme.forestGreen),
            ),
          )
        else if (widget.historyError != null && allTrends.isEmpty)
          _stateCard(
            icon: Icons.cloud_off_rounded,
            iconColor: HealthTheme.errorText,
            title: widget.historyError!,
            actionLabel: 'Retry',
            onAction: widget.onRetryHistory,
          )
        else if (allTrends.isEmpty)
          _emptyTrendsCard()
        else if (filteredTrends.isEmpty)
          _stateCard(
            icon: Icons.calendar_today_outlined,
            title: 'No readings in this date range',
            actionLabel: 'Clear dates',
            onAction: _clearDates,
          )
        else ...[
          _buildTrendsChartSection(filteredTrends),
          const SizedBox(height: 14),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Dated logs',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: HealthTheme.darkGreenText,
                  ),
                ),
              ),
              Text(
                '${filteredTrends.length} ${filteredTrends.length == 1 ? 'entry' : 'entries'}',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: HealthTheme.mutedText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (int i = filteredTrends.length - 1; i >= 0; i--) ...[
            if (i < filteredTrends.length - 1) const SizedBox(height: 10),
            _buildLogEntryCard(filteredTrends[i]),
          ],
        ],
      ],
    );
  }

  Widget _dateFilterButton({
    required String label,
    required DateTime? value,
    required VoidCallback onTap,
    VoidCallback? onClear,
  }) {
    final text = value != null
        ? DateFormat('dd MMM yyyy').format(value)
        : 'Select date';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        decoration: BoxDecoration(
          color: value != null ? HealthTheme.heroMintBg : HealthTheme.warmIvory,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: value != null
                ? HealthTheme.forestGreen.withValues(alpha: 0.45)
                : HealthTheme.cardBorder,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: HealthTheme.darkGreenText,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: value != null
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: value != null
                          ? HealthTheme.darkGreenText
                          : HealthTheme.mutedText,
                    ),
                  ),
                ],
              ),
            ),
            if (onClear != null)
              GestureDetector(
                onTap: onClear,
                child: Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Icon(
                    Icons.close_rounded,
                    size: 17,
                    color: HealthTheme.darkGreenText.withValues(alpha: 0.7),
                  ),
                ),
              )
            else
              const Icon(
                Icons.calendar_today_outlined,
                size: 17,
                color: HealthTheme.darkGreenText,
              ),
          ],
        ),
      ),
    );
  }

  Widget _emptyTrendsCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
      decoration: BoxDecoration(
        color: HealthTheme.warmIvory,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: HealthTheme.paleSage),
      ),
      child: Column(
        children: [
          Icon(
            Icons.bar_chart_rounded,
            size: 40,
            color: HealthTheme.mutedText.withValues(alpha: 0.55),
          ),
          const SizedBox(height: 10),
          const Text(
            'No body composition data yet.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: HealthTheme.darkGreenText,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Tap Add Entry to log your first reading.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: HealthTheme.mutedText,
            ),
          ),
        ],
      ),
    );
  }

  Widget _stateCard({
    required IconData icon,
    Color iconColor = HealthTheme.mutedText,
    required String title,
    String? subtitle,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 26),
      decoration: BoxDecoration(
        color: HealthTheme.warmIvory,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: HealthTheme.paleSage),
      ),
      child: Column(
        children: [
          Icon(icon, size: 36, color: iconColor),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              color: HealthTheme.darkGreenText,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: HealthTheme.mutedText,
              ),
            ),
          ],
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: onAction,
              style: OutlinedButton.styleFrom(
                foregroundColor: HealthTheme.forestGreen,
                side: const BorderSide(color: HealthTheme.forestGreen),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                actionLabel,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTrendsChartSection(List<BodyCompositionTrendPoint> filtered) {
    final allSpecs = [...kBodyCompCoreFields, ...kBodyMeasurementFields];
    final availableSpecs = allSpecs
        .where(
          (spec) => filtered.any((t) => t.entry.valueForKey(spec.key) != null),
        )
        .toList();

    if (availableSpecs.isEmpty) {
      return const SizedBox.shrink();
    }

    final activeSpec = availableSpecs.firstWhere(
      (s) => s.key == _selectedTrendKey,
      orElse: () => availableSpecs.first,
    );

    final metricPoints = filtered
        .where((t) => t.entry.valueForKey(activeSpec.key) != null)
        .toList();

    final double latestVal = metricPoints.last.entry.valueForKey(
      activeSpec.key,
    )!;
    final double firstVal = metricPoints.first.entry.valueForKey(
      activeSpec.key,
    )!;
    final double? delta = metricPoints.length >= 2
        ? (latestVal - firstVal)
        : null;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: HealthTheme.heroMintBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: HealthTheme.sageBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Trends',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: HealthTheme.darkGreenText,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: HealthTheme.warmWhite,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: HealthTheme.sageBorder),
                ),
                child: Text(
                  delta != null
                      ? '${_fmtNum(latestVal)} ${activeSpec.unit} (${delta >= 0 ? '+' : ''}${_fmtNum(delta)})'
                      : '${_fmtNum(latestVal)} ${activeSpec.unit}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: HealthTheme.forestGreen,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (int i = 0; i < availableSpecs.length; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  ChoiceChip(
                    label: Text(availableSpecs[i].label),
                    selected: availableSpecs[i].key == activeSpec.key,
                    onSelected: (_) => setState(
                      () => _selectedTrendKey = availableSpecs[i].key,
                    ),
                    selectedColor: HealthTheme.forestGreen,
                    backgroundColor: HealthTheme.warmWhite,
                    side: BorderSide(
                      color: availableSpecs[i].key == activeSpec.key
                          ? HealthTheme.forestGreen
                          : HealthTheme.sageBorder,
                    ),
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: availableSpecs[i].key == activeSpec.key
                          ? Colors.white
                          : HealthTheme.darkGreenText,
                    ),
                    showCheckmark: false,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ],
            ),
          ),
          if (metricPoints.length >= 2) ...[
            const SizedBox(height: 14),
            _buildMetricLineChart(metricPoints, activeSpec),
          ] else ...[
            const SizedBox(height: 8),
            Text(
              'Add another ${activeSpec.label.toLowerCase()} reading to see the trend chart.',
              style: const TextStyle(
                fontSize: 12,
                color: HealthTheme.mutedText,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMetricLineChart(
    List<BodyCompositionTrendPoint> points,
    BodyCompMetricSpec spec,
  ) {
    final spots = [
      for (int i = 0; i < points.length; i++)
        FlSpot(i.toDouble(), points[i].entry.valueForKey(spec.key)!),
    ];

    final minVal = spots.map((s) => s.y).reduce((a, b) => a < b ? a : b);
    final maxVal = spots.map((s) => s.y).reduce((a, b) => a > b ? a : b);
    final span = (maxVal - minVal).abs();
    final pad = span < 0.5 ? 2.0 : span * 0.25;
    final minY = (minVal - pad).clamp(0.0, double.infinity);
    final maxY = maxVal + pad;

    return SizedBox(
      height: 155,
      child: LineChart(
        LineChartData(
          minX: 0,
          maxX: (points.length - 1).toDouble(),
          minY: minY,
          maxY: maxY,
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            getDrawingHorizontalLine: (_) =>
                const FlLine(color: HealthTheme.sageBorder, strokeWidth: 0.9),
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
                reservedSize: 40,
                getTitlesWidget: (val, _) => Text(
                  _fmtNum(val),
                  style: const TextStyle(
                    fontSize: 10,
                    color: HealthTheme.mutedText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 24,
                interval: 1,
                getTitlesWidget: (val, _) {
                  if ((val - val.round()).abs() > 0.01) {
                    return const SizedBox.shrink();
                  }
                  final idx = val.round();
                  if (idx < 0 || idx >= points.length) {
                    return const SizedBox.shrink();
                  }
                  if (points.length > 4 &&
                      idx != 0 &&
                      idx != points.length - 1 &&
                      idx % 2 != 0) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      HealthTheme.formatShortAxisDate(
                        points[idx].entry.localDateKey,
                      ),
                      style: const TextStyle(
                        fontSize: 10,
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
              barWidth: 2.8,
              isStrokeCapRound: true,
              dotData: FlDotData(
                show: true,
                getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                  radius: 4,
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
                    HealthTheme.forestGreen.withValues(alpha: 0.18),
                    HealthTheme.forestGreen.withValues(alpha: 0.01),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLogEntryCard(BodyCompositionTrendPoint point) {
    final entry = point.entry;
    final coreMetrics = [
      for (final spec in kBodyCompCoreFields)
        if (entry.valueForKey(spec.key) != null)
          (spec: spec, value: entry.valueForKey(spec.key)!),
    ];
    final measMetrics = [
      for (final spec in kBodyMeasurementFields)
        if (entry.valueForKey(spec.key) != null)
          (spec: spec, value: entry.valueForKey(spec.key)!),
    ];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: HealthTheme.warmIvory,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: HealthTheme.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          point.label,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: HealthTheme.darkGreenText,
                          ),
                        ),
                        if (entry.recordedBy.isNotEmpty &&
                            entry.recordedBy.toLowerCase() != 'member')
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: HealthTheme.mintSelectedFill,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              entry.recordedBy.toUpperCase(),
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: HealthTheme.forestGreen,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      entry.displayDate,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: HealthTheme.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => _openEntryForm(existing: entry),
                style: OutlinedButton.styleFrom(
                  foregroundColor: HealthTheme.forestGreen,
                  side: const BorderSide(color: HealthTheme.sageBorder),
                  backgroundColor: HealthTheme.warmWhite,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                icon: const Icon(Icons.edit_outlined, size: 14),
                label: const Text(
                  'Edit',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (coreMetrics.isEmpty && measMetrics.isEmpty)
            const Text(
              'No measurements recorded.',
              style: TextStyle(fontSize: 12.5, color: HealthTheme.mutedText),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in [...coreMetrics, ...measMetrics])
                  _metricChip(
                    label: item.spec.label,
                    value: '${_fmtNum(item.value)} ${item.spec.unit}',
                  ),
              ],
            ),
          if (entry.beforePhotoUrl.isNotEmpty ||
              entry.afterPhotoUrl.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (entry.beforePhotoUrl.isNotEmpty)
                  ActionChip(
                    avatar: const Icon(
                      Icons.photo_outlined,
                      size: 15,
                      color: HealthTheme.forestGreen,
                    ),
                    label: const Text('Before photo added'),
                    labelStyle: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: HealthTheme.forestGreen,
                    ),
                    backgroundColor: HealthTheme.mintSelectedFill,
                    side: BorderSide.none,
                    onPressed: () =>
                        _openPhotoDialog(entry.beforePhotoUrl, 'Before Photo'),
                  ),
                if (entry.afterPhotoUrl.isNotEmpty)
                  ActionChip(
                    avatar: const Icon(
                      Icons.photo_outlined,
                      size: 15,
                      color: HealthTheme.forestGreen,
                    ),
                    label: const Text('After photo added'),
                    labelStyle: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: HealthTheme.forestGreen,
                    ),
                    backgroundColor: HealthTheme.mintSelectedFill,
                    side: BorderSide.none,
                    onPressed: () =>
                        _openPhotoDialog(entry.afterPhotoUrl, 'After Photo'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _metricChip({required String label, required String value}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: HealthTheme.warmWhite,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: HealthTheme.paleSage),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: HealthTheme.mutedText,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: HealthTheme.darkGreenText,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUploadedReportsBody() {
    if (widget.isLoadingReports && widget.reports.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 28),
        child: Center(
          child: CircularProgressIndicator(color: HealthTheme.forestGreen),
        ),
      );
    }

    if (widget.reportsError != null && widget.reports.isEmpty) {
      return _stateCard(
        icon: Icons.cloud_off_rounded,
        iconColor: HealthTheme.errorText,
        title: widget.reportsError!,
        actionLabel: 'Retry',
        onAction: widget.onRetryReports,
      );
    }

    if (widget.reports.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
        decoration: BoxDecoration(
          color: HealthTheme.warmIvory,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: HealthTheme.paleSage),
        ),
        child: Column(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: const BoxDecoration(
                color: HealthTheme.paleSage,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.description_outlined,
                color: HealthTheme.forestGreen,
                size: 26,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'No reports uploaded yet',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w800,
                color: HealthTheme.darkGreenText,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Reports from your trainer or admin will appear here.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: HealthTheme.mutedText,
              ),
            ),
          ],
        ),
      );
    }

    final sortedReports = [...widget.reports]
      ..sort((a, b) {
        final da = a.uploadedAt;
        final db = b.uploadedAt;
        if (da == null && db == null) return 0;
        if (da == null) return 1;
        if (db == null) return -1;
        return db.compareTo(da);
      });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int i = 0; i < sortedReports.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          _buildReportCard(sortedReports[i]),
        ],
      ],
    );
  }

  Widget _buildReportCard(BodyCompositionReportItem report) {
    return InkWell(
      onTap: report.pdfUrl.isEmpty ? null : () => widget.onOpenReport(report),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: HealthTheme.warmIvory,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: HealthTheme.cardBorder),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: HealthTheme.paleSage,
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.picture_as_pdf_rounded,
                color: HealthTheme.forestGreen,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    report.name,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: HealthTheme.darkGreenText,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Uploaded: ${report.displayUploadedDate}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: HealthTheme.mutedText,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: HealthTheme.mintSelectedFill,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: HealthTheme.sageBorder),
              ),
              child: const Text(
                'View Report',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: HealthTheme.forestGreen,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _fmtNum(double v) => (v - v.round()).abs() < 0.05
      ? v.round().toString()
      : v.toStringAsFixed(1);
}

/// Full-screen Add / Edit Body Composition Entry screen matching the web form's
/// exact fields, units, optional single-or-multi field entry, and multipart API contract.
class BodyCompositionEntryScreen extends StatefulWidget {
  final BodyCompositionEntry? initialEntry;
  final BodyCompositionSaver? onSaveBodyComposition;
  final double textScale;

  const BodyCompositionEntryScreen({
    super.key,
    this.initialEntry,
    this.onSaveBodyComposition,
    this.textScale = 1.0,
  });

  @override
  State<BodyCompositionEntryScreen> createState() =>
      _BodyCompositionEntryScreenState();
}

class _BodyCompositionEntryScreenState
    extends State<BodyCompositionEntryScreen> {
  final Map<String, TextEditingController> _coreCtrls = {};
  final Map<String, TextEditingController> _measCtrls = {};
  final ImagePicker _picker = ImagePicker();

  XFile? _beforePhoto;
  XFile? _afterPhoto;
  bool _isSaving = false;
  String? _errorMessage;

  bool get _isEditing => widget.initialEntry != null;

  @override
  void initState() {
    super.initState();
    final entry = widget.initialEntry;
    for (final spec in kBodyCompCoreFields) {
      final initialVal = entry?.valueForKey(spec.key);
      _coreCtrls[spec.key] = TextEditingController(
        text: initialVal != null ? _formatInitialNum(initialVal) : '',
      );
    }
    for (final spec in kBodyMeasurementFields) {
      final initialVal = entry?.valueForKey(spec.key);
      _measCtrls[spec.key] = TextEditingController(
        text: initialVal != null ? _formatInitialNum(initialVal) : '',
      );
    }
  }

  String _formatInitialNum(double v) =>
      (v - v.round()).abs() < 0.001 ? v.round().toString() : v.toString();

  @override
  void dispose() {
    for (final c in _coreCtrls.values) {
      c.dispose();
    }
    for (final c in _measCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickPhoto({required bool isBefore}) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: HealthTheme.warmWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                isBefore ? 'Before Photo' : 'After Photo',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: HealthTheme.darkGreenText,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () =>
                          Navigator.of(ctx).pop(ImageSource.gallery),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: HealthTheme.forestGreen,
                        side: const BorderSide(color: HealthTheme.forestGreen),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text(
                        'Gallery',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () =>
                          Navigator.of(ctx).pop(ImageSource.camera),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: HealthTheme.forestGreen,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.camera_alt_outlined),
                      label: const Text(
                        'Camera',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (source == null) return;
    try {
      final picked = await _picker.pickImage(source: source, imageQuality: 85);
      if (picked != null && mounted) {
        setState(() {
          if (isBefore) {
            _beforePhoto = picked;
          } else {
            _afterPhoto = picked;
          }
          _errorMessage = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _errorMessage = 'Unable to pick image.');
      }
    }
  }

  Future<void> _submit() async {
    if (_isSaving) return;

    final Map<String, dynamic> payload = {};
    final Map<String, double> measurements = {};
    bool hasAny = _beforePhoto != null || _afterPhoto != null;

    for (final spec in kBodyCompCoreFields) {
      final raw = _coreCtrls[spec.key]!.text.trim();
      if (raw.isEmpty) continue;
      final parsed = double.tryParse(raw);
      if (parsed == null || parsed.isNaN || !parsed.isFinite || parsed < 0) {
        setState(() {
          _errorMessage = 'Please enter a valid number for ${spec.label}.';
        });
        return;
      }
      payload[spec.key] = parsed;
      hasAny = true;
    }

    for (final spec in kBodyMeasurementFields) {
      final raw = _measCtrls[spec.key]!.text.trim();
      if (raw.isEmpty) continue;
      final parsed = double.tryParse(raw);
      if (parsed == null || parsed.isNaN || !parsed.isFinite || parsed < 0) {
        setState(() {
          _errorMessage = 'Please enter a valid number for ${spec.label}.';
        });
        return;
      }
      measurements[spec.key] = parsed;
      hasAny = true;
    }

    if (!hasAny) {
      setState(() => _errorMessage = 'Please enter at least one value');
      return;
    }

    payload['measurements'] = measurements;

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      Map<String, dynamic>? responseMap;
      if (widget.onSaveBodyComposition != null) {
        final callbackPayload = <String, dynamic>{
          ...payload,
          if (_beforePhoto != null) 'beforePhotoPath': _beforePhoto!.path,
          if (_afterPhoto != null) 'afterPhotoPath': _afterPhoto!.path,
        };
        responseMap = await widget.onSaveBodyComposition!(
          callbackPayload,
          compositionId: _isEditing ? widget.initialEntry!.id : null,
        );
      } else {
        final formMap = <String, dynamic>{};
        payload.forEach((key, value) {
          if (key == 'measurements') {
            formMap[key] = jsonEncode(value);
          } else {
            formMap[key] = value.toString();
          }
        });
        if (_beforePhoto != null) {
          formMap['beforePhoto'] = await MultipartFile.fromFile(
            _beforePhoto!.path,
            filename: _beforePhoto!.name,
          );
        }
        if (_afterPhoto != null) {
          formMap['afterPhoto'] = await MultipartFile.fromFile(
            _afterPhoto!.path,
            filename: _afterPhoto!.name,
          );
        }
        final formData = FormData.fromMap(formMap);
        final res = _isEditing
            ? await ApiService.putFormData(
                ApiConstants.nutraMemberBodyCompositionUpdate(
                  widget.initialEntry!.id,
                ),
                formData: formData,
              )
            : await ApiService.postFormData(
                ApiConstants.nutraMemberBodyComposition,
                formData: formData,
              );
        if (res.data is Map) {
          responseMap = Map<String, dynamic>.from(res.data as Map);
        }
      }

      if (responseMap != null && responseMap['success'] == false) {
        throw Exception(
          responseMap['message']?.toString() ?? 'Error saving composition',
        );
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: HealthTheme.forestGreen,
            content: Text(
              _isEditing
                  ? 'Body composition updated!'
                  : 'Body composition recorded!',
            ),
          ),
        );
      Navigator.of(context).pop(true);
    } on DioException catch (e) {
      if (!mounted) return;
      final msg = (e.response?.data is Map)
          ? e.response!.data['message']?.toString()
          : null;
      setState(() {
        _isSaving = false;
        _errorMessage = msg ?? 'Error saving composition';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final parentMq = MediaQuery.of(context);
    final effectiveTextScale =
        GlobalTextScaleScope.isActive(context) || widget.textScale == 1.0
        ? parentMq.textScaler
        : TextScaler.linear(widget.textScale);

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
            onPressed: () => Navigator.of(context).pop(false),
          ),
          title: Text(
            _isEditing ? 'Edit Composition Entry' : 'New Composition Entry',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 18,
            ),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
          children: [
            Text(
              _isEditing
                  ? 'Update the saved values, then save your changes.'
                  : 'Fill only the values you want to track today.',
              style: const TextStyle(
                fontSize: 14,
                color: HealthTheme.mutedText,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 14),

            // Core Composition Card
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
                    'Body Metrics',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: HealthTheme.darkGreenText,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildTwoColumnFields(kBodyCompCoreFields, _coreCtrls),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Body Measurements (cm) Card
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
                  const Row(
                    children: [
                      Icon(
                        Icons.straighten_rounded,
                        size: 18,
                        color: HealthTheme.forestGreen,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Body Measurements (cm)',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: HealthTheme.darkGreenText,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _buildTwoColumnFields(kBodyMeasurementFields, _measCtrls),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Progress Photos Card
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
                    'Progress Photos (Optional)',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: HealthTheme.darkGreenText,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _photoPickerCard(
                          label: 'Before Photo',
                          file: _beforePhoto,
                          existingUrl:
                              widget.initialEntry?.beforePhotoUrl ?? '',
                          onTap: () => _pickPhoto(isBefore: true),
                          onClear: _beforePhoto != null
                              ? () => setState(() => _beforePhoto = null)
                              : null,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _photoPickerCard(
                          label: 'After Photo',
                          file: _afterPhoto,
                          existingUrl: widget.initialEntry?.afterPhotoUrl ?? '',
                          onTap: () => _pickPhoto(isBefore: false),
                          onClear: _afterPhoto != null
                              ? () => setState(() => _afterPhoto = null)
                              : null,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            if (_errorMessage != null) ...[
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
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: HealthTheme.errorText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isSaving ? null : _submit,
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
                icon: _isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.save_rounded, size: 19),
                label: Text(
                  _isSaving
                      ? 'Saving...'
                      : (_isEditing ? 'Update Entry' : 'Save Entry'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTwoColumnFields(
    List<BodyCompMetricSpec> specs,
    Map<String, TextEditingController> ctrls,
  ) {
    final rows = <Widget>[];
    for (int i = 0; i < specs.length; i += 2) {
      final left = specs[i];
      final right = i + 1 < specs.length ? specs[i + 1] : null;
      rows.add(
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _numericField(left, ctrls[left.key]!)),
              const SizedBox(width: 10),
              Expanded(
                child: right != null
                    ? _numericField(right, ctrls[right.key]!)
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      );
    }
    return Column(children: rows);
  }

  Widget _numericField(
    BodyCompMetricSpec spec,
    TextEditingController controller,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${spec.label} (${spec.unit})',
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: HealthTheme.mutedText,
          ),
        ),
        const SizedBox(height: 5),
        TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
          ],
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: HealthTheme.darkGreenText,
          ),
          decoration: InputDecoration(
            hintText: spec.hint,
            hintStyle: TextStyle(
              color: HealthTheme.mutedText.withValues(alpha: 0.5),
              fontWeight: FontWeight.w500,
            ),
            filled: true,
            fillColor: HealthTheme.warmIvory,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 11,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(11),
              borderSide: const BorderSide(color: HealthTheme.cardBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(11),
              borderSide: const BorderSide(color: HealthTheme.cardBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(11),
              borderSide: const BorderSide(
                color: HealthTheme.forestGreen,
                width: 1.5,
              ),
            ),
          ),
          onChanged: (_) {
            if (_errorMessage != null) {
              setState(() => _errorMessage = null);
            }
          },
        ),
      ],
    );
  }

  Widget _photoPickerCard({
    required String label,
    required XFile? file,
    required String existingUrl,
    required VoidCallback onTap,
    VoidCallback? onClear,
  }) {
    final bool hasLocal = file != null;
    final bool hasExisting = existingUrl.isNotEmpty;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: HealthTheme.warmIvory,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: hasLocal ? HealthTheme.forestGreen : HealthTheme.cardBorder,
          ),
        ),
        child: Column(
          children: [
            if (hasLocal && !kIsWeb)
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.file(
                  File(file.path),
                  height: 70,
                  width: double.infinity,
                  fit: BoxFit.cover,
                ),
              )
            else
              Icon(
                hasExisting
                    ? Icons.check_circle_outline_rounded
                    : Icons.add_a_photo_outlined,
                size: 26,
                color: HealthTheme.forestGreen,
              ),
            const SizedBox(height: 6),
            Text(
              hasLocal
                  ? file.name
                  : (hasExisting ? '$label saved' : 'Upload $label'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: HealthTheme.darkGreenText,
              ),
            ),
            if (onClear != null) ...[
              const SizedBox(height: 4),
              GestureDetector(
                onTap: onClear,
                child: const Text(
                  'Remove',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: HealthTheme.errorText,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
