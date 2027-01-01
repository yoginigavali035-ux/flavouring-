import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../core/constants/api_constants.dart';
import '../../core/services/api_service.dart';
import '../../core/services/device_downloads.dart';
import 'nutra_letterhead.dart';

/// The meal plan PDF, built on the phone exactly as the web builds it
/// (`buildMealPlanPdf` in `NutraPlanList.jsx`), on the clinic's letterhead.
///
/// * Letterhead image uploaded in Branding: drawn behind every page, with the
///   date and member name under its printed header and the footer text at
///   the bottom.
/// * No letterhead: content only, inset by the Branding top and bottom space,
///   for paper that already carries the letterhead.
///
/// Page 1 has the title, the targets, the instructions and the member's
/// details; the meals start on page 2, one table per day.
class MealPlanPdf {
  static const double _pageW = 210;
  static const double _pageH = 297;
  static const double _contentX = 16;
  static const double _contentW = _pageW - (_contentX * 2);

  /// Left and right edge of the content: the web draws at contentX + 2.
  static const double _sideMm = _contentX + 2;
  static const double _innerW = _contentW - 4;

  static const PdfColor _slate500 = PdfColor.fromInt(0xFF64748B);
  static const PdfColor _ink = PdfColor.fromInt(0xFF0F172A);
  static const PdfColor _slate600 = PdfColor.fromInt(0xFF475569);
  static const PdfColor _orange = PdfColor.fromInt(0xFFEA580C);
  static const PdfColor _gridLine = PdfColor.fromInt(0xFFE2E8F0);
  static const PdfColor _blueLine = PdfColor.fromInt(0xFFDBEAFE);
  static const PdfColor _boxBorder = PdfColor.fromInt(0xFFBFDBFE);
  static const PdfColor _boxFill = PdfColor.fromInt(0xFFF8FAFC);
  static const PdfColor _darkHead = PdfColor.fromInt(0xFF161C24);
  static const PdfColor _stripe = PdfColor.fromInt(0xFFFAFCFF);
  static const PdfColor _altFill = PdfColor.fromInt(0xFFFFFCF5);

  // ---------------------------------------------------------------------------
  // Values written the way JavaScript writes them, so the text matches.

  static String _s(dynamic v) => (v ?? '').toString();

  static bool _truthy(dynamic v) => jsTruthy(v);
  static dynamic _or(List<dynamic> values) => jsOr(values);
  static String _js(dynamic v) => jsString(v);

  /// `Number(v)`.
  static num _number(dynamic v) {
    if (v == null) return 0;
    if (v is num) return v;
    if (v is bool) return v ? 1 : 0;
    final t = v.toString().trim();
    if (t.isEmpty) return 0;
    return num.tryParse(t) ?? double.nan;
  }

  /// `Number(v || 0).toFixed(1).replace(/\.0$/, '')`.
  static String _macro(dynamic v) {
    final n = _number(_or([v, 0]));
    if (n.isNaN) return 'NaN';
    return n.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
  }

  static num _itemMacro(Map item, String key) {
    final macros = item['macros'] is Map ? item['macros'] as Map : const {};
    final n = _number(item[key] ?? macros[key] ?? 0);
    return (n.isNaN || n == 0) ? 0 : n;
  }

  /// The first value that is a positive number, else 0.
  static num _preferred(List<dynamic> values) {
    for (final v in values) {
      final n = _number(v);
      if (!n.isNaN && n.isFinite && n > 0) return n;
    }
    return 0;
  }

  static String _date(dynamic v) => jsDateGb(v);
  static String _ddmmyyyy(DateTime d) => ddmmyyyy(d);

  static const Map<String, String> _goalLabels = {
    'weight_loss': 'Weight Loss',
    'weight_gain': 'Weight Gain',
    'muscle_building': 'Muscle Building',
    'general_health': 'General Fitness',
  };

  static String _goal(dynamic goal) {
    final g = _s(goal);
    if (g.isEmpty) return '';
    if (_goalLabels.containsKey(g)) return _goalLabels[g]!;
    return g.replaceAll('_', ' ').replaceAllMapped(
          RegExp(r'\b\w'),
          (m) => m.group(0)!.toUpperCase(),
        );
  }

  // ---------------------------------------------------------------------------
  // Meals in time order, as the web's mealPlanTime.js sorts them.

  static const Map<String, int> _mealTypeOrder = {
    'breakfast': 1,
    'prebreakfast': 2,
    'pre_workout': 2,
    'preworkout': 2,
    'snack': 3,
    'lunch': 4,
    'post_workout': 5,
    'postworkout': 5,
    'dinner': 6,
  };

  static String _mealTypeKey(dynamic v) =>
      _s(v).trim().toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');

  @visibleForTesting
  static double mealTimeToMinutes(dynamic time) {
    final value = _s(time).trim().toLowerCase();
    if (value.isEmpty) return double.infinity;
    final ampm = RegExp(r'^(\d{1,2})(?::(\d{2}))?\s*(am|pm)$').firstMatch(value);
    if (ampm != null) {
      var hours = int.parse(ampm.group(1)!);
      final minutes = int.parse(ampm.group(2) ?? '0');
      if (hours == 12) hours = 0;
      if (ampm.group(3) == 'pm') hours += 12;
      return (hours * 60 + minutes).toDouble();
    }
    final hhmm = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(value);
    if (hhmm == null) return double.infinity;
    return (int.parse(hhmm.group(1)!) * 60 + int.parse(hhmm.group(2)!)).toDouble();
  }

  static List<Map> _sortedMeals(dynamic meals) {
    final list = (meals is List ? meals : const [])
        .map((m) => m is Map ? m : const <String, dynamic>{})
        .toList();
    final indexed = List.generate(list.length, (i) => MapEntry(i, list[i]));
    indexed.sort((a, b) {
      final ta = mealTimeToMinutes(a.value['time']);
      final tb = mealTimeToMinutes(b.value['time']);
      if (ta != tb) return ta.compareTo(tb);
      final ka = _mealTypeKey(a.value['mealType']);
      final kb = _mealTypeKey(b.value['mealType']);
      final oa = _mealTypeOrder[ka] ?? 99;
      final ob = _mealTypeOrder[kb] ?? 99;
      if (oa != ob) return oa - ob;
      final byName = ka.compareTo(kb);
      return byName != 0 ? byName : a.key - b.key;
    });
    return indexed.map((e) => e.value).toList();
  }

  static const List<String> _dayOrder = [
    'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday',
    'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun', 'All Days',
  ];

  /// Day label to its meals: `dailyMeals` for a plan with different meals
  /// each day, otherwise every meal under "All Days".
  @visibleForTesting
  static Map<String, List<Map>> mealsByDay(Map plan) {
    final grouped = <String, List<Map>>{};
    if (plan['sameMealsForAllDays'] == false && plan['dailyMeals'] is Map) {
      (plan['dailyMeals'] as Map).forEach((day, meals) {
        for (final meal in _sortedMeals(meals)) {
          grouped.putIfAbsent(day.toString(), () => []).add(meal);
        }
      });
    } else {
      for (final meal in _sortedMeals(plan['meals'])) {
        grouped.putIfAbsent('All Days', () => []).add(meal);
      }
    }
    int order(String day) =>
        _dayOrder.indexWhere((d) => day.startsWith(d) || d.startsWith(day));
    final days = grouped.keys.toList()
      ..sort((a, b) {
        final ia = order(a), ib = order(b);
        if (ia == -1 && ib == -1) return a.compareTo(b);
        if (ia == -1) return 1;
        if (ib == -1) return -1;
        return ia - ib;
      });
    return {for (final d in days) d: grouped[d]!};
  }

  // ---------------------------------------------------------------------------

  static Future<pw.ThemeData?> _theme() => nutraPdfTheme();

  static pw.TextStyle _style(double size, PdfColor color,
          {bool bold = false, bool italic = false}) =>
      pw.TextStyle(
        fontSize: size,
        color: color,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        fontStyle: italic ? pw.FontStyle.italic : pw.FontStyle.normal,
      );

  /// Builds the PDF. [memberName] and [memberDetails] default to the plan's
  /// own, as on the web. [branding] is read from the server when not given.
  static Future<Uint8List> build(
    Map plan, {
    String? memberName,
    Map? memberDetails,
    NutraBranding? branding,
  }) async {
    final brand = branding ?? await NutraBranding.load();
    final primary = brand.primaryColor;
    final hasLetterhead = brand.hasLetterhead;
    final layout = brand.letterheadLayout;

    // Where the content may go, in mm: the same sums as the web.
    final headerGapTop = hasLetterhead && layout != null && layout.headerBottom != 0
        ? layout.headerBottom + 18
        : null;
    final preTopMm = math.max(0.0, brand.letterheadTopMm);
    final preBottomMm = math.max(0.0, brand.letterheadBottomMm);
    final double contentTop = hasLetterhead
        ? math.max(46.0, math.min(58.0, math.max(headerGapTop ?? 50, layout?.contentTop ?? 50)))
        : preTopMm;
    final double contentBottom = hasLetterhead
        ? math.min(_pageH - 14, math.max(_pageH - 34, layout != null ? layout.contentBottom + 3 : _pageH - 18))
        : _pageH - preBottomMm;
    final pageInnerBottom = contentBottom - 6;
    final headerBottom = hasLetterhead && layout != null && layout.headerBottom != 0 ? layout.headerBottom : null;
    final hasFormFields = headerBottom != null && (contentTop - headerBottom) > 8;

    // Text starts 6 mm below contentTop; the web's first line sits at +14.
    final topMarginMm = contentTop + 6;
    if (pageInnerBottom - topMarginMm < 90) {
      throw Exception(
        'The letterhead top and bottom space leave too little room for the plan. '
        'Reduce them in Settings > Branding.',
      );
    }

    final name = _s(_or([memberName, plan['clientName'], plan['memberName'], '']));
    final rawDetails = memberDetails ?? plan['memberDetails'];
    final details = rawDetails is Map ? rawDetails : null;

    final title = _s(_or([plan['name'], 'Meal Plan']));
    final description = _truthy(plan['description']) && plan['description'] != 'No directive details.'
        ? _s(plan['description'])
        : '';
    final goalLabel = _goal(plan['goal']).isNotEmpty ? _goal(plan['goal']) : 'Not set';
    final activeDays = plan['activeDays'] is List && (plan['activeDays'] as List).isNotEmpty
        ? (plan['activeDays'] as List).map(_js).join(', ')
        : 'All days';
    final daysPerWeek = _or([plan['durationDaysPerWeek'], 7]);
    final totalDays = _or([plan['durationNumberOfDays'], plan['durationNumberOfWeeks'], 28]);
    final protein = _preferred([plan['calculatedProtein'], plan['targetProtein']]);
    final carbs = _preferred([plan['calculatedCarbs'], plan['targetCarbs']]);
    final fats = _preferred([plan['calculatedFats'], plan['targetFats']]);
    final byDay = mealsByDay(plan);
    final today = _ddmmyyyy(DateTime.now());

    final metricsMode = _s(_or([plan['metricsDisplay'], brand.mealPlanMetricsDisplay, 'both']));
    final showCalories = metricsMode == 'both' || metricsMode == 'calories_only';
    final showProtein = metricsMode == 'both' || metricsMode == 'protein_only';

    final body = <pw.Widget>[];

    // Title and date: the web's title baseline is 14 mm below contentTop.
    body.add(pw.SizedBox(
      height: mmToPt(21),
      child: pw.Stack(overflow: pw.Overflow.visible, children: [
        textAtBaseline(
          title.toUpperCase(),
          baselineMm: 8,
          leftMm: 0,
          widthMm: _innerW,
          align: pw.TextAlign.center,
          style: _style(hasLetterhead ? 17 : 20, primary, bold: true),
        ),
        textAtBaseline(
          'Generated on $today',
          baselineMm: 14,
          leftMm: 0,
          widthMm: _innerW,
          align: pw.TextAlign.center,
          style: _style(9.5, _slate500),
        ),
      ]),
    ));

    // The targets box.
    const lineH = 5.3;
    pw.Widget metric(double leftMm, String label, String value, int row, {double? widthMm}) {
      return pw.Positioned(
        left: mmToPt(leftMm),
        top: mmToPt(7 + row * lineH - helveticaAscentMm(10, bold: true)),
        child: pw.SizedBox(
          width: widthMm == null ? null : mmToPt(widthMm),
          child: pw.RichText(
            text: pw.TextSpan(children: [
              pw.TextSpan(text: '$label ', style: _style(10, primary, bold: true)),
              pw.TextSpan(text: value, style: _style(10, _ink)),
            ]),
          ),
        ),
      );
    }

    final leftMetrics = <List<String>>[
      if (showCalories) ['Calories:', '${_js(_number(_or([plan['targetCalories'], 0])))} kcal'],
      if (showProtein) ['Protein:', '${_macro(protein)} g'],
      if (metricsMode == 'both') ['Carbs:', '${_macro(carbs)} g'],
      if (metricsMode == 'both') ['Fats:', '${_macro(fats)} g'],
      ['Goal:', goalLabel],
    ];
    // The web's x positions, measured from the content edge.
    const leftX = _contentX + 8 - _sideMm;
    const rightX = _contentX + (_contentW / 2) + 2 - _sideMm;
    body.add(pw.Container(
      height: mmToPt(28 + lineH),
      decoration: hasLetterhead
          ? null
          : pw.BoxDecoration(
              color: _boxFill,
              border: pw.Border.all(color: _boxBorder, width: mmToPt(0.2)),
              borderRadius: pw.BorderRadius.circular(mmToPt(4)),
            ),
      child: pw.Stack(overflow: pw.Overflow.visible, children: [
        for (var i = 0; i < leftMetrics.length; i++)
          metric(leftX, leftMetrics[i][0], leftMetrics[i][1], i, widthMm: rightX - leftX - 2),
        metric(rightX, 'Water Target:', '${_js(_number(_or([plan['targetWater'], 3])))} L', 0,
            widthMm: _innerW - rightX),
        metric(rightX, 'Schedule:', '${_js(daysPerWeek)} days/week', 1, widthMm: _innerW - rightX),
        metric(rightX, 'Duration:', '${_js(totalDays)} days', 2, widthMm: _innerW - rightX),
        metric(rightX, 'Active Days:', activeDays, 3, widthMm: _innerW - rightX),
      ]),
    ));

    // From here each block starts 6 mm above its first baseline, which is the
    // gap the web leaves after the box, the instructions and the details.
    if (description.isNotEmpty) {
      final descStyle = _style(9.6, _slate600);
      final lineSpacing = mmToPt(4.1) - (9.6 * 1.156);
      body.add(pw.SizedBox(
        height: mmToPt(10.5) - 9.6 * 0.931,
        child: pw.Stack(overflow: pw.Overflow.visible, children: [
          textAtBaseline('INSTRUCTIONS', baselineMm: 6, leftMm: 0, style: _style(11, _ink, bold: true)),
        ]),
      ));
      body.add(pw.Padding(
        padding: pw.EdgeInsets.only(right: mmToPt(2)),
        child: pw.Text(description, style: descStyle.copyWith(lineSpacing: lineSpacing)),
      ));
      body.add(pw.SizedBox(height: mmToPt(2.1) - 9.6 * 0.225));
    }

    if (_truthy(details?['name']) || name.isNotEmpty) {
      body.add(_memberDetails(details ?? const {}, name, primary, hasLetterhead));
    }

    if (byDay.isEmpty) {
      body.add(pw.SizedBox(
        height: mmToPt(8),
        child: pw.Stack(overflow: pw.Overflow.visible, children: [
          textAtBaseline('No meal items available to export.',
              baselineMm: 6, leftMm: 0, style: _style(10, _slate500, italic: true)),
        ]),
      ));
    } else {
      // The meals start on a new page, as on the web.
      body.add(pw.NewPage());
      body.add(pw.SizedBox(height: mmToPt(4)));
      byDay.forEach((day, meals) {
        body.add(pw.SizedBox(
          height: mmToPt(10),
          child: pw.Stack(overflow: pw.Overflow.visible, children: [
            textAtBaseline(day.toUpperCase(),
                baselineMm: 5.4, leftMm: 0, style: _style(10.4, primary, bold: true)),
          ]),
        ));
        body.add(_dayTable(meals, primary, hasLetterhead));
        body.add(pw.SizedBox(height: mmToPt(5)));
      });
    }

    final format = PdfPageFormat.a4.copyWith(
      marginLeft: mmToPt(_sideMm),
      marginRight: mmToPt(_sideMm),
      marginTop: mmToPt(topMarginMm),
      marginBottom: mmToPt(_pageH - pageInnerBottom),
    );

    final theme = await _theme();
    final doc = pw.Document(theme: theme);
    doc.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          pageFormat: format,
          theme: theme,
          buildBackground: hasLetterhead ? (ctx) => letterheadBackground(brand) : null,
          buildForeground: (ctx) => pw.FullPage(
            ignoreMargins: true,
            child: pw.Stack(overflow: pw.Overflow.visible, children: [
              textAtBaseline(
                'Page ${ctx.pageNumber}',
                baselineMm: math.max(4, contentTop - 3),
                rightMm: _contentX,
                style: _style(10, _slate500),
              ),
              // The footer text belongs with the letterhead image: stationery
              // that is already printed has its own footer.
              if (hasLetterhead && brand.footerText.isNotEmpty)
                textAtBaseline(
                  brand.footerText,
                  baselineMm: _pageH - 7,
                  leftMm: 18,
                  widthMm: _pageW - 36,
                  align: pw.TextAlign.center,
                  style: _style(8.5, _slate500),
                ),
              if (hasFormFields && ctx.pageNumber == 1) ...[
                textAtBaseline(
                  today,
                  baselineMm: headerBottom + 4,
                  rightMm: _contentX + 2,
                  style: _style(10.5, _ink),
                ),
                if (name.isNotEmpty)
                  textAtBaseline(
                    name,
                    baselineMm: headerBottom + 11,
                    leftMm: _contentX + 4,
                    style: _style(10.5, _ink, bold: true),
                  ),
              ],
            ]),
          ),
        ),
        build: (ctx) => body,
      ),
    );

    return doc.save();
  }

  /// "MEMBER DETAILS" with the same rows as the web.
  static pw.Widget _memberDetails(Map details, String memberName, PdfColor primary, bool hasLetterhead) {
    String or(dynamic v, String fallback) => _truthy(v) ? _js(v) : fallback;
    String withUnit(dynamic v, String unit) => v != null ? '${_js(v)} $unit' : '-';
    String date(dynamic v) => _truthy(v) ? _date(v) : '-';

    final rows = <List<String>>[
      ['Name', or(_or([details['name'], memberName, null]), '-'), 'Email', or(details['email'], '-')],
      ['Phone', or(details['phone'], '-'), 'Age', withUnit(details['age'], 'yrs')],
      ['Gender', or(details['gender'], '-'), 'Date of Birth', date(details['dateOfBirth'])],
      ['Height', withUnit(details['height'], 'cm'), 'Current Weight', withUnit(details['weight'], 'kg')],
      ['Fitness Goal', or(details['fitnessGoals'], '-'), 'Plan', or(details['membershipPlan'], '-')],
      ['Plan Start', date(details['startDate']), 'Plan End', date(details['endDate'])],
      ['Medical Conditions', or(details['medicalConditions'], 'None'), '', ''],
    ];

    pw.Widget cell(String text, {bool bold = false, PdfColor color = _ink}) => pw.Padding(
          padding: pw.EdgeInsets.all(mmToPt(2.3)),
          child: pw.Text(text, style: _style(9.1, color, bold: bold)),
        );

    // Not split across pages: the web moves the whole block to a new page
    // when it is near the bottom.
    return pw.Container(
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            height: mmToPt(11),
            child: pw.Stack(overflow: pw.Overflow.visible, children: [
              textAtBaseline('MEMBER DETAILS', baselineMm: 6, leftMm: 0, style: _style(11.5, _ink, bold: true)),
              pw.Positioned(
                left: 0,
                top: mmToPt(7.5),
                child: pw.Container(width: mmToPt(32), height: mmToPt(0.25), color: primary),
              ),
            ]),
          ),
          pw.Table(
            border: pw.TableBorder.all(color: _blueLine, width: mmToPt(0.12)),
            defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
            columnWidths: {
              0: pw.FixedColumnWidth(mmToPt(32)),
              1: pw.FixedColumnWidth(mmToPt(55)),
              2: pw.FixedColumnWidth(mmToPt(32)),
              3: pw.FixedColumnWidth(mmToPt(55)),
            },
            children: [
              pw.TableRow(
                decoration: hasLetterhead ? null : const pw.BoxDecoration(color: _boxFill),
                children: [for (final h in const ['Field', 'Value', 'Field', 'Value']) cell(h, bold: true, color: primary)],
              ),
              for (final row in rows)
                pw.TableRow(children: [
                  for (var c = 0; c < row.length; c++) cell(row[c], bold: c == 0 || c == 2),
                ]),
            ],
          ),
        ],
      ),
    );
  }

  /// One day's meals: Meal, Time, Item, Qty, Kcal, Protein, Carbs, Fats,
  /// Notes. A food's alternatives follow it as "or ..." in orange italics.
  static pw.Widget _dayTable(List<Map> meals, PdfColor primary, bool hasLetterhead) {
    final rows = <List<String>>[];
    final alternativeRows = <int>{};

    for (final meal in meals) {
      final mealName = _s(_or([meal['mealType'], meal['title'], 'Meal']));
      final mealTime = _s(_or([meal['time'], '--:--']));
      final items = meal['items'] is List && (meal['items'] as List).isNotEmpty
          ? (meal['items'] as List).map((i) => i is Map ? i : const {}).toList()
          : const [<String, dynamic>{}];
      for (var i = 0; i < items.length; i++) {
        final item = items[i];
        rows.add([
          i == 0 ? mealName : '',
          i == 0 ? mealTime : '',
          _s(_or([item['name'], '--'])),
          _js(item['quantity'] ?? '--'),
          _js(item['calories'] ?? 0),
          '${_macro(_itemMacro(item, 'protein'))} g',
          '${_macro(_itemMacro(item, 'carbs'))} g',
          '${_macro(_itemMacro(item, 'fats'))} g',
          _s(_or([item['notes'], '--'])),
        ]);
        final alternatives = item['alternatives'] is List ? item['alternatives'] as List : const [];
        for (final a in alternatives) {
          final alt = a is Map ? a : const {};
          alternativeRows.add(rows.length);
          rows.add([
            '',
            '',
            'or ${_s(_or([alt['name'], '--']))}',
            _js(alt['quantity'] ?? '--'),
            _js(alt['calories'] ?? 0),
            '${_macro(_itemMacro(alt, 'protein'))} g',
            '${_macro(_itemMacro(alt, 'carbs'))} g',
            '${_macro(_itemMacro(alt, 'fats'))} g',
            _s(_or([alt['notes'], '--'])),
          ]);
        }
      }
    }

    const widthsMm = [21.0, 12.0, 44.0, 17.0, 13.0, 16.0, 14.0, 13.0, 24.0];
    const centred = {1, 3, 4, 5, 6, 7};
    const bold = {0, 2};

    pw.Widget cell(int column, String text, pw.TextStyle style, double paddingMm) => pw.Padding(
          padding: pw.EdgeInsets.all(mmToPt(paddingMm)),
          child: pw.Text(
            text,
            style: style,
            textAlign: centred.contains(column) ? pw.TextAlign.center : pw.TextAlign.left,
          ),
        );

    const headers = ['Meal', 'Time', 'Item', 'Qty', 'Kcal', 'Protein', 'Carbs', 'Fats', 'Notes'];
    return pw.Table(
      border: pw.TableBorder.all(color: _gridLine, width: mmToPt(0.15)),
      defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
      columnWidths: {
        for (var i = 0; i < widthsMm.length; i++) i: pw.FixedColumnWidth(mmToPt(widthsMm[i])),
      },
      children: [
        pw.TableRow(
          repeat: true,
          decoration: hasLetterhead ? null : const pw.BoxDecoration(color: _darkHead),
          children: [
            for (var c = 0; c < headers.length; c++)
              cell(c, headers[c], _style(8.2, hasLetterhead ? primary : PdfColors.white, bold: true), 1.9),
          ],
        ),
        for (var r = 0; r < rows.length; r++)
          pw.TableRow(
            decoration: hasLetterhead
                ? null
                : pw.BoxDecoration(
                    color: alternativeRows.contains(r) ? _altFill : (r.isEven ? _stripe : null),
                  ),
            children: [
              for (var c = 0; c < rows[r].length; c++)
                cell(
                  c,
                  rows[r][c],
                  alternativeRows.contains(r)
                      ? _style(7.6, _orange, bold: c == 2, italic: true)
                      : _style(8.3, _ink, bold: bold.contains(c)),
                  1.8,
                ),
            ],
          ),
      ],
    );
  }

  /// "Plan Name.pdf" or "Plan Name - Member Name.pdf".
  static String fileNameFor(Map plan, {String? memberName}) {
    final plan0 = _s(plan['name']).trim();
    final member = _s(memberName).trim();
    return DeviceDownloads.safeFileName(
      '${plan0.isEmpty ? 'Meal Plan' : plan0}${member.isNotEmpty ? ' - $member' : ''}',
    );
  }

  /// Opens the share sheet (kept for explicit "Share" use only).
  static Future<void> share(Map plan) async {
    final bytes = await build(plan);
    await Printing.sharePdf(bytes: bytes, filename: fileNameFor(plan));
  }

  /// Fetches the PDF the server generates.
  static Future<Uint8List> fetchServerPdf(
    Map plan, {
    required bool isTrainer,
    String? memberName,
    String? memberEmail,
  }) async {
    final id = (plan['_id'] ?? plan['id'])?.toString();
    if (id == null || id.isEmpty) {
      throw Exception('Meal plan is missing an id');
    }
    final endpoint = isTrainer
        ? ApiConstants.nutraTrainerPlanDownloadPdf(id)
        : ApiConstants.nutraAdminPlanDownloadPdf(id);

    late final Response<List<int>> res;
    try {
      res = await ApiService.download(endpoint, queryParams: {
        'module': 'nutra',
        if (memberName != null && memberName.trim().isNotEmpty) 'memberName': memberName.trim(),
        if (memberEmail != null && memberEmail.trim().isNotEmpty) 'memberEmail': memberEmail.trim(),
      });
    } on DioException catch (e) {
      final raw = e.response?.data;
      String? serverMessage;
      if (raw is List<int>) {
        try {
          final decoded = jsonDecode(utf8.decode(raw));
          if (decoded is Map) {
            serverMessage = (decoded['message'] ?? decoded['error'])?.toString();
          }
        } catch (_) {}
      }
      if (serverMessage != null && serverMessage.isNotEmpty) {
        throw Exception('Server error: $serverMessage');
      }
      rethrow;
    }

    final bytes = Uint8List.fromList(res.data ?? []);
    if (bytes.isEmpty) throw Exception('Server returned empty PDF');
    return bytes;
  }

  /// Downloads the server PDF straight to the device's Downloads folder.
  static Future<SavedDownload> downloadServerPdf(
    Map plan, {
    required bool isTrainer,
    String? memberName,
    String? memberEmail,
  }) async {
    final bytes = await fetchServerPdf(
      plan,
      isTrainer: isTrainer,
      memberName: memberName,
      memberEmail: memberEmail,
    );
    return DeviceDownloads.save(bytes, fileNameFor(plan, memberName: memberName));
  }

  /// The web's order: build the PDF here first, and use the server's PDF only
  /// when that fails. Saves to the device; nothing is opened.
  static Future<SavedDownload> downloadWithFallback(
    Map plan, {
    bool isTrainer = false,
    String? memberName,
    String? memberEmail,
    Map? memberDetails,
  }) async {
    // A plan from a list without its meals is printed by the server, which
    // reads the meals itself.
    final hasMeals = (plan['meals'] is List && (plan['meals'] as List).isNotEmpty) ||
        (plan['dailyMeals'] is Map && (plan['dailyMeals'] as Map).isNotEmpty);

    Uint8List? bytes;
    if (hasMeals) {
      try {
        bytes = await build(plan, memberName: memberName, memberDetails: memberDetails);
      } catch (e) {
        debugPrint('[MealPlanPdf] local generation failed, falling back to server: $e');
      }
    }
    bytes ??= await fetchServerPdf(
      plan,
      isTrainer: isTrainer,
      memberName: memberName,
      memberEmail: memberEmail,
    );
    return DeviceDownloads.save(bytes, fileNameFor(plan, memberName: memberName));
  }
}
