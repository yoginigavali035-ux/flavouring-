import 'package:nutraite/core/brand/brand.dart';
import 'package:excel/excel.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'reports_calc.dart';

/// Excel & PDF exports for Monthly and Revenue reports.
const String kXlsxMime =
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
const String kPdfMime = 'application/pdf';

String monthlyExportFileName(DateTime month) =>
    'Nutra_Monthly_Report_${DateFormat('yyyy-MM').format(month)}.xlsx';

String brandedMonthlyExportFileName(DateTime month) =>
    '${Brand.shortName}_Monthly_Report_${DateFormat('MMMM_yyyy').format(month)}.xlsx';

String revenueExportFileName(DateTime date, {required String extension}) =>
    '${Brand.shortName}_Finance_Report_${DateFormat('yyyy-MM-dd').format(date)}.$extension';

String _d(dynamic v) {
  final d = parseDate(v);
  return d == null ? '' : DateFormat('dd/MM/yyyy').format(d);
}

String _s(dynamic v, [String fallback = '']) {
  final s = (v ?? '').toString().trim();
  return s.isEmpty ? fallback : s;
}

List<Map> _maps(dynamic v) =>
    (v is List ? v : const []).whereType<Map>().toList();

bool _isInMonth(DateTime? d, DateTime? targetMonth) {
  if (targetMonth == null) return true;
  if (d == null) return false;
  return d.year == targetMonth.year && d.month == targetMonth.month;
}

/// Generates all sheets for the selected month's Excel workbook.
///
/// Includes the 4 core executive sheets (`Monthly Summary`, `Body Composition`,
/// `PDF Reports`, `Monthly Activity`) followed by detailed plan, registration,
/// and renewal breakdowns.
Map<String, List<List<Object>>> buildMonthlyExportSheets(
  Map<String, dynamic> data, {
  DateTime? month,
  List<Map<String, dynamic>> members = const [],
  Map<String, List<Map<String, dynamic>>> bodyHistories = const {},
}) {
  final popular = _maps(data['popularPlans']);
  final renewals = _maps(data['renewals']);
  final newMembers = _maps(data['newMembers']);
  final summaryStats = monthlySummary(data);

  // Filter Body Composition numeric logs and PDF reports for the selected month.
  final bodyCompRows = <List<Object>>[
    ['Member Name', 'Email', 'Report Date', 'Parameter', 'Value', 'Unit'],
  ];
  var monthlyNumericLogsCount = 0;

  final pdfReportRows = <List<Object>>[
    ['Member Name', 'Email', 'Report Name', 'Upload Date', 'PDF Reference / File'],
  ];
  var monthlyPdfReportsCount = 0;

  for (final member in members) {
    final mMap = Map<String, dynamic>.from(member);
    final mId = _s(mMap['_id'] ?? mMap['id']);
    final mName = _s(mMap['name'] ?? mMap['fullName'], 'Member');
    final mEmail = _s(mMap['email'], '-');

    final logs = bodyHistories[mId] ?? const <Map<String, dynamic>>[];
    for (final log in logs) {
      final recDate = parseDate(log['recordedAt'] ?? log['createdAt']);
      if (!_isInMonth(recDate, month)) continue;
      monthlyNumericLogsCount++;
      final dateStr = _d(recDate);

      var addedMetricForLog = false;
      for (final metric in kCoreMetrics) {
        final val = toDoubleOrNull(log[metric.key]);
        if (val != null) {
          addedMetricForLog = true;
          bodyCompRows.add([
            mName,
            mEmail,
            dateStr,
            metric.label,
            val,
            metric.unit,
          ]);
        }
      }
      final rawMeasurements = log['measurements'];
      if (rawMeasurements is Map) {
        for (final circ in kCircumferences) {
          final val = toDoubleOrNull(rawMeasurements[circ.key]);
          if (val != null) {
            addedMetricForLog = true;
            bodyCompRows.add([
              mName,
              mEmail,
              dateStr,
              circ.label,
              val,
              circ.unit,
            ]);
          }
        }
      }
      if (!addedMetricForLog) {
        bodyCompRows.add([mName, mEmail, dateStr, 'Body Composition Log', 0, '-']);
      }
    }

    final rawPdfs = mMap['bodyCompositionReports'];
    if (rawPdfs is List) {
      for (final r in rawPdfs.whereType<Map>()) {
        final upDate = parseDate(r['uploadedAt'] ?? r['createdAt']);
        if (!_isInMonth(upDate, month)) continue;
        monthlyPdfReportsCount++;
        final pdfName = _s(r['name'] ?? r['reportName'], 'Body Composition Report');
        final pdfUrl = _s(r['pdfUrl'] ?? r['url'], 'Uploaded');
        pdfReportRows.add([
          mName,
          mEmail,
          pdfName,
          _d(upDate),
          pdfUrl,
        ]);
      }
    }
  }

  // Monthly Activity sheet combining signups, renewals, and plan activity.
  final monthlyActivity = <List<Object>>[
    ['Activity Type', 'Member / Plan', 'Amount (INR)', 'Date', 'Notes'],
    for (final m in newMembers)
      [
        'New Registration',
        _s(m['name'], 'Member'),
        toNum(m['amount']),
        _d(m['date']),
        _s(m['plan'], 'Membership'),
      ],
    for (final r in renewals)
      for (final d in _maps(r['details']))
        [
          'Plan Renewal',
          _s(d['name'], 'Member'),
          toNum(d['amount']),
          _d(d['date']),
          _s(r['planName'], 'Membership Renewal'),
        ],
  ];

  final reportMonthLabel = month != null
      ? DateFormat('MMMM yyyy').format(month)
      : _s(data['month'], 'Selected Month');
  final totalMembersCount = members.isNotEmpty
      ? members.length
      : (data['allMembers'] is List ? (data['allMembers'] as List).length : newMembers.length);

  final monthlySummarySheet = <List<Object>>[
    ['Metric', 'Value', 'Notes'],
    ['Report Month & Year', reportMonthLabel, 'Selected period'],
    ['Total Members', totalMembersCount, 'Clinic member directory count'],
    ['Total Revenue (INR)', summaryStats.revenue, 'New + Renewal revenue'],
    ['New Registrations', summaryStats.newMembers, 'Joined during $reportMonthLabel'],
    ['New Registration Revenue (INR)', summaryStats.newRevenue, 'Registrations revenue'],
    ['Active Renewals', summaryStats.renewals, 'Renewed during $reportMonthLabel'],
    ['Renewal Revenue (INR)', summaryStats.renewalRevenue, 'Renewals revenue'],
    ['Total Numeric Logs', monthlyNumericLogsCount, 'Body composition entries recorded in month'],
    ['Total PDF Reports', monthlyPdfReportsCount, 'PDF reports uploaded in month'],
  ];

  // Member purchase strings per plan (new + renewal).
  final detail = <String, List<String>>{};
  for (final p in popular) {
    final key = _s(p['name'], 'Unknown Plan');
    for (final d in _maps(p['details'])) {
      (detail[key] ??= []).add(
        '${_s(d['name'], 'Member')} - Rs ${NumberFormat.decimalPattern('en_IN').format(toNum(d['amount']))}',
      );
    }
  }
  for (final r in renewals) {
    final key = _s(r['planName'], 'Unknown Plan');
    for (final d in _maps(r['details'])) {
      (detail[key] ??= []).add(
        '${_s(d['name'], 'Member')} - Rs ${NumberFormat.decimalPattern('en_IN').format(toNum(d['amount']))} (Renewal)',
      );
    }
  }
  String memberList(String plan) {
    final l = detail[plan] ?? const [];
    if (l.isEmpty) return '-';
    return [for (var i = 0; i < l.length; i++) '${i + 1}. ${l[i]}'].join('\n');
  }

  final renewalTotals = <String, (num, num)>{};
  for (final r in renewals) {
    final key = _s(r['planName'], 'Unknown Plan');
    final cur = renewalTotals[key] ?? (0, 0);
    renewalTotals[key] = (
      cur.$1 + toNum(r['count']),
      cur.$2 + toNum(r['revenue']),
    );
  }
  final popularNames = {for (final p in popular) _s(p['name'], 'Unknown Plan')};

  final summary = <List<Object>>[
    ['Plan Name', 'Total Count', 'Total Revenue (INR)', 'Member Purchase List'],
    for (final p in popular)
      [
        _s(p['name'], 'Unknown Plan'),
        toNum(p['count']) +
            (renewalTotals[_s(p['name'], 'Unknown Plan')]?.$1 ?? 0),
        toNum(p['revenue']) +
            (renewalTotals[_s(p['name'], 'Unknown Plan')]?.$2 ?? 0),
        memberList(_s(p['name'], 'Unknown Plan')),
      ],
    for (final e in renewalTotals.entries)
      if (!popularNames.contains(e.key))
        [e.key, e.value.$1, e.value.$2, memberList(e.key)],
  ];

  final planSales = <List<Object>>[
    ['Membership Plan', 'Member Name', 'Amount Paid (INR)', 'Purchase Date'],
    for (final p in popular)
      for (final d in _maps(p['details']))
        [
          _s(p['name'], 'Unknown Plan'),
          _s(d['name'], 'Member'),
          toNum(d['amount']),
          _d(d['date']),
        ],
  ];

  final purchases = <List<Object>>[
    [
      'Membership Plan',
      'Member Name',
      'Amount Paid (INR)',
      'Purchase Type',
      'Purchase Date',
    ],
    for (final p in popular)
      for (final d in _maps(p['details']))
        [
          _s(p['name'], 'Unknown Plan'),
          _s(d['name'], 'Member'),
          toNum(d['amount']),
          'New Registration',
          _d(d['date']),
        ],
    for (final r in renewals)
      for (final d in _maps(r['details']))
        [
          _s(r['planName'], 'Unknown Plan'),
          _s(d['name'], 'Member'),
          toNum(d['amount']),
          'Renewal/Installment',
          _d(d['date']),
        ],
  ];

  final totals = <String, List<num>>{}; // regCount, regAmt, renCount, renAmt
  for (final p in popular) {
    final t = totals[_s(p['name'], 'Unknown Plan')] ??= [0, 0, 0, 0];
    t[0] += toNum(p['count']);
    t[1] += toNum(p['revenue']);
  }
  for (final r in renewals) {
    final t = totals[_s(r['planName'], 'Unknown Plan')] ??= [0, 0, 0, 0];
    t[2] += toNum(r['count']);
    t[3] += toNum(r['revenue']);
  }
  final amountSummary = <List<Object>>[
    [
      'Membership Plan',
      'New Registrations Count',
      'New Registrations Amount (INR)',
      'Renewals Count',
      'Renewals Amount (INR)',
      'Total Purchases Count',
      'Total Amount Paid (INR)',
    ],
    for (final e in totals.entries)
      [
        e.key,
        e.value[0],
        e.value[1],
        e.value[2],
        e.value[3],
        e.value[0] + e.value[2],
        e.value[1] + e.value[3],
      ],
  ];

  final regs = <List<Object>>[
    ['Name', 'Mobile', 'Email', 'Plan', 'Paid Amount (INR)', 'Date'],
    for (final m in newMembers)
      [
        _s(m['name']),
        _s(m['mobile']),
        _s(m['email']),
        _s(m['plan']),
        toNum(m['amount']),
        _d(m['date']),
      ],
  ];

  final renewalRows = <List<Object>>[
    ['Name', 'Plan', 'Renewal Date', 'Amount Paid (INR)'],
    for (final r in renewals)
      for (final d in _maps(r['details']))
        [
          _s(d['name'], 'Member'),
          _s(r['planName'], 'Unknown Plan'),
          _d(d['date']),
          toNum(d['amount']),
        ],
  ];

  final sheets = <String, List<List<Object>>>{
    'Monthly Summary': monthlySummarySheet,
    'Body Composition': bodyCompRows,
    'PDF Reports': pdfReportRows,
    'Monthly Activity': monthlyActivity,
    'Popular Plans Summary': summary,
    'Plan-wise Sales Report': planSales,
    'Plan-wise Member Purchases': purchases,
    'Plan-wise Amount Summary': amountSummary,
    'New Registrations': regs,
    'Plan Renewals': renewalRows,
  };
  if (data['allMembers'] is List) {
    sheets['Consolidated Member Report'] = [
      [
        'Member Name',
        'Membership Plan',
        'Plan Amount (INR)',
        'Total Paid (INR)',
        'Balance Due (INR)',
        'Status',
        'Joining Date',
      ],
      for (final m in _maps(data['allMembers']))
        [
          _s(m['name']),
          _s(m['plan']),
          toNum(m['planAmount']),
          toNum(m['totalPaid']),
          (toNum(m['planAmount']) - toNum(m['totalPaid'])).clamp(
            0,
            double.infinity,
          ),
          _s(m['status']).toUpperCase(),
          _d(m['joiningDate']),
        ],
    ];
  }
  return sheets;
}

/// Encodes [sheets] as a formatted .xlsx workbook (sheet order preserved).
List<int> encodeWorkbook(Map<String, List<List<Object>>> sheets) {
  final excel = Excel.createExcel();
  final defaultSheet = excel.getDefaultSheet();
  final headerStyle = CellStyle(
    bold: true,
    backgroundColorHex: ExcelColor.fromHexString(Brand.primaryCss),
    fontColorHex: ExcelColor.fromHexString('#FFFFFF'),
  );

  for (final e in sheets.entries) {
    final sheet = excel[e.key];
    final rows = e.value;
    final colWidths = <int, double>{};

    for (var rIdx = 0; rIdx < rows.length; rIdx++) {
      final row = rows[rIdx];
      sheet.appendRow([
        for (final c in row)
          c is num
              ? (c is int || c == c.roundToDouble()
                    ? IntCellValue(c.toInt())
                    : DoubleCellValue(c.toDouble()))
              : TextCellValue(c.toString()),
      ]);
      for (var cIdx = 0; cIdx < row.length; cIdx++) {
        if (rIdx == 0) {
          sheet
              .cell(CellIndex.indexByColumnRow(columnIndex: cIdx, rowIndex: 0))
              .cellStyle = headerStyle;
        }
        final textLen = row[cIdx].toString().split('\n').fold<int>(
              0,
              (best, line) => line.length > best ? line.length : best,
            );
        final desired = (textLen + 4).clamp(14, 48).toDouble();
        if (desired > (colWidths[cIdx] ?? 0)) {
          colWidths[cIdx] = desired;
        }
      }
    }
    for (final cw in colWidths.entries) {
      sheet.setColumnWidth(cw.key, cw.value);
    }
  }
  if (sheets.isNotEmpty) excel.setDefaultSheet(sheets.keys.first);
  if (defaultSheet != null && !sheets.containsKey(defaultSheet)) {
    excel.delete(defaultSheet);
  }
  final bytes = excel.encode();
  if (bytes == null) throw StateError('Could not create the Excel file');
  return bytes;
}

/// Builds Excel sheets for Finance Ledger (Reports -> Revenue), matching web
/// `NutraRevenue.jsx` columns plus due/net summary totals.
Map<String, List<List<Object>>> buildRevenueExportSheets(
  List<Map<String, dynamic>> payments, {
  required String rangeLabel,
}) {
  final summary = revenueSummary(payments);
  final ledgerRows = <List<Object>>[
    [
      'Client Name',
      'Contact Number',
      'Email Address',
      'Membership Plan',
      'Original Price (INR)',
      'Discount (INR)',
      'Final Plan Price (INR)',
      'Amount Received (INR)',
      'Outstanding Due (INR)',
      'Payment Mode',
      'Payment Date',
      'Next Payment Due',
    ],
    for (final p in payments)
      [
        _s(p['memberName'], 'Member'),
        _s(p['mobile'] ?? p['phone'], 'N/A'),
        _s(p['email'], 'N/A'),
        _s(p['plan'] ?? p['membershipPlan'], 'Membership'),
        toNum(p['originalPrice']),
        toNum(p['discount']),
        toNum(p['planAmount']),
        toNum(p['amount']),
        toNum(p['dueAmount']) > 0 ? toNum(p['dueAmount']) : 'Nill',
        _s(p['paymentMode'], 'Cash').toUpperCase(),
        _d(p['date'] ?? p['paymentDate']),
        _d(p['nextPaymentDate']),
      ],
    ['', '', '', '', '', '', '', '', '', '', '', ''],
    [
      'SUMMARY ($rangeLabel)',
      '',
      '',
      'GROSS REVENUE (INR)',
      summary.gross,
      '',
      'NET PROFIT EST. 85% (INR)',
      summary.estimatedNet,
      summary.due > 0 ? summary.due : 'Nill',
      'TXNS: ${summary.count}',
      '',
      '',
    ],
  ];
  return {'Nutra Finance Ledger': ledgerRows};
}

/// Generates an A4 PDF ledger document for Reports -> Revenue.
Future<Uint8List> buildRevenuePdfBytes(
  List<Map<String, dynamic>> payments, {
  required String rangeLabel,
}) async {
  pw.Font regular = pw.Font.helvetica();
  pw.Font bold = pw.Font.helveticaBold();
  var supportsRupee = false;
  try {
    final regData = await rootBundle.load('assets/fonts/roboto-regular.ttf');
    final boldData = await rootBundle.load('assets/fonts/roboto-bold.ttf');
    regular = pw.Font.ttf(regData);
    bold = pw.Font.ttf(boldData);
    supportsRupee = true;
  } catch (_) {}

  String money(num v) =>
      '${supportsRupee ? '₹' : 'Rs. '}${NumberFormat('#,##,##0', 'en_IN').format(v.round())}';

  final summary = revenueSummary(payments);
  final doc = pw.Document(title: '${Brand.appName} Finance Ledger ($rangeLabel)');
  final headerGreen = PdfColor.fromInt(BrandHex.primary);
  final borderColor = PdfColor.fromInt(BrandHex.tint6);

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(24),
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
      build: (_) => [
        pw.Container(
          padding: const pw.EdgeInsets.all(14),
          decoration: pw.BoxDecoration(
            color: headerGreen,
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    '${Brand.appName} — Finance Ledger',
                    style: pw.TextStyle(
                      color: PdfColors.white,
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    'Period: $rangeLabel',
                    style: const pw.TextStyle(color: PdfColors.white, fontSize: 10),
                  ),
                ],
              ),
              pw.Text(
                'Generated: ${DateFormat('dd/MM/yyyy').format(DateTime.now())}',
                style: const pw.TextStyle(color: PdfColors.white, fontSize: 10),
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 12),
        pw.Row(
          children: [
            _pdfKpiBox('Gross Revenue', money(summary.gross), borderColor),
            pw.SizedBox(width: 8),
            _pdfKpiBox('Net Profit (85%)', money(summary.estimatedNet), borderColor),
            pw.SizedBox(width: 8),
            _pdfKpiBox('Arrears / Due', money(summary.due), borderColor),
            pw.SizedBox(width: 8),
            _pdfKpiBox('Transactions', '${summary.count}', borderColor),
          ],
        ),
        pw.SizedBox(height: 14),
        pw.TableHelper.fromTextArray(
          headerStyle: pw.TextStyle(
            color: PdfColors.white,
            fontWeight: pw.FontWeight.bold,
            fontSize: 9,
          ),
          headerDecoration: pw.BoxDecoration(color: headerGreen),
          cellStyle: const pw.TextStyle(fontSize: 8.5),
          cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          border: pw.TableBorder.all(color: borderColor, width: 0.6),
          headers: const ['Date', 'Client', 'Plan', 'Mode', 'Paid', 'Due'],
          data: [
            if (payments.isEmpty)
              ['-', 'No transactions in selected period', '-', '-', '-', '-']
            else
              for (final p in payments)
                [
                  _d(p['date'] ?? p['paymentDate']),
                  _s(p['memberName'], 'Member'),
                  _s(p['plan'] ?? p['membershipPlan'], 'Membership'),
                  _s(p['paymentMode'], 'Cash'),
                  money(toNum(p['amount'])),
                  toNum(p['dueAmount']) > 0 ? money(toNum(p['dueAmount'])) : 'Nill',
                ],
          ],
        ),
      ],
    ),
  );

  return doc.save();
}

pw.Widget _pdfKpiBox(String label, String value, PdfColor borderColor) {
  return pw.Expanded(
    child: pw.Container(
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: borderColor),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(label, style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
          pw.SizedBox(height: 3),
          pw.Text(
            value,
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
        ],
      ),
    ),
  );
}
