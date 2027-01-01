import 'package:nutraite/core/brand/brand.dart';
import 'dart:io';
import 'dart:math' as math;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:intl/intl.dart';
import 'package:excel/excel.dart' as excel_lib;
import 'package:path_provider/path_provider.dart';
import 'package:open_file/open_file.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/services/api_service.dart';
import '../../core/constants/api_constants.dart';
import 'admin_navigation.dart';
import '../nutra_member/notifications/notifications_screen.dart';
import 'enquiries/enquiry_api.dart';
import 'enquiries/enquiry_logic.dart';
import 'enquiries/enquiry_sheets.dart';
import 'ui/admin_panels.dart' show showAdminSnack;

// ── Approved Brand Palette ───────────────────────────────────────────────────
const Color _kAppBarForest = Color(BrandHex.primary);
const Color _kBg = Color(0xFFF7F7F1);
const Color _kDarkForest = Color(BrandHex.ink);
const Color _kMutedForest = Color(0xFF4A695C);
const Color _kCardBorder = Color(BrandHex.tint1);
const Color _kCardShadow = Color(0x0C102C20);
const Color _kAccentGreen = Color(0xFF16A34A);
const Color _kPillGreenBg = Color(BrandHex.tint9);
const Color _kPillGreenText = Color(0xFF1B5E20);
const Color _kPillAmberBg = Color(0xFFFFF3E0);
const Color _kPillAmberText = Color(0xFFB45309);
const Color _kPillRedBg = Color(0xFFFFEBEE);
const Color _kPillRedText = Color(0xFFB91C1C);

const TextStyle _kSectionHeadingStyle = TextStyle(
  fontSize: 22,
  fontWeight: FontWeight.w800,
  color: _kDarkForest,
);

String _cleanGoalName(dynamic g) {
  if (g == null) return '';
  if (g is Map) {
    return (g['name'] ?? g['title'] ?? '').toString();
  }
  return g.toString();
}

String _maskPhone(String? phone) {
  if (phone == null || phone.isEmpty) return 'N/A';
  final clean = phone.replaceAll(RegExp(r'\D'), '');
  if (clean.length >= 4) {
    final last4 = clean.substring(clean.length - 4);
    return '••••••$last4';
  }
  return phone;
}

String _maskEmail(String? email) {
  if (email == null || email.isEmpty) return 'N/A';
  final parts = email.split('@');
  if (parts.length == 2 && parts[0].isNotEmpty) {
    final name = parts[0];
    final visible = name.substring(0, math.min(1, name.length));
    return '$visible•••@${parts[1]}';
  }
  return email;
}

Widget _buildCircularClinicLogo(double size) {
  return Image.asset(
    Brand.logoAsset,
    width: size,
    height: size,
    errorBuilder: (_, __, ___) => Image.asset(
      Brand.logoAsset,
      width: size,
      height: size,
      errorBuilder: (_, __, ___) =>
          Icon(Icons.spa_rounded, size: size * 0.7, color: _kAppBarForest),
    ),
  );
}

Future<DateTime?> _showClinicDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
}) {
  return showDatePicker(
    context: context,
    initialDate: initialDate,
    firstDate: firstDate,
    lastDate: lastDate,
    builder: (context, child) {
      return Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(
            primary: _kAppBarForest,
            onPrimary: Colors.white,
            surface: Color(0xFFFAF9F5),
            onSurface: _kDarkForest,
          ),
          dialogBackgroundColor: const Color(0xFFFAF9F5),
          datePickerTheme: DatePickerThemeData(
            headerBackgroundColor: _kAppBarForest,
            headerForegroundColor: Colors.white,
            backgroundColor: const Color(0xFFFAF9F5),
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: const BorderSide(color: Color(BrandHex.tint2)),
            ),
            dayForegroundColor: MaterialStateProperty.resolveWith((states) {
              if (states.contains(MaterialState.selected)) return Colors.white;
              return _kDarkForest;
            }),
            dayBackgroundColor: MaterialStateProperty.resolveWith((states) {
              if (states.contains(MaterialState.selected))
                return _kAppBarForest;
              return null;
            }),
            todayForegroundColor: MaterialStateProperty.resolveWith((states) {
              if (states.contains(MaterialState.selected)) return Colors.white;
              return _kAppBarForest;
            }),
            todayBorder: const BorderSide(color: _kAppBarForest, width: 1.5),
            cancelButtonStyle: ButtonStyle(
              foregroundColor: MaterialStateProperty.all(_kAppBarForest),
              textStyle: MaterialStateProperty.all(
                const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            confirmButtonStyle: ButtonStyle(
              foregroundColor: MaterialStateProperty.all(_kAppBarForest),
              textStyle: MaterialStateProperty.all(
                const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            inputDecorationTheme: InputDecorationTheme(
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Color(BrandHex.tint2)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: _kAppBarForest, width: 1.5),
              ),
              labelStyle: const TextStyle(color: _kDarkForest),
            ),
          ),
        ),
        child: child!,
      );
    },
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Admin Enquiries Screen
// ─────────────────────────────────────────────────────────────────────────────

class AdminEnquiriesScreen extends StatefulWidget {
  final List<dynamic>? initialEnquiries;
  final Map<String, dynamic>? initialStats;

  /// Enquiry endpoints; tests pass a fake.
  final EnquiryApi api;

  const AdminEnquiriesScreen({
    Key? key,
    this.initialEnquiries,
    this.initialStats,
    this.api = const EnquiryApi(),
  }) : super(key: key);

  @override
  State<AdminEnquiriesScreen> createState() => _AdminEnquiriesScreenState();
}

class _AdminEnquiriesScreenState extends State<AdminEnquiriesScreen> {
  bool _isLoading = true;
  List<dynamic> _enquiries = [];
  Map<String, dynamic>? _stats;
  String _filterStatus = 'All';
  String _searchTerm = '';
  int _loadToken = 0;
  bool _listTruncated = false;

  String _startDate = '';
  String _endDate = '';
  bool _showQR = false;

  // Staff list for filter
  List<dynamic> _staffList = [];
  String _selectedStaff = '';

  // Data for add enquiry screen & conversion
  List<dynamic> _nutraGoals = [];
  List<dynamic> _membershipPlans = [];
  List<dynamic> _trainers = [];

  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _startDateCtrl = TextEditingController();
  final TextEditingController _endDateCtrl = TextEditingController();
  final TextEditingController _followUpRemarkCtrl = TextEditingController();

  // Collapsible Filters & Search
  bool _filtersExpanded = false;

  // Scroll-linked highlighted enquiry card
  String? _highlightedEnquiryId;
  final Map<String, GlobalKey> _cardKeys = {};

  @override
  void initState() {
    super.initState();
    _isLoading = widget.initialEnquiries == null;
    _enquiries = widget.initialEnquiries != null
        ? List<dynamic>.from(widget.initialEnquiries!)
        : [];
    _stats = widget.initialStats;
    if (_enquiries.isNotEmpty) {
      _highlightedEnquiryId = _enquiries.first['_id']?.toString();
      _mergeAssignedStaff(_enquiries);
    }

    _fetchEnquiries();
    _fetchStats();
    _fetchHelpers();
  }

  void _updateHighlightedCard() {
    if (_enquiries.isEmpty || !mounted) return;
    final RenderBox? viewportBox = context.findRenderObject() as RenderBox?;
    if (viewportBox == null || !viewportBox.hasSize) return;

    final viewportOrigin = viewportBox.localToGlobal(Offset.zero);
    final viewportCenterY = viewportOrigin.dy + (viewportBox.size.height / 2);

    String? nearestId;
    double minDistance = double.infinity;

    for (final e in _enquiries) {
      final id = e['_id']?.toString() ?? '';
      final key = _cardKeys[id];
      final RenderBox? cardBox =
          key?.currentContext?.findRenderObject() as RenderBox?;
      if (cardBox != null && cardBox.hasSize && cardBox.attached) {
        final cardOrigin = cardBox.localToGlobal(Offset.zero);
        final cardCenterY = cardOrigin.dy + (cardBox.size.height / 2);
        final distance = (cardCenterY - viewportCenterY).abs();
        if (distance < minDistance) {
          minDistance = distance;
          nearestId = id;
        }
      }
    }

    if (nearestId != null && nearestId != _highlightedEnquiryId && mounted) {
      setState(() {
        _highlightedEnquiryId = nearestId;
      });
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _startDateCtrl.dispose();
    _endDateCtrl.dispose();
    _followUpRemarkCtrl.dispose();
    super.dispose();
  }

  Future<Response?> _safeGet(String url) async {
    try {
      return await ApiService.get(url);
    } catch (_) {
      return null;
    }
  }

  Future<void> _fetchHelpers() async {
    try {
      final results = await Future.wait([
        _safeGet(ApiConstants.nutraPlanGoals),
        _safeGet(ApiConstants.nutraMembershipPlans),
        _safeGet(ApiConstants.nutraTrainers),
      ]);
      if (mounted) {
        setState(() {
          if (results[0]?.data != null && results[0]!.data['success'] == true) {
            _nutraGoals = results[0]!.data['data'] ?? [];
          }
          if (results[1]?.data != null && results[1]!.data['success'] == true) {
            _membershipPlans = results[1]!.data['data'] ?? [];
          }
          if (results[2]?.data != null && results[2]!.data['success'] == true) {
            _trainers = results[2]!.data['data'] ?? [];
          }
        });
      }
    } catch (e) {
      debugPrint('Error fetching helpers: $e');
    }
    _fetchStaff();
  }

  Future<void> _fetchStaff() async {
    try {
      final res = await ApiService.get(ApiConstants.nutraReceptionists);
      if (res.data != null && res.data['success'] == true && mounted) {
        final list = res.data['data'] ?? [];
        if (list is List && list.isNotEmpty) {
          setState(() => _staffList = list);
          return;
        }
      }
    } catch (_) {}
    try {
      final user = Provider.of<AuthProvider>(context, listen: false).nutraUser;
      final orgId =
          user?['organizationAssigned']?.toString() ??
          user?['organizationId']?.toString() ??
          (user?['organization'] is Map
              ? user!['organization']['_id']?.toString()
              : user?['organization']?.toString()) ??
          user?['orgId']?.toString() ??
          '';
      if (orgId.isNotEmpty) {
        final res = await ApiService.get(
          '${ApiConstants.gymStaff}?organizationId=$orgId',
        );
        if (res.data != null && res.data['success'] == true && mounted) {
          setState(() => _staffList = res.data['data'] ?? []);
        }
      }
    } catch (_) {}
  }

  Future<void> _fetchStats() async {
    try {
      final stats = await widget.api.fetchStats();
      if (mounted && stats != null) setState(() => _stats = stats);
    } catch (e) {
      debugPrint('Error fetching stats: $e');
    }
  }

  /// Every page for the current filter (the old single `limit=100` request
  /// dropped records past the first 100, so the list disagreed with the
  /// website). "All" hides converted enquiries, as on the website.
  Future<void> _fetchEnquiries() async {
    final token = ++_loadToken;
    try {
      if (widget.initialEnquiries == null && mounted)
        setState(() => _isLoading = true);
      final r = await widget.api.fetchAll(
        filter: _filterStatus,
        search: _searchTerm,
        startDate: _startDate,
        endDate: _endDate,
        staff: _selectedStaff,
      );
      // A newer filter/search started while this one was loading.
      if (!mounted || token != _loadToken) return;
      setState(() {
        _enquiries = r.items;
        _listTruncated = r.truncated;
        _isLoading = false;
        if (_highlightedEnquiryId == null && _enquiries.isNotEmpty) {
          _highlightedEnquiryId = _enquiries.first['_id']?.toString();
        }
      });
      _mergeAssignedStaff(r.items);
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _updateHighlightedCard(),
      );
    } catch (e) {
      if (!mounted || token != _loadToken) return;
      setState(() => _isLoading = false);
      if (widget.initialEnquiries == null) {
        showAdminSnack(
          context,
          enquiryErrorMessage(e, fallback: 'Failed to load enquiries'),
          error: true,
        );
      }
    }
  }

  Future<Directory> _getDownloadsDirectory() async {
    if (Platform.isAndroid) {
      final dir = Directory('/storage/emulated/0/Download');
      if (await dir.exists()) return dir;
      final extDir = await getExternalStorageDirectory();
      if (extDir != null) return extDir;
    }
    return await getTemporaryDirectory();
  }

  // ── Exports ─────────────────────────────────────────────────────────────────

  Future<void> _exportToExcel() async {
    if (_enquiries.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('No enquiries to export')));
      return;
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Row(
            children: [
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
              SizedBox(width: 12),
              Text('Generating Excel file...'),
            ],
          ),
          duration: Duration(seconds: 4),
        ),
      );
    }

    try {
      final excelDoc = excel_lib.Excel.createExcel();
      final sheet = excelDoc['Enquiries'];
      excelDoc.delete('Sheet1');

      final headerStyle = excel_lib.CellStyle(
        bold: true,
        backgroundColorHex: excel_lib.ExcelColor.fromHexString(Brand.primaryCss),
        fontColorHex: excel_lib.ExcelColor.fromHexString('#FFFFFF'),
      );

      final headers = [
        'Full Name',
        'Mobile',
        'Alt Mobile',
        'Email',
        'Gender',
        'Age',
        'City',
        'Enquiry Type',
        'Fitness Goal',
        'Preferred Membership',
        'Workout Time',
        'Status',
        'Follow-up Date',
        'Notes',
        'Created At',
      ];
      sheet.appendRow(headers.map((h) => excel_lib.TextCellValue(h)).toList());
      for (int i = 0; i < headers.length; i++) {
        sheet
                .cell(
                  excel_lib.CellIndex.indexByColumnRow(
                    columnIndex: i,
                    rowIndex: 0,
                  ),
                )
                .cellStyle =
            headerStyle;
      }

      for (var e in _enquiries) {
        sheet.appendRow([
          excel_lib.TextCellValue(e['fullName']?.toString() ?? ''),
          excel_lib.TextCellValue(e['mobileNumber']?.toString() ?? ''),
          excel_lib.TextCellValue(e['altMobileNumber']?.toString() ?? ''),
          excel_lib.TextCellValue(e['email']?.toString() ?? ''),
          excel_lib.TextCellValue(e['gender']?.toString() ?? ''),
          excel_lib.TextCellValue(e['age']?.toString() ?? ''),
          excel_lib.TextCellValue(e['city']?.toString() ?? ''),
          excel_lib.TextCellValue(
            (e['inquiryType'] ?? e['EnquiryType'])?.toString() ?? '',
          ),
          excel_lib.TextCellValue(e['fitnessGoal']?.toString() ?? ''),
          excel_lib.TextCellValue(e['preferredMembership']?.toString() ?? ''),
          excel_lib.TextCellValue(e['preferredWorkoutTime']?.toString() ?? ''),
          excel_lib.TextCellValue(e['status']?.toString() ?? ''),
          excel_lib.TextCellValue(
            e['followUpDate'] != null
                ? DateFormat(
                    'dd MMM yyyy',
                  ).format(DateTime.parse(e['followUpDate']))
                : '',
          ),
          excel_lib.TextCellValue(e['notes']?.toString() ?? ''),
          excel_lib.TextCellValue(
            e['createdAt'] != null
                ? DateFormat(
                    'dd MMM yyyy',
                  ).format(DateTime.parse(e['createdAt']))
                : '',
          ),
        ]);
      }

      final bytes = excelDoc.save();
      if (bytes != null) {
        final dir = await _getDownloadsDirectory();
        final fileName =
            '${Brand.shortName}_Enquiries_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.xlsx';
        final file = File('${dir.path}/$fileName');
        await file.writeAsBytes(bytes);

        if (mounted) {
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('✅ Excel saved: $fileName'),
              action: SnackBarAction(
                label: 'Open',
                textColor: Colors.greenAccent,
                onPressed: () => OpenFile.open(file.path),
              ),
              duration: const Duration(seconds: 8),
              backgroundColor: _kAppBarForest,
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Excel Export Error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Export failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _exportToPDF() async {
    if (_enquiries.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('No enquiries to export')));
      return;
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Row(
            children: [
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
              SizedBox(width: 12),
              Text('Generating PDF document...'),
            ],
          ),
          duration: Duration(seconds: 4),
        ),
      );
    }

    try {
      final doc = pw.Document();
      final font = await PdfGoogleFonts.interRegular();
      final fontBold = await PdfGoogleFonts.interBold();

      final tableHeaders = [
        'Name',
        'Mobile',
        'Email',
        'City',
        'Type',
        'Goal',
        'Status',
        'Follow-up',
      ];
      final tableData = _enquiries.map((e) {
        final followUp = e['followUpDate'] != null
            ? DateFormat(
                'dd MMM yyyy',
              ).format(DateTime.parse(e['followUpDate']))
            : '-';
        return [
          e['fullName']?.toString() ?? '-',
          e['mobileNumber']?.toString() ?? '-',
          e['email']?.toString() ?? '-',
          e['city']?.toString() ?? '-',
          (e['inquiryType'] ?? e['EnquiryType'])?.toString() ?? '-',
          e['fitnessGoal']?.toString() ?? '-',
          e['status']?.toString() ?? 'New',
          followUp,
        ];
      }).toList();

      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4.landscape,
          margin: const pw.EdgeInsets.all(24),
          theme: pw.ThemeData.withFont(base: font, bold: fontBold),
          header: (context) => pw.Container(
            padding: const pw.EdgeInsets.only(bottom: 12),
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(color: PdfColors.grey300, width: 1),
              ),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      Brand.appName,
                      style: pw.TextStyle(
                        fontSize: 18,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColor.fromHex('014024'),
                      ),
                    ),
                    pw.Text(
                      'Enquiries Report',
                      style: const pw.TextStyle(
                        fontSize: 12,
                        color: PdfColors.grey700,
                      ),
                    ),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'Generated: ${DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now())}',
                      style: const pw.TextStyle(
                        fontSize: 10,
                        color: PdfColors.grey600,
                      ),
                    ),
                    pw.Text(
                      'Total Enquiries: ${_enquiries.length}',
                      style: pw.TextStyle(
                        fontSize: 10,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColor.fromHex('014024'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          build: (context) => [
            pw.SizedBox(height: 12),
            pw.TableHelper.fromTextArray(
              headers: tableHeaders,
              data: tableData,
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
                fontSize: 9,
              ),
              headerDecoration: pw.BoxDecoration(
                color: PdfColor.fromHex('014024'),
              ),
              cellStyle: const pw.TextStyle(fontSize: 8.5),
              cellPadding: const pw.EdgeInsets.symmetric(
                horizontal: 6,
                vertical: 5,
              ),
              rowDecoration: const pw.BoxDecoration(
                border: pw.Border(
                  bottom: pw.BorderSide(color: PdfColors.grey200, width: 0.5),
                ),
              ),
            ),
          ],
        ),
      );

      final bytes = await doc.save();
      final dir = await _getDownloadsDirectory();
      final fileName =
          '${Brand.shortName}_Enquiries_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.pdf';
      final file = File('${dir.path}/$fileName');
      await file.writeAsBytes(bytes);

      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✅ PDF saved: $fileName'),
            action: SnackBarAction(
              label: 'Open',
              textColor: Colors.greenAccent,
              onPressed: () => OpenFile.open(file.path),
            ),
            duration: const Duration(seconds: 8),
            backgroundColor: _kAppBarForest,
          ),
        );
      }
    } catch (e) {
      debugPrint('PDF Export Error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('PDF Export failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _exportToCSV() async {
    if (_enquiries.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('No enquiries to export')));
      return;
    }

    try {
      final buffer = StringBuffer();
      buffer.writeln(
        '"${Brand.appName} - Enquiries Report","Generated: ${DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now())}"',
      );
      buffer.writeln('"Total Enquiries","${_enquiries.length}"');
      buffer.writeln('');
      buffer.writeln(
        '"Full Name","Mobile","Email","Gender","Age","City","Enquiry Type","Fitness Goal","Status","Follow-up Date","Created At"',
      );

      for (var e in _enquiries) {
        final followUp = e['followUpDate'] != null
            ? DateFormat(
                'dd MMM yyyy',
              ).format(DateTime.parse(e['followUpDate']))
            : '';
        final created = e['createdAt'] != null
            ? DateFormat('dd MMM yyyy').format(DateTime.parse(e['createdAt']))
            : '';
        buffer.writeln(
          [
            '"${(e['fullName'] ?? '').toString().replaceAll('"', "'")}"',
            '"${e['mobileNumber'] ?? ''}"',
            '"${e['email'] ?? ''}"',
            '"${e['gender'] ?? ''}"',
            '"${e['age'] ?? ''}"',
            '"${e['city'] ?? ''}"',
            '"${(e['inquiryType'] ?? e['EnquiryType']) ?? ''}"',
            '"${e['fitnessGoal'] ?? ''}"',
            '"${e['status'] ?? ''}"',
            '"$followUp"',
            '"$created"',
          ].join(','),
        );
      }

      final dir = await _getDownloadsDirectory();
      final fileName =
          '${Brand.shortName}_Enquiries_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.csv';
      final file = File('${dir.path}/$fileName');
      await file.writeAsString(buffer.toString());

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✅ CSV saved: $fileName'),
            action: SnackBarAction(
              label: 'Open',
              textColor: Colors.greenAccent,
              onPressed: () => OpenFile.open(file.path),
            ),
            duration: const Duration(seconds: 8),
            backgroundColor: _kAppBarForest,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('CSV Export failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // ── Actions & Modals ────────────────────────────────────────────────────────

  void _showDeleteConfirm(String id) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Delete Enquiry',
          style: TextStyle(fontWeight: FontWeight.bold, color: _kDarkForest),
        ),
        content: const Text(
          'Are you sure you want to delete this enquiry? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await ApiService.delete(ApiConstants.deleteGymInquiry(id));
                _fetchEnquiries();
                _fetchStats();
                if (mounted)
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Deleted successfully'),
                      backgroundColor: Colors.green,
                    ),
                  );
              } catch (e) {
                if (mounted)
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Failed to delete'),
                      backgroundColor: Colors.red,
                    ),
                  );
              }
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  Future<void> _handleNotInterested(Map<String, dynamic> enquiry) async {
    final enquiryName = enquiry['fullName']?.toString().isNotEmpty == true
        ? enquiry['fullName'].toString()
        : 'this enquiry';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFFFAF9F5),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(BrandHex.tint2)),
        ),
        contentPadding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: const BoxDecoration(
                color: _kAppBarForest,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.block_rounded,
                color: Colors.white,
                size: 28,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Mark as Not Interested',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 18,
                color: _kDarkForest,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Mark $enquiryName as Not Interested?',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: _kDarkForest),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kAppBarForest,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text(
                  'Mark as Not Interested',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: _kDarkForest,
                  side: const BorderSide(color: Color(BrandHex.tint2), width: 1.2),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text(
                  'Cancel',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (confirm != true) return;

    try {
      final res = await ApiService.put(
        ApiConstants.gymInquiryUpdate(enquiry['_id']),
        data: {'status': 'Not Interested', 'followUpDate': null},
      );
      if (res.data['success'] == true) {
        _fetchEnquiries();
        _fetchStats();
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Enquiry marked as Not Interested'),
              backgroundColor: Colors.green,
            ),
          );
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to update enquiry'),
            backgroundColor: Colors.red,
          ),
        );
    }
  }

  Future<void> _handleStatusChange(
    Map<String, dynamic> enquiry,
    String newStatus,
  ) async {
    if (newStatus == enquiry['status']) return;

    if (newStatus == 'Converted') {
      _showConvertModal(enquiry);
      return;
    }
    if (newStatus == 'Not Interested') {
      _handleNotInterested(enquiry);
      return;
    }
    if (newStatus == 'Follow-up') {
      _showFollowUpModal(enquiry);
      return;
    }

    try {
      final res = await ApiService.put(
        ApiConstants.gymInquiryUpdate(enquiry['_id']),
        data: {'status': newStatus},
      );
      if (res.data['success'] == true) {
        _fetchEnquiries();
        _fetchStats();
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Status changed to $newStatus'),
              backgroundColor: Colors.green,
            ),
          );
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to update status'),
            backgroundColor: Colors.red,
          ),
        );
    }
  }

  /// Full details sheet. Accepts any map shape (the list holds `dynamic`).
  void _showViewModal(dynamic enquiry) {
    if (enquiry is! Map) return;
    showEnquiryDetails(
      context,
      enquiry,
      staff: _staffList,
      onFollowUp: () => _showFollowUpModal(Map<String, dynamic>.from(enquiry)),
      onSchedule: () => _scheduleAppointment(enquiry),
      onWhatsApp: () => openEnquiryWhatsApp(context, enquiry),
      onConvert: () => _showConvertModal(enquiry),
    );
  }

  Future<void> _scheduleAppointment(dynamic enquiry) async {
    if (enquiry is! Map) return;
    final msg = await showScheduleAppointmentSheet(
      context,
      enquiry,
      api: widget.api,
    );
    if (msg == null || !mounted) return;
    showAdminSnack(context, msg);
    _fetchEnquiries();
    _fetchStats();
  }

  void _showFollowUpModal(Map<String, dynamic> enquiry) {
    DateTime nextFollowUpDate = DateTime.now().add(const Duration(days: 1));
    _followUpRemarkCtrl.clear();
    bool extending = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          return Dialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            backgroundColor: Colors.white,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 24,
            ),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 440),
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: _kPillGreenBg,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.calendar_today_rounded,
                                color: _kAccentGreen,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Text(
                                'Manage Follow-up',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: _kDarkForest,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 20,
                          color: Colors.grey,
                        ),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Next follow-up date',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: _kDarkForest,
                    ),
                  ),
                  const SizedBox(height: 6),
                  InkWell(
                    onTap: () async {
                      final picked = await _showClinicDatePicker(
                        context: context,
                        initialDate: nextFollowUpDate,
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now().add(const Duration(days: 365)),
                      );
                      if (picked != null)
                        setModalState(() => nextFollowUpDate = picked);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: _kBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: _kCardBorder),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            DateFormat('dd MMM yyyy').format(nextFollowUpDate),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                              color: _kDarkForest,
                            ),
                          ),
                          const Icon(
                            Icons.calendar_month_rounded,
                            size: 18,
                            color: _kAppBarForest,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Reason / remark',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: _kDarkForest,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _followUpRemarkCtrl,
                    decoration: InputDecoration(
                      hintText: 'Enter reason or remark for next follow-up',
                      hintStyle: const TextStyle(
                        fontSize: 13,
                        color: Colors.grey,
                      ),
                      filled: true,
                      fillColor: _kBg,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: _kCardBorder),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: _kCardBorder),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: _kAppBarForest,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.grey.shade700,
                            side: const BorderSide(color: _kCardBorder),
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text(
                            'Cancel',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _kAppBarForest,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: extending
                              ? null
                              : () async {
                                  setModalState(() => extending = true);
                                  try {
                                    final res = await ApiService.put(
                                      ApiConstants.gymInquiryUpdate(
                                        enquiry['_id'],
                                      ),
                                      data: {
                                        'status': 'Follow-up',
                                        'followUpDate': DateFormat(
                                          'yyyy-MM-dd',
                                        ).format(nextFollowUpDate),
                                        'message':
                                            _followUpRemarkCtrl.text.isNotEmpty
                                            ? _followUpRemarkCtrl.text
                                            : enquiry['message'],
                                      },
                                    );
                                    if (res.data['success'] == true) {
                                      if (mounted) Navigator.pop(ctx);
                                      _fetchEnquiries();
                                      _fetchStats();
                                      if (mounted)
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Follow-up updated successfully',
                                            ),
                                            backgroundColor: Colors.green,
                                          ),
                                        );
                                    }
                                  } catch (e) {
                                    if (mounted)
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Failed to extend follow-up',
                                          ),
                                          backgroundColor: Colors.red,
                                        ),
                                      );
                                  } finally {
                                    setModalState(() => extending = false);
                                  }
                                },
                          child: extending
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text(
                                  'Save follow-up',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// Website "Convert to Member" form.
  Future<void> _showConvertModal(dynamic enquiry) async {
    if (enquiry is! Map) return;
    final msg = await showConvertToMemberSheet(
      context,
      enquiry,
      api: widget.api,
      plans: _membershipPlans,
      trainers: _trainers,
      goals: _nutraGoals,
    );
    if (msg == null || !mounted) return;
    showAdminSnack(
      context,
      '${(enquiry['fullName'] ?? 'Enquiry').toString()} converted to member successfully',
    );
    _fetchEnquiries();
    _fetchStats();
  }

  void _showStatusMenu(
    BuildContext context,
    dynamic enquiry,
    String currentStatus,
  ) {
    const options = ['New', 'Follow-up', 'Converted', 'Not Interested', 'Cold'];
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        backgroundColor: Colors.white,
        insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 300),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Status',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: _kDarkForest,
                      ),
                    ),
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: Colors.grey.shade600,
                      size: 20,
                    ),
                  ],
                ),
              ),
              const Divider(height: 12),
              ...options.map((opt) {
                final isSelected =
                    opt.toLowerCase() == currentStatus.toLowerCase();
                return InkWell(
                  onTap: () {
                    Navigator.pop(ctx);
                    _handleStatusChange(enquiry, opt);
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 2),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected ? _kPillGreenBg : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          opt,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: isSelected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: isSelected ? _kAppBarForest : _kDarkForest,
                          ),
                        ),
                        if (isSelected)
                          const Icon(
                            Icons.check_rounded,
                            color: _kAccentGreen,
                            size: 18,
                          ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  void _openAddEnquiryScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AddEnquiryScreen(
          nutraGoals: _nutraGoals,
          onEnquiryAdded: () {
            _fetchEnquiries();
            _fetchStats();
            _fetchHelpers();
          },
        ),
      ),
    );
  }

  // ── Build Method ────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final user = Provider.of<AuthProvider>(context).nutraUser;
    final orgId =
        user?['organizationAssigned']?.toString() ??
        user?['organizationId']?.toString() ??
        (user?['organization'] is Map
            ? user!['organization']['_id']?.toString()
            : user?['organization']?.toString()) ??
        user?['orgId']?.toString() ??
        '';
    final enquiryUrl =
        'https://acczite.in/nutra/public-Enquiry${orgId.isNotEmpty ? "?orgId=$orgId" : ""}';

    // Same numbers as the website: "Total Enquiries" there is total minus
    // converted (it matches the "All" list, which hides converted ones).
    final counts = EnquiryCounts.fromStats(_stats);
    final totalCount = counts.total;
    final convertedCount = counts.converted;
    final notConvertedCount = counts.active;
    final convRateStr = counts.rate;

    return Scaffold(
      backgroundColor: _kBg,
      drawer: const NutraAdminDrawer(currentRoute: 'Enquiries'),
      appBar: AppBar(
        backgroundColor: _kAppBarForest,
        elevation: 0,
        titleSpacing: 0,
        leading: Builder(
          builder: (ctx) => IconButton(
            icon: const Icon(Icons.menu_rounded, color: Colors.white, size: 26),
            onPressed: () => Scaffold.of(ctx).openDrawer(),
            tooltip: 'Open menu',
          ),
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: _buildCircularClinicLogo(28),
            ),
            const SizedBox(width: 10),
            const Flexible(
              child: Text(
                'Enquiries',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(
              Icons.notifications_none_rounded,
              color: Colors.white,
              size: 24,
            ),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const NotificationsScreen(
                  drawer: NutraAdminDrawer(currentRoute: 'Notifications'),
                ),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(
              Icons.refresh_rounded,
              color: Colors.white,
              size: 24,
            ),
            tooltip: 'Refresh',
            onPressed: () {
              _fetchEnquiries();
              _fetchStats();
              _fetchHelpers();
            },
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification is ScrollUpdateNotification) {
            _updateHighlightedCard();
          }
          return false;
        },
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Enquiry Management Banner ──
              _buildEnquiryBanner(),

              // ── Visitor Enquiry QR Code Panel (Expandable) ──
              if (_showQR) ...[
                const SizedBox(height: 16),
                _buildQrPanel(enquiryUrl),
              ],

              const SizedBox(height: 20),

              // ── 4 Raised Stat Cards (2x2 Grid with 3D Artwork) ──
              _buildStatCardsGrid(
                totalCount,
                convertedCount,
                notConvertedCount,
                convRateStr,
              ),

              const SizedBox(height: 20),

              // ── Enquiry insights Carousel (Swipeable 2 Slides) ──
              _EnquiryInsightsCarousel(
                stats: _stats,
                totalCount: totalCount.toInt(),
              ),

              const SizedBox(height: 20),

              // ── Filters & Search ──
              _buildFiltersAndSearch(),

              const SizedBox(height: 24),

              // ── Enquiries Section ──
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  const Expanded(
                    child: Text(
                      'Enquiries',
                      style: _kSectionHeadingStyle,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    '${_enquiries.length} found',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: _kMutedForest,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _buildStatusChips(),
              if (_listTruncated)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Showing the first 5,000 matches. Narrow the search or dates to see the rest.',
                    style: TextStyle(fontSize: 12, color: _kPillAmberText),
                  ),
                ),
              const SizedBox(height: 12),

              // ── Enquiries List ──
              if (_isLoading)
                const Padding(
                  padding: EdgeInsets.all(48),
                  child: Center(
                    child: CircularProgressIndicator(color: _kAppBarForest),
                  ),
                )
              else if (_enquiries.isEmpty)
                _buildEmptyState()
              else
                Column(
                  children: _enquiries
                      .map<Widget>((e) => _buildEnquiryCard(e))
                      .toList(),
                ),

              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  /// All / New / Follow-up / Converted, matching the website's filters.
  Widget _buildStatusChips() => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final f in enquiryFilters)
        ChoiceChip(
          key: Key('enquiry_filter_$f'),
          label: Text(f),
          selected: _filterStatus == f,
          showCheckmark: false,
          labelStyle: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: _filterStatus == f ? Colors.white : _kDarkForest,
          ),
          selectedColor: _kAppBarForest,
          backgroundColor: Colors.white,
          side: BorderSide(
            color: _filterStatus == f ? _kAppBarForest : _kCardBorder,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          onSelected: (_) {
            if (_filterStatus == f) return;
            setState(() => _filterStatus = f);
            _fetchEnquiries();
          },
        ),
    ],
  );

  // ── Enquiry Management Header Banner ────────────────────────────────────────

  Widget _buildEnquiryBanner() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(BrandHex.tint9), Color(BrandHex.tint1)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(BrandHex.tint2), width: 1.2),
        boxShadow: const [
          BoxShadow(color: _kCardShadow, blurRadius: 16, offset: Offset(0, 6)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // 3D Chat Bubbles Artwork positioned at top-right
              Positioned(
                right: -4,
                top: -4,
                child: SizedBox(
                  width: 86,
                  height: 86,
                  child: Image.asset(
                    'assets/images/dashboard/enquiries.png',
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) => const Icon(
                      Icons.chat_bubble_rounded,
                      size: 70,
                      color: Color(0xFF22C55E),
                    ),
                  ),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Enquiry\nManagement',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: _kDarkForest,
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Manage visitor enquiries and\nconvert to patients.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: _kMutedForest,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 16),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _kAppBarForest,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              minimumSize: const Size(0, 46),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 10,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: _openAddEnquiryScreen,
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.add, size: 16),
                                SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    'Add Enquiry',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                    maxLines: 2,
                                    softWrap: true,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: _kDarkForest,
                              side: const BorderSide(
                                color: Color(BrandHex.tint8),
                                width: 1.2,
                              ),
                              minimumSize: const Size(0, 46),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 10,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: () => setState(() => _showQR = !_showQR),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  _showQR
                                      ? Icons.qr_code_scanner_rounded
                                      : Icons.qr_code_rounded,
                                  size: 16,
                                  color: _kAppBarForest,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    _showQR ? 'Hide QR' : 'Show QR',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                    maxLines: 2,
                                    softWrap: true,
                                  ),
                                ),
                              ],
                            ),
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
      ),
    );
  }

  // ── Visitor Enquiry QR Code Panel ───────────────────────────────────────────

  Widget _buildQrPanel(String enquiryUrl) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _kCardBorder),
        boxShadow: const [
          BoxShadow(color: _kCardShadow, blurRadius: 16, offset: Offset(0, 6)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _kPillGreenBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.qr_code_2_rounded,
                  color: _kAppBarForest,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Visitor Enquiry QR Code',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: _kDarkForest,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Scan at reception to open the enquiry form.',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Center(
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _kCardBorder),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x0A000000),
                    blurRadius: 10,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: QrImageView(
                data: enquiryUrl,
                version: QrVersions.auto,
                size: 170.0,
                foregroundColor: _kAppBarForest,
              ),
            ),
          ),
          const SizedBox(height: 16),
          // Link box with copy button
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: _kBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _kCardBorder),
            ),
            child: Row(
              children: [
                const Icon(Icons.link_rounded, color: _kAppBarForest, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Public enquiry link',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        enquiryUrl.replaceFirst('https://', ''),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _kDarkForest,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(
                    Icons.copy_rounded,
                    size: 18,
                    color: _kAppBarForest,
                  ),
                  tooltip: 'Copy link',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: enquiryUrl));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          '✅ Public enquiry link copied to clipboard!',
                        ),
                        backgroundColor: _kAppBarForest,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // Action Buttons: Print QR & Open Form
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kAppBarForest,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.print_rounded, size: 18),
                  label: const Text(
                    'Print QR',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                  onPressed: () async {
                    await Printing.layoutPdf(
                      onLayout: (PdfPageFormat format) async {
                        final doc = pw.Document();
                        doc.addPage(
                          pw.Page(
                            pageFormat: format,
                            build: (pw.Context context) {
                              return pw.Center(
                                child: pw.Column(
                                  mainAxisAlignment:
                                      pw.MainAxisAlignment.center,
                                  children: [
                                    pw.Text(
                                      Brand.appName,
                                      style: pw.TextStyle(
                                        fontSize: 26,
                                        fontWeight: pw.FontWeight.bold,
                                        color: PdfColor.fromHex('014024'),
                                      ),
                                    ),
                                    pw.SizedBox(height: 8),
                                    pw.Text(
                                      'Visitor Enquiry Form',
                                      style: const pw.TextStyle(
                                        fontSize: 16,
                                        color: PdfColors.grey700,
                                      ),
                                    ),
                                    pw.SizedBox(height: 24),
                                    pw.BarcodeWidget(
                                      barcode: pw.Barcode.qrCode(),
                                      data: enquiryUrl,
                                      width: 200,
                                      height: 200,
                                      color: PdfColor.fromHex('014024'),
                                    ),
                                    pw.SizedBox(height: 20),
                                    pw.Text(
                                      'Scan at reception with phone camera to fill enquiry',
                                      style: const pw.TextStyle(
                                        fontSize: 12,
                                        color: PdfColors.grey600,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        );
                        return doc.save();
                      },
                    );
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: _kDarkForest,
                    side: const BorderSide(
                      color: Color(BrandHex.tint8),
                      width: 1.2,
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(
                    Icons.open_in_new_rounded,
                    size: 18,
                    color: _kAppBarForest,
                  ),
                  label: const Text(
                    'Open Form',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                  onPressed: () => launchUrl(
                    Uri.parse(enquiryUrl),
                    mode: LaunchMode.externalApplication,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── 4 Raised Stat Cards ─────────────────────────────────────────────────────

  void _showConversionRateDialog(num converted, num total, String convRate) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFFFAF9F5),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(BrandHex.tint2)),
        ),
        contentPadding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Conversion Rate',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 18,
                color: _kDarkForest,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  '$convRate%',
                  style: const TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.w900,
                    color: _kDarkForest,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(4),
                  child: const Icon(
                    Icons.percent_rounded,
                    color: Color(0xFFF97316),
                    size: 42,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(BrandHex.tint2)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '${converted.toInt()} converted',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: _kDarkForest,
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      '|',
                      style: TextStyle(
                        fontSize: 16,
                        color: Color(BrandHex.tint2),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Text(
                    '${total.toInt()} total',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: _kDarkForest,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        actions: [
          SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _kAppBarForest,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () => Navigator.pop(ctx),
              child: const Text(
                'Close',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDialogStatRow(
    String label,
    String value, {
    bool isBold = false,
    Color? highlightColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: isBold ? _kDarkForest : _kMutedForest,
            fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            color: highlightColor ?? _kDarkForest,
            fontWeight: isBold ? FontWeight.bold : FontWeight.w700,
          ),
        ),
      ],
    );
  }

  Widget _buildStatCardsGrid(
    num total,
    num converted,
    num notConverted,
    String convRate,
  ) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final isSingleColumn = textScale > 1.25;

    // Website parity: open (not converted) enquiries.
    final cardTotal = _buildSingleStatCard(
      'Total Enquiries',
      '$notConverted',
      'total',
      const Color(0xFFE8FDD6),
      const Color(0xFF89C565),
      onTap: () {
        setState(() => _filterStatus = 'All');
        _fetchEnquiries();
      },
      semanticLabel:
          'Total Enquiries: $notConverted. Tap to filter all enquiries.',
    );
    final cardConverted = _buildSingleStatCard(
      'Converted',
      '$converted',
      'converted',
      const Color(0xFFDFFBEF),
      const Color(0xFF49BC95),
      onTap: () {
        setState(() => _filterStatus = 'Converted');
        _fetchEnquiries();
      },
      semanticLabel:
          'Converted: $converted. Tap to filter converted enquiries.',
    );
    final cardNotConverted = _buildSingleStatCard(
      'Not Converted',
      '$notConverted',
      'not_converted',
      const Color(0xFFFDEADC),
      const Color(0xFFEAA985),
      onTap: () {
        setState(() => _filterStatus = 'Not Converted');
        _fetchEnquiries();
      },
      semanticLabel:
          'Not Converted: $notConverted. Tap to filter non-converted enquiries.',
    );
    final cardConvRate = _buildSingleStatCard(
      'Conversion Rate',
      '$convRate%',
      'conv_rate',
      const Color(0xFFFEF0C9),
      const Color(0xFFE6C568),
      onTap: () => _showConversionRateDialog(converted, total, convRate),
      semanticLabel:
          'Conversion Rate: $convRate percent. Tap to view conversion details.',
    );

    if (isSingleColumn) {
      return Column(
        children: [
          cardTotal,
          const SizedBox(height: 12),
          cardConverted,
          const SizedBox(height: 12),
          cardNotConverted,
          const SizedBox(height: 12),
          cardConvRate,
        ],
      );
    }

    return Column(
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: cardTotal),
              const SizedBox(width: 12),
              Expanded(child: cardConverted),
            ],
          ),
        ),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: cardNotConverted),
              const SizedBox(width: 12),
              Expanded(child: cardConvRate),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSingleStatCard(
    String title,
    String value,
    String type,
    Color bgColor,
    Color borderColor, {
    required VoidCallback onTap,
    required String semanticLabel,
  }) {
    return Semantics(
      label: semanticLabel,
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            constraints: const BoxConstraints(minHeight: 88),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: borderColor, width: 1.2),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0A000000),
                  blurRadius: 10,
                  offset: Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Full-width label at upper left
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: _kDarkForest,
                    height: 1.15,
                  ),
                  softWrap: true,
                ),
                const SizedBox(height: 12),
                // Value on lower left, 3D icon on lower right
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.bottomLeft,
                        child: Text(
                          value,
                          style: const TextStyle(
                            fontSize: 38,
                            fontWeight: FontWeight.w900,
                            color: _kDarkForest,
                            letterSpacing: -0.5,
                            height: 1.0,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _StatArtwork3D(type: type),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Filters & Search ────────────────────────────────────────────────────────

  Widget _buildFiltersAndSearch() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _kCardBorder),
        boxShadow: const [
          BoxShadow(color: _kCardShadow, blurRadius: 14, offset: Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header (Collapsible)
          InkWell(
            onTap: () => setState(() => _filtersExpanded = !_filtersExpanded),
            borderRadius: BorderRadius.circular(12),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _kPillGreenBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.filter_alt_rounded,
                    color: _kAppBarForest,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Filters & Search',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: _kDarkForest,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(
                  _filtersExpanded
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  color: _kDarkForest,
                  size: 24,
                ),
              ],
            ),
          ),
          if (_filtersExpanded) ...[
            const SizedBox(height: 14),

            // Search name, phone or email
            TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: 'Search name, phone or email',
                hintStyle: const TextStyle(fontSize: 13, color: Colors.grey),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: Colors.grey,
                  size: 20,
                ),
                filled: true,
                fillColor: _kBg,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _kCardBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _kCardBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                    color: _kAppBarForest,
                    width: 1.5,
                  ),
                ),
              ),
              onChanged: (v) {
                _searchTerm = v.trim();
                _fetchEnquiries();
              },
            ),
            const SizedBox(height: 12),

            // Date pickers row
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'From',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: _kDarkForest,
                        ),
                      ),
                      const SizedBox(height: 6),
                      InkWell(
                        onTap: () async {
                          final date = await _showClinicDatePicker(
                            context: context,
                            initialDate: DateTime.now(),
                            firstDate: DateTime(2022),
                            lastDate: DateTime(2030),
                          );
                          if (date != null) {
                            setState(() {
                              _startDate = DateFormat(
                                'yyyy-MM-dd',
                              ).format(date);
                              _startDateCtrl.text = DateFormat(
                                'MM/dd/yyyy',
                              ).format(date);
                            });
                            _fetchEnquiries();
                          }
                        },
                        child: InputDecorator(
                          decoration: InputDecoration(
                            hintText: 'MM/DD/YYYY',
                            suffixIcon: const Icon(
                              Icons.calendar_today_outlined,
                              size: 16,
                              color: Colors.grey,
                            ),
                            filled: true,
                            fillColor: Colors.white,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(
                                color: Color(BrandHex.tint2),
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(
                                color: Color(BrandHex.tint2),
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(
                                color: _kAppBarForest,
                                width: 1.5,
                              ),
                            ),
                          ),
                          child: Text(
                            _startDateCtrl.text.isEmpty
                                ? 'MM/DD/YYYY'
                                : _startDateCtrl.text,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: _startDateCtrl.text.isEmpty
                                  ? Colors.grey
                                  : _kDarkForest,
                            ),
                          ),
                        ),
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
                        'To',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: _kDarkForest,
                        ),
                      ),
                      const SizedBox(height: 6),
                      InkWell(
                        onTap: () async {
                          final date = await _showClinicDatePicker(
                            context: context,
                            initialDate: DateTime.now(),
                            firstDate: DateTime(2022),
                            lastDate: DateTime(2030),
                          );
                          if (date != null) {
                            setState(() {
                              _endDate = DateFormat('yyyy-MM-dd').format(date);
                              _endDateCtrl.text = DateFormat(
                                'MM/dd/yyyy',
                              ).format(date);
                            });
                            _fetchEnquiries();
                          }
                        },
                        child: InputDecorator(
                          decoration: InputDecoration(
                            hintText: 'MM/DD/YYYY',
                            suffixIcon: const Icon(
                              Icons.calendar_today_outlined,
                              size: 16,
                              color: Colors.grey,
                            ),
                            filled: true,
                            fillColor: Colors.white,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(
                                color: Color(BrandHex.tint2),
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(
                                color: Color(BrandHex.tint2),
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(
                                color: _kAppBarForest,
                                width: 1.5,
                              ),
                            ),
                          ),
                          child: Text(
                            _endDateCtrl.text.isEmpty
                                ? 'MM/DD/YYYY'
                                : _endDateCtrl.text,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: _endDateCtrl.text.isEmpty
                                  ? Colors.grey
                                  : _kDarkForest,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Receptionist dropdown styled with clinic theme
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Receptionist',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: _kDarkForest,
                  ),
                ),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  value: _selectedStaff.isEmpty ? '' : _selectedStaff,
                  isExpanded: true,
                  dropdownColor: const Color(0xFFFAF9F5),
                  borderRadius: BorderRadius.circular(16),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: Color(BrandHex.tint2)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: Color(BrandHex.tint2)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(
                        color: _kAppBarForest,
                        width: 1.5,
                      ),
                    ),
                  ),
                  selectedItemBuilder: (ctx) {
                    final staffList = _staffList.isNotEmpty
                        ? _staffList
                        : [
                            {'_id': 'rec_1', 'name': 'Asha Patil'},
                            {'_id': 'rec_2', 'name': 'Neha Joshi'},
                          ];
                    final list = <Widget>[
                      const Text(
                        'All Receptionists',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: _kDarkForest,
                        ),
                      ),
                    ];
                    for (var s in staffList) {
                      final sName = _formatReceptionistName(s);
                      list.add(
                        Text(
                          sName,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: _kDarkForest,
                          ),
                        ),
                      );
                    }
                    return list;
                  },
                  items: [
                    DropdownMenuItem(
                      value: '',
                      child: _buildThemedDropdownRow(
                        'All Receptionists',
                        _selectedStaff.isEmpty,
                      ),
                    ),
                    ...(_staffList.isNotEmpty
                            ? _staffList
                            : [
                                {'_id': 'rec_1', 'name': 'Asha Patil'},
                                {'_id': 'rec_2', 'name': 'Neha Joshi'},
                              ])
                        .map((s) {
                          final sId = (s['_id'] ?? s['id'] ?? '').toString();
                          final sName = _formatReceptionistName(s);
                          return DropdownMenuItem<String>(
                            value: sId,
                            child: _buildThemedDropdownRow(
                              sName,
                              _selectedStaff == sId,
                            ),
                          );
                        }),
                  ],
                  onChanged: (v) {
                    setState(() => _selectedStaff = v ?? '');
                    _fetchEnquiries();
                  },
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Action row: Clear filters, Excel, PDF, CSV
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                InkWell(
                  onTap: () {
                    setState(() {
                      _searchCtrl.clear();
                      _searchTerm = '';
                      _startDate = '';
                      _endDate = '';
                      _selectedStaff = '';
                      _filterStatus = 'All';
                      _startDateCtrl.clear();
                      _endDateCtrl.clear();
                    });
                    _fetchEnquiries();
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.refresh_rounded,
                          size: 16,
                          color: _kMutedForest,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'Clear filters',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: _kDarkForest,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Excel button
                    InkWell(
                      onTap: _exportToExcel,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: _kPillGreenBg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(BrandHex.tint8)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.download_rounded,
                              size: 13,
                              color: _kPillGreenText,
                            ),
                            SizedBox(width: 3),
                            Text(
                              'Excel',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: _kPillGreenText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    // PDF button
                    InkWell(
                      onTap: _exportToPDF,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: _kPillRedBg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFFFCDD2)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.picture_as_pdf_rounded,
                              size: 13,
                              color: _kPillRedText,
                            ),
                            SizedBox(width: 3),
                            Text(
                              'PDF',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: _kPillRedText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    // CSV button
                    InkWell(
                      onTap: _exportToCSV,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: _kPillGreenBg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(BrandHex.tint8)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.download_rounded,
                              size: 13,
                              color: _kPillGreenText,
                            ),
                            SizedBox(width: 3),
                            Text(
                              'CSV',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: _kPillGreenText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ── Enquiry Card ────────────────────────────────────────────────────────────

  Widget _buildEnquiryCard(dynamic e) {
    final id = (e['_id'] ?? '').toString();
    if (id.isNotEmpty) {
      _cardKeys.putIfAbsent(id, () => GlobalKey());
    }
    final isHighlighted = id == _highlightedEnquiryId;

    final name = (e['fullName'] ?? '').toString();
    final isConverted = e is Map && isEnquiryConverted(e);
    final status = (e['status'] ?? 'New').toString();
    final initials = name.isNotEmpty
        ? name
              .trim()
              .split(' ')
              .map((s) => s.isNotEmpty ? s[0] : '')
              .take(2)
              .join('')
              .toUpperCase()
        : 'EN';

    final inquiryType = (e['inquiryType'] ?? e['EnquiryType'] ?? 'Training')
        .toString();
    final fitnessGoal = (e['fitnessGoal'] ?? 'General Fitness').toString();
    final workoutTime = (e['preferredWorkoutTime'] ?? 'Any time').toString();

    return AnimatedContainer(
      key: id.isNotEmpty ? _cardKeys[id] : null,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      margin: const EdgeInsets.only(bottom: 14),
      transform: Matrix4.translationValues(0, isHighlighted ? -3.0 : 0.0, 0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isHighlighted ? const Color(0xFF16A34A) : _kCardBorder,
          width: isHighlighted ? 1.6 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: isHighlighted ? const Color(0x2216A34A) : _kCardShadow,
            blurRadius: isHighlighted ? 16 : 12,
            offset: Offset(0, isHighlighted ? 6 : 4),
          ),
        ],
      ),
      child: Semantics(
        label: 'Enquiry for $name, status $status. Tap to view details.',
        button: true,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => _showViewModal(e),
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Row 1: Avatar, Name, Phone, Email, City + Status Pill
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Initials Avatar
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: _kAppBarForest,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          initials,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AnimatedDefaultTextStyle(
                              duration: const Duration(milliseconds: 200),
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: isHighlighted
                                    ? const Color(0xFF16A34A)
                                    : _kDarkForest,
                              ),
                              child: Text(name.isEmpty ? 'Visitor' : name),
                            ),
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                const Icon(
                                  Icons.phone_outlined,
                                  size: 13,
                                  color: Colors.grey,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    _maskPhone(e['mobileNumber']),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF64748B),
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                const Icon(
                                  Icons.email_outlined,
                                  size: 13,
                                  color: Colors.grey,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    _maskEmail(e['email']),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF64748B),
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            if (e['city'] != null &&
                                e['city'].toString().isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.location_on_outlined,
                                    size: 13,
                                    color: Colors.grey,
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      e['city'].toString(),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFF64748B),
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      // Status Pill with clinic themed popup
                      _buildStatusPill(e, status),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Row 2: Badges (Type, Goal, Workout Time)
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _buildChipTag(
                        inquiryType,
                        _kPillGreenBg,
                        _kPillGreenText,
                      ),
                      _buildChipTag(
                        fitnessGoal,
                        _kPillGreenBg,
                        _kPillGreenText,
                      ),
                      _buildChipTag(
                        workoutTime,
                        _kPillAmberBg,
                        _kPillAmberText,
                      ),
                      if (e['appointment'] is Map &&
                          e['appointment']['scheduledDate'] != null)
                        _buildChipTag(
                          '📅 ${formatDate(e['appointment']['scheduledDate'])}${e['appointment']['timeSlot'] != null ? ' · ${e['appointment']['timeSlot'].toString().split(RegExp(r'\s*[-–]\s*')).first}' : ''}',
                          const Color(BrandHex.staffTintSoft),
                          const Color(BrandHex.staffDeep),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Row 3: quick icons + responsive Follow-up / Convert / View.
                  _EnquiryCardActions(
                    name: name.isEmpty ? 'Visitor' : name,
                    converted: isConverted,
                    hasAppointment:
                        e['appointment'] is Map &&
                        e['appointment']['scheduledDate'] != null,
                    onFollowUp: () =>
                        _showFollowUpModal(Map<String, dynamic>.from(e as Map)),
                    onConvert: () => _showConvertModal(e),
                    onView: () => _showViewModal(e),
                    onWhatsApp: () => openEnquiryWhatsApp(context, e as Map),
                    onSchedule: () => _scheduleAppointment(e),
                    onDelete: () => _showDeleteConfirm(id),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusPill(dynamic e, String current) {
    Color bg = _kPillGreenBg;
    Color fg = _kPillGreenText;
    final lower = current.toLowerCase();
    if (lower == 'follow-up') {
      bg = _kPillAmberBg;
      fg = _kPillAmberText;
    } else if (lower == 'not interested' || lower == 'cold') {
      bg = _kPillRedBg;
      fg = _kPillRedText;
    }

    return Semantics(
      label: 'Status $current. Tap to change status.',
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showStatusMenu(context, e, current),
          borderRadius: BorderRadius.circular(16),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: fg.withValues(alpha: 0.2)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  current,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: fg,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: fg),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatReceptionistName(dynamic staff) {
    if (staff == null) return 'Receptionist';
    String raw = '';
    String? role;
    if (staff is Map) {
      raw = (staff['name'] ?? staff['fullName'] ?? staff['username'] ?? '')
          .toString()
          .trim();
      role = staff['role']?.toString().trim();
    } else if (staff is String) {
      raw = staff.trim();
    }
    if (raw.isEmpty ||
        raw.toLowerCase() == 'unknown' ||
        raw.toLowerCase() == 'n/a') {
      return (role != null && role.isNotEmpty && !role.contains('@'))
          ? role
          : 'Receptionist';
    }
    // If the raw name is an email address or username formatted as email
    if (raw.contains('@')) {
      final prefix = raw.split('@').first.toLowerCase();
      // If it contains receptionist keywords (e.g. rece, receptionist, frontdesk)
      if (prefix.startsWith('rece') ||
          prefix.contains('recept') ||
          prefix.contains('frontdesk')) {
        return 'Receptionist';
      }
      if (prefix == 'admin') {
        return 'Clinic Admin';
      }
      if (role != null && role.isNotEmpty && !role.contains('@')) {
        return role;
      }
      // If prefix looks like a personal name, e.g. "snehal.desale" or "pooja_gaikwad"
      final words = prefix
          .split(RegExp(r'[._\-]'))
          .map((w) => w.replaceAll(RegExp(r'\d+'), '').trim())
          .where((w) => w.isNotEmpty)
          .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
          .toList();
      if (words.isNotEmpty) {
        return words.join(' ');
      }
      return 'Receptionist';
    }
    // Clean and title-case clean names
    final words = raw.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).map((w) {
      if (w.length <= 1) return w.toUpperCase();
      return w[0].toUpperCase() + w.substring(1).toLowerCase();
    }).toList();
    return words.isNotEmpty ? words.join(' ') : 'Receptionist';
  }

  void _mergeAssignedStaff(List<dynamic> enquiries) {
    if (enquiries.isEmpty) return;
    final existingIds = <String>{};
    for (var s in _staffList) {
      final id = (s['_id'] ?? s['id'] ?? '').toString();
      if (id.isNotEmpty) existingIds.add(id);
    }
    bool added = false;
    final updatedList = List<dynamic>.from(_staffList);
    for (var e in enquiries) {
      if (e is Map) {
        final assigned = e['assignedToStaff'];
        if (assigned is Map) {
          final id = (assigned['_id'] ?? assigned['id'] ?? '').toString();
          if (id.isNotEmpty && !existingIds.contains(id)) {
            existingIds.add(id);
            updatedList.add(assigned);
            added = true;
          }
        }
      }
    }
    if (added && mounted) {
      setState(() => _staffList = updatedList);
    }
  }

  Widget _buildThemedDropdownRow(String label, bool isSelected) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isSelected ? _kPillGreenBg : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? _kAppBarForest : _kDarkForest,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (isSelected)
            const Icon(Icons.check_rounded, color: _kAccentGreen, size: 18),
        ],
      ),
    );
  }

  Widget _buildChipTag(String label, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(40),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _kCardBorder),
      ),
      child: Column(
        children: [
          const Icon(Icons.search_off_rounded, size: 54, color: Colors.grey),
          const SizedBox(height: 12),
          const Text(
            'No enquiries found',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: _kDarkForest,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Try adjusting filters or tap "+ Add Enquiry"',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: _kAppBarForest,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            icon: const Icon(Icons.add, size: 16),
            label: const Text('Add New Enquiry'),
            onPressed: _openAddEnquiryScreen,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 3D Stat Card Artwork Widget
// ─────────────────────────────────────────────────────────────────────────────

class _StatArtwork3D extends StatelessWidget {
  final String type;
  const _StatArtwork3D({Key? key, required this.type}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 48,
      height: 48,
      child: CustomPaint(painter: _Stat3DPainter(type: type)),
    );
  }
}

class _Stat3DPainter extends CustomPainter {
  final String type;
  _Stat3DPainter({required this.type});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    if (type == 'total') {
      // 3D Magnifying Glass with bright green rim, reflective lens, and angled handle
      final rimPaint = Paint()
        ..shader =
            const LinearGradient(
              colors: [Color(0xFF86EFAC), Color(0xFF22C55E), Color(0xFF15803D)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ).createShader(
              Rect.fromCircle(center: Offset(cx - 4, cy - 4), radius: 18),
            )
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.5;

      final lensPaint = Paint()
        ..shader =
            const RadialGradient(
              colors: [Color(0xFFDCFCE7), Color(0xFFBBF7D0)],
              center: Alignment(-0.3, -0.3),
            ).createShader(
              Rect.fromCircle(center: Offset(cx - 4, cy - 4), radius: 14),
            )
        ..style = PaintingStyle.fill;

      // Handle
      final handlePaint = Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF22C55E), Color(0xFF15803D), Color(0xFF0F5132)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(Rect.fromLTWH(cx + 4, cy + 4, 16, 16))
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 6.0;

      canvas.drawLine(
        Offset(cx + 6, cy + 6),
        Offset(cx + 18, cy + 18),
        handlePaint,
      );
      canvas.drawCircle(Offset(cx - 4, cy - 4), 14, lensPaint);
      canvas.drawCircle(Offset(cx - 4, cy - 4), 14, rimPaint);

      // Specular shine arc on lens
      final shinePaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.8)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2.0;
      canvas.drawArc(
        Rect.fromCircle(center: Offset(cx - 4, cy - 4), radius: 10),
        -math.pi * 0.75,
        math.pi * 0.5,
        false,
        shinePaint,
      );
    } else if (type == 'converted') {
      // 3D Emerald Green Sphere with checkmark
      final spherePaint = Paint()
        ..shader = const RadialGradient(
          colors: [
            Color(0xFF86EFAC),
            Color(0xFF22C55E),
            Color(0xFF15803D),
            Color(0xFF064E3B),
          ],
          stops: [0.0, 0.35, 0.75, 1.0],
          center: Alignment(-0.35, -0.35),
        ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: 20));

      final shadowPaint = Paint()
        ..color = const Color(0x33102C20)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);

      canvas.drawCircle(Offset(cx, cy + 3), 18, shadowPaint);
      canvas.drawCircle(Offset(cx, cy), 19, spherePaint);

      // Checkmark
      final checkPaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 3.5;

      final path = Path()
        ..moveTo(cx - 7, cy)
        ..lineTo(cx - 2, cy + 6)
        ..lineTo(cx + 8, cy - 5);
      canvas.drawPath(path, checkPaint);

      // Specular highlight spot
      final specPaint = Paint()..color = Colors.white.withValues(alpha: 0.6);
      canvas.drawCircle(Offset(cx - 6, cy - 6), 3, specPaint);
    } else if (type == 'not_converted') {
      // 3D Warm Orange/Amber Upward Zigzag Arrow
      final shadowPaint = Paint()
        ..color = const Color(0x28000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);

      final arrowPaint = Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFFED7AA), Color(0xFFF97316), Color(0xFFC2410C)],
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
        ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: 20))
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 5.5;

      final p = Path()
        ..moveTo(cx - 16, cy + 12)
        ..lineTo(cx - 6, cy + 2)
        ..lineTo(cx + 2, cy + 7)
        ..lineTo(cx + 14, cy - 8);

      canvas.drawPath(p, shadowPaint);
      canvas.drawPath(p, arrowPaint);

      // Arrow head
      final headPath = Path()
        ..moveTo(cx + 6, cy - 8)
        ..lineTo(cx + 15, cy - 9)
        ..lineTo(cx + 14, cy);
      canvas.drawPath(headPath, arrowPaint);
    } else {
      // 3D Warm Orange/Amber % Sign
      final paint = Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFFED7AA), Color(0xFFF97316), Color(0xFFC2410C)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: 20));

      final slashPaint = Paint()
        ..shader = paint.shader
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 4.5;

      canvas.drawLine(
        Offset(cx + 12, cy - 12),
        Offset(cx - 12, cy + 12),
        slashPaint,
      );

      // Upper sphere
      canvas.drawCircle(Offset(cx - 8, cy - 8), 5.5, paint);
      final whiteDot = Paint()..color = Colors.white.withValues(alpha: 0.7);
      canvas.drawCircle(Offset(cx - 9.5, cy - 9.5), 1.8, whiteDot);

      // Lower sphere
      canvas.drawCircle(Offset(cx + 8, cy + 8), 5.5, paint);
      canvas.drawCircle(Offset(cx + 6.5, cy + 6.5), 1.8, whiteDot);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ─────────────────────────────────────────────────────────────────────────────
// Enquiry Insights Carousel (Combines Status Bars & Donut in 1 Swipeable Card)
// ─────────────────────────────────────────────────────────────────────────────

class _EnquiryInsightsCarousel extends StatefulWidget {
  final Map<String, dynamic>? stats;
  final int totalCount;

  const _EnquiryInsightsCarousel({
    Key? key,
    required this.stats,
    required this.totalCount,
  }) : super(key: key);

  @override
  State<_EnquiryInsightsCarousel> createState() =>
      _EnquiryInsightsCarouselState();
}

class _EnquiryInsightsCarouselState extends State<_EnquiryInsightsCarousel>
    with TickerProviderStateMixin {
  late final PageController _pageController;
  int _currentPage = 0;

  late final AnimationController _barsController;
  late final AnimationController _donutController;
  int? _tappedBarIndex;
  int? _selectedDonutSegment;
  bool _donutPlayed = false;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();

    _barsController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _barsController.forward();

    _donutController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
  }

  @override
  void didUpdateWidget(covariant _EnquiryInsightsCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stats != widget.stats) {
      _barsController.reset();
      _barsController.forward();
      if (_donutPlayed) {
        _donutController.reset();
        _donutController.forward();
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    _barsController.dispose();
    _donutController.dispose();
    super.dispose();
  }

  void _onPageChanged(int index) {
    setState(() => _currentPage = index);
    if (index == 1 && !_donutPlayed) {
      _donutPlayed = true;
      _donutController.forward();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _kCardBorder),
        boxShadow: const [
          BoxShadow(color: _kCardShadow, blurRadius: 14, offset: Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header row with Icon, Title, and Slide Counter (1/2 or 2/2)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: _kPillGreenBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.bar_chart_rounded,
                        color: _kAppBarForest,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Enquiry Insights',
                        style: _kSectionHeadingStyle,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _kBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _kCardBorder),
                ),
                child: Text(
                  '${_currentPage + 1}/2',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: _kMutedForest,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Swipeable Chart View (Horizontal PageView with smooth vertical passthrough)
          SizedBox(
            height: 185,
            child: PageView(
              controller: _pageController,
              onPageChanged: _onPageChanged,
              physics: const ClampingScrollPhysics(),
              children: [_buildSlide1StatusBars(), _buildSlide2Donut()],
            ),
          ),

          const SizedBox(height: 12),

          // Two Indicator Dots Below
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: _currentPage == 0 ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: _currentPage == 0
                      ? _kAppBarForest
                      : const Color(BrandHex.tint8),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 6),
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: _currentPage == 1 ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: _currentPage == 1
                      ? _kAppBarForest
                      : const Color(BrandHex.tint8),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Slide 1: Enquiries by status ─────────────────────────────────────────────

  Widget _buildSlide1StatusBars() {
    // Real data only — no placeholder counts.
    final items = widget.stats?['byStatus'] as List? ?? const [];
    if (items.isEmpty) return _emptyInsight('Enquiries by status');

    final maxCount = items.fold<int>(1, (max, item) {
      final c = (item['count'] as num?)?.toInt() ?? 0;
      return c > max ? c : max;
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Enquiries by status',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: _kDarkForest,
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ListView.builder(
            itemCount: items.length,
            physics: const ClampingScrollPhysics(),
            itemBuilder: (context, index) {
              final item = items[index];
              final label = (item['_id'] ?? 'Status').toString();
              final count = (item['count'] as num?)?.toInt() ?? 0;
              final isTapped = _tappedBarIndex == index;

              final start = (index * 60 / 700).clamp(0.0, 1.0);
              final end = ((index * 60 + 500) / 700).clamp(0.0, 1.0);
              final curve = CurvedAnimation(
                parent: _barsController,
                curve: Interval(start, end, curve: Curves.easeOutCubic),
              );

              return AnimatedBuilder(
                animation: curve,
                builder: (context, _) {
                  final progress = curve.value;
                  final barRatio = maxCount > 0 ? (count / maxCount) : 0.0;

                  return InkWell(
                    onTap: () {
                      setState(() {
                        _tappedBarIndex = isTapped ? null : index;
                      });
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              SizedBox(
                                width: 55,
                                child: Text(
                                  label,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: isTapped
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                    color: isTapped
                                        ? _kAppBarForest
                                        : _kDarkForest,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Stack(
                                  children: [
                                    // Track
                                    Container(
                                      height: 14,
                                      decoration: BoxDecoration(
                                        color: const Color(BrandHex.tint5),
                                        borderRadius: BorderRadius.circular(7),
                                      ),
                                    ),
                                    // Animated Green Fill
                                    FractionallySizedBox(
                                      widthFactor: (barRatio * progress).clamp(
                                        0.02,
                                        1.0,
                                      ),
                                      child: Container(
                                        height: 14,
                                        decoration: BoxDecoration(
                                          gradient: const LinearGradient(
                                            colors: [
                                              Color(0xFF15803D),
                                              Color(0xFF22C55E),
                                            ],
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            7,
                                          ),
                                          boxShadow: isTapped
                                              ? [
                                                  BoxShadow(
                                                    color: const Color(
                                                      0xFF22C55E,
                                                    ).withValues(alpha: 0.5),
                                                    blurRadius: 6,
                                                    offset: const Offset(0, 2),
                                                  ),
                                                ]
                                              : null,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                '$count',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: isTapped
                                      ? _kAppBarForest
                                      : _kDarkForest,
                                ),
                              ),
                            ],
                          ),
                          if (isTapped) ...[
                            const SizedBox(height: 4),
                            Padding(
                              padding: const EdgeInsets.only(left: 63.0),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: _kPillGreenBg,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: const Color(BrandHex.tint8),
                                  ),
                                ),
                                child: Text(
                                  '$label: $count enquiries (${widget.totalCount > 0 ? ((count / widget.totalCount) * 100).toStringAsFixed(1) : 100}%)',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: _kAppBarForest,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _emptyInsight(String title) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: _kDarkForest,
        ),
      ),
      const Expanded(
        child: Center(
          child: Text(
            'No enquiry data yet',
            style: TextStyle(fontSize: 13, color: _kMutedForest),
          ),
        ),
      ),
    ],
  );

  // ── Slide 2: Enquiry types distribution ─────────────────────────────────────

  Widget _buildSlide2Donut() {
    // Real data only — no placeholder counts.
    final items = widget.stats?['byInquiryType'] as List? ?? const [];

    final int total = items.fold<int>(
      0,
      (sum, i) => sum + ((i['count'] as num?)?.toInt() ?? 0),
    );
    if (total == 0) return _emptyInsight('Enquiry types distribution');

    final colors = [
      const Color(0xFF15803D),
      const Color(0xFF84CC16),
      const Color(0xFFF97316),
      const Color(0xFF3B82F6),
      const Color(0xFFA855F7),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Enquiry types distribution',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: _kDarkForest,
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Donut with interactive touch detection
              GestureDetector(
                onTapDown: (details) =>
                    _handleDonutTouch(details.localPosition, items, total),
                child: SizedBox(
                  width: 110,
                  height: 110,
                  child: AnimatedBuilder(
                    animation: _donutController,
                    builder: (context, _) {
                      return CustomPaint(
                        painter: _DonutChartPainter(
                          items: items,
                          total: total,
                          progress: _donutController.value,
                          selectedSegment: _selectedDonutSegment,
                          colors: colors,
                        ),
                        child: Center(
                          child: Container(
                            width: 48,
                            height: 48,
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Color(0x10000000),
                                  blurRadius: 6,
                                  offset: Offset(0, 2),
                                ),
                              ],
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              _selectedDonutSegment != null
                                  ? '${items[_selectedDonutSegment!]['count']}'
                                  : '$total',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: _kDarkForest,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(width: 16),
              // Legend List
              Expanded(
                child: ListView.builder(
                  shrinkWrap: true,
                  physics: const ClampingScrollPhysics(),
                  itemCount: items.length,
                  itemBuilder: (context, i) {
                    final item = items[i];
                    final name = (item['_id'] ?? 'Type').toString();
                    final count = (item['count'] as num?)?.toInt() ?? 0;
                    final pct = total > 0
                        ? ((count / total) * 100).round()
                        : 100;
                    final isSel = _selectedDonutSegment == i;
                    final color = colors[i % colors.length];

                    return InkWell(
                      onTap: () {
                        setState(() {
                          _selectedDonutSegment = isSel ? null : i;
                        });
                      },
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4.0),
                        child: Row(
                          children: [
                            Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: color,
                                shape: BoxShape.circle,
                                border: isSel
                                    ? Border.all(color: _kDarkForest, width: 2)
                                    : null,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                name,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: isSel
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  color: _kDarkForest,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '$pct%',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: isSel ? color : _kDarkForest,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _handleDonutTouch(Offset localPos, List items, int total) {
    const center = Offset(55, 55);
    final dx = localPos.dx - center.dx;
    final dy = localPos.dy - center.dy;
    final dist = math.sqrt(dx * dx + dy * dy);

    if (dist < 20 || dist > 58) {
      if (_selectedDonutSegment != null) {
        setState(() => _selectedDonutSegment = null);
      }
      return;
    }

    double angle = math.atan2(dy, dx) + (math.pi / 2);
    if (angle < 0) angle += 2 * math.pi;

    double cumulative = 0.0;
    for (int i = 0; i < items.length; i++) {
      final count = (items[i]['count'] as num?)?.toDouble() ?? 0.0;
      final sweep = total > 0 ? (count / total) * 2 * math.pi : 2 * math.pi;
      if (angle >= cumulative && angle < cumulative + sweep) {
        if (_selectedDonutSegment != i) {
          setState(() => _selectedDonutSegment = i);
        }
        return;
      }
      cumulative += sweep;
    }
  }
}

class _DonutChartPainter extends CustomPainter {
  final List items;
  final int total;
  final double progress;
  final int? selectedSegment;
  final List<Color> colors;

  _DonutChartPainter({
    required this.items,
    required this.total,
    required this.progress,
    required this.selectedSegment,
    required this.colors,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    const radius = 42.0;
    const strokeWidth = 16.0;

    // Background track ring
    final trackPaint = Paint()
      ..color = const Color(BrandHex.tint5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);

    if (items.isEmpty || total <= 0) return;

    // Clockwise sweep starting from 12 o'clock (-pi/2)
    double startAngle = -math.pi / 2;
    final totalSweepAllowed = 2 * math.pi * progress;
    double accumulatedSweep = 0.0;

    for (int i = 0; i < items.length; i++) {
      final count = (items[i]['count'] as num?)?.toDouble() ?? 0.0;
      final segSweep = (count / total) * (2 * math.pi);
      final isSel = selectedSegment == i;

      final paint = Paint()
        ..color = colors[i % colors.length]
        ..style = PaintingStyle.stroke
        ..strokeWidth = isSel ? strokeWidth + 4 : strokeWidth
        ..strokeCap = items.length == 1 ? StrokeCap.round : StrokeCap.butt;

      // Draw segment up to current animation progress
      if (accumulatedSweep < totalSweepAllowed) {
        final drawSweep = math.min(
          segSweep,
          totalSweepAllowed - accumulatedSweep,
        );
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: radius),
          startAngle,
          drawSweep,
          false,
          paint,
        );
      }

      startAngle += segSweep;
      accumulatedSweep += segSweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutChartPainter old) {
    return old.progress != progress ||
        old.selectedSegment != selectedSegment ||
        old.items != items;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Enquiry card actions
// ─────────────────────────────────────────────────────────────────────────────

/// Card footer: WhatsApp / Schedule / ⋮ icons, then Follow-up, Convert and
/// View. The three labelled buttons share a row only when their labels fit at
/// the current text size; otherwise they stack full-width, so nothing
/// overlaps or clips at large "Aa" sizes.
class _EnquiryCardActions extends StatelessWidget {
  const _EnquiryCardActions({
    required this.name,
    required this.converted,
    required this.hasAppointment,
    required this.onFollowUp,
    required this.onConvert,
    required this.onView,
    required this.onWhatsApp,
    required this.onSchedule,
    required this.onDelete,
  });

  final String name;
  final bool converted, hasAppointment;
  final VoidCallback onFollowUp,
      onConvert,
      onView,
      onWhatsApp,
      onSchedule,
      onDelete;

  static const _labelStyle = TextStyle(
    fontWeight: FontWeight.w700,
    fontSize: 13,
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _iconAction(
              key: const Key('enquiry_whatsapp'),
              icon: Icons.chat_rounded,
              tooltip: 'WhatsApp $name',
              fg: const Color(0xFF15803D),
              bg: const Color(BrandHex.tint9),
              onTap: onWhatsApp,
            ),
            const SizedBox(width: 8),
            if (!converted)
              _iconAction(
                key: const Key('enquiry_schedule'),
                icon: hasAppointment
                    ? Icons.edit_calendar_rounded
                    : Icons.event_available_rounded,
                tooltip: hasAppointment
                    ? 'Reschedule appointment'
                    : 'Schedule appointment',
                fg: const Color(BrandHex.staffDeep),
                bg: const Color(BrandHex.staffTintSoft),
                onTap: onSchedule,
              ),
            const Spacer(),
            _moreMenu(context),
          ],
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, box) => _mainButtons(context, box.maxWidth),
        ),
      ],
    );
  }

  Widget _mainButtons(BuildContext context, double width) {
    final scaler = MediaQuery.textScalerOf(context);
    double labelWidth(String t) {
      final p = TextPainter(
        text: TextSpan(text: t, style: _labelStyle),
        textDirection: Directionality.of(context),
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      return p.width;
    }

    // Horizontal padding (2*8) + border (3) + icon (16) + gap (6) + subpixel cushion (6).
    const chrome = 47.0;
    const gap = 8.0;
    final labels = ['Follow-up', converted ? 'Converted' : 'Convert', 'View'];
    final wFollow = labelWidth(labels[0]) + chrome;
    final wConvert = labelWidth(labels[1]) + chrome;
    final wView = labelWidth(labels[2]) + chrome;

    final fitsAllOneRow = wFollow + wConvert + wView + (2 * gap) <= width;
    final fitsTwoOnFirstRow = wFollow + wConvert + gap <= width;

    final buttons = [
      _button(
        key: const Key('enquiry_followup_btn'),
        label: labels[0],
        icon: Icons.calendar_month_outlined,
        semantics: 'Manage follow-up for $name',
        onTap: converted ? null : onFollowUp,
      ),
      _button(
        key: const Key('enquiry_convert_btn'),
        label: labels[1],
        icon: Icons.check_circle_outline_rounded,
        semantics: converted
            ? '$name already converted'
            : 'Convert $name to member',
        onTap: converted ? null : onConvert,
        primary: true,
      ),
      _button(
        key: const Key('enquiry_view_btn'),
        label: labels[2],
        icon: Icons.visibility_outlined,
        semantics: 'View details for $name',
        onTap: onView,
      ),
    ];

    if (fitsAllOneRow) {
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(flex: wFollow.ceil(), child: buttons[0]),
            const SizedBox(width: gap),
            Expanded(flex: wConvert.ceil(), child: buttons[1]),
            const SizedBox(width: gap),
            Expanded(flex: wView.ceil(), child: buttons[2]),
          ],
        ),
      );
    }

    if (fitsTwoOnFirstRow) {
      return Column(
        key: const Key('enquiry_actions_stacked'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: wFollow.ceil(), child: buttons[0]),
                const SizedBox(width: gap),
                Expanded(flex: wConvert.ceil(), child: buttons[1]),
              ],
            ),
          ),
          const SizedBox(height: gap),
          buttons[2],
        ],
      );
    }

    return Column(
      key: const Key('enquiry_actions_stacked'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        buttons[0],
        const SizedBox(height: gap),
        buttons[1],
        const SizedBox(height: gap),
        buttons[2],
      ],
    );
  }

  Widget _button({
    required Key key,
    required String label,
    required IconData icon,
    required String semantics,
    required VoidCallback? onTap,
    bool primary = false,
  }) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
    );
    const pad = EdgeInsets.symmetric(horizontal: 8, vertical: 10);
    final iconColor = primary
        ? (onTap == null ? _kPillGreenText : Colors.white)
        : (onTap == null ? Colors.grey : _kAppBarForest);
    final child = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(icon, size: 16, color: iconColor),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            style: _labelStyle,
            textAlign: TextAlign.center,
            maxLines: 2,
            softWrap: true,
          ),
        ),
      ],
    );
    return Semantics(
      label: semantics,
      button: true,
      excludeSemantics: true,
      child: primary
          ? ElevatedButton(
              key: key,
              style: ElevatedButton.styleFrom(
                backgroundColor: _kAppBarForest,
                foregroundColor: Colors.white,
                disabledBackgroundColor: _kPillGreenBg,
                disabledForegroundColor: _kPillGreenText,
                elevation: 0,
                minimumSize: const Size(0, 48),
                padding: pad,
                shape: shape,
              ),
              onPressed: onTap,
              child: child,
            )
          : OutlinedButton(
              key: key,
              style: OutlinedButton.styleFrom(
                foregroundColor: _kDarkForest,
                side: const BorderSide(color: Color(BrandHex.tint8), width: 1.2),
                minimumSize: const Size(0, 48),
                padding: pad,
                shape: shape,
              ),
              onPressed: onTap,
              child: child,
            ),
    );
  }

  Widget _iconAction({
    required Key key,
    required IconData icon,
    required String tooltip,
    required Color fg,
    required Color bg,
    required VoidCallback onTap,
  }) => Tooltip(
    message: tooltip,
    child: Material(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Semantics(
          button: true,
          label: tooltip,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(icon, size: 21, color: fg),
          ),
        ),
      ),
    ),
  );

  Widget _moreMenu(BuildContext context) {
    PopupMenuItem<String> item(
      String v,
      IconData icon,
      String label, {
      Color color = _kDarkForest,
      bool enabled = true,
    }) => PopupMenuItem<String>(
      value: v,
      enabled: enabled,
      height: 46,
      child: Row(
        children: [
          Icon(icon, size: 19, color: enabled ? color : Colors.grey),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: enabled ? color : Colors.grey,
              ),
            ),
          ),
        ],
      ),
    );

    return PopupMenuButton<String>(
      key: const Key('enquiry_more'),
      tooltip: 'More actions for $name',
      color: Colors.white,
      surfaceTintColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: _kCardBorder),
      ),
      icon: const Icon(Icons.more_vert_rounded, color: _kDarkForest),
      onSelected: (v) {
        switch (v) {
          case 'view':
            onView();
          case 'followup':
            onFollowUp();
          case 'convert':
            onConvert();
          case 'schedule':
            onSchedule();
          case 'whatsapp':
            onWhatsApp();
          case 'delete':
            onDelete();
        }
      },
      itemBuilder: (_) => [
        item('view', Icons.visibility_outlined, 'View Details'),
        item(
          'followup',
          Icons.event_repeat_rounded,
          'Follow-up',
          enabled: !converted,
        ),
        item(
          'convert',
          Icons.person_add_alt_1_rounded,
          converted ? 'Already Converted' : 'Convert to Member',
          enabled: !converted,
        ),
        item(
          'schedule',
          Icons.event_available_rounded,
          hasAppointment ? 'Reschedule Appointment' : 'Schedule Appointment',
          enabled: !converted,
        ),
        item(
          'whatsapp',
          Icons.chat_rounded,
          'WhatsApp',
          color: const Color(0xFF15803D),
        ),
        const PopupMenuDivider(),
        item(
          'delete',
          Icons.delete_outline_rounded,
          'Delete',
          color: _kPillRedText,
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Add Enquiry Dedicated Screen (Matches media_1795413371474_024aea7a.jpg)
// ─────────────────────────────────────────────────────────────────────────────

class AddEnquiryScreen extends StatefulWidget {
  final List<dynamic> nutraGoals;
  final VoidCallback onEnquiryAdded;

  const AddEnquiryScreen({
    Key? key,
    required this.nutraGoals,
    required this.onEnquiryAdded,
  }) : super(key: key);

  @override
  State<AddEnquiryScreen> createState() => _AddEnquiryScreenState();
}

class _AddEnquiryScreenState extends State<AddEnquiryScreen> {
  final _nameCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  final _dobCtrl = TextEditingController();
  final _altMobileCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _followUpCtrl = TextEditingController();
  final _remarkCtrl = TextEditingController();

  String _gender = 'Male';
  String _inquiryType = 'Membership';
  String _fitnessGoal = 'Weight loss';
  String _preferredMembership = 'Undecided';
  String _workoutTime = 'Evening';
  DateTime? _followUpDate;
  DateTime? _dateOfBirth;
  bool _isSubmitting = false;
  String? _nameError;
  String? _mobileError;
  String? _emailError;
  String? _altMobileError;

  late List<String> _availableGoals;

  @override
  void initState() {
    super.initState();
    _initGoals();
  }

  void _initGoals() {
    final list = <String>[];
    for (var g in widget.nutraGoals) {
      final name = _cleanGoalName(g);
      if (name.isNotEmpty && !list.contains(name)) list.add(name);
    }
    // Ensure default goals exist
    for (var def in [
      'Weight loss',
      'General Fitness',
      'Muscle Building',
      'Fat Loss',
    ]) {
      if (!list.contains(def)) list.add(def);
    }
    _availableGoals = list;
    if (_availableGoals.isNotEmpty) {
      _fitnessGoal = _availableGoals.contains('Weight loss')
          ? 'Weight loss'
          : _availableGoals.first;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _mobileCtrl.dispose();
    _dobCtrl.dispose();
    _altMobileCtrl.dispose();
    _emailCtrl.dispose();
    _cityCtrl.dispose();
    _addressCtrl.dispose();
    _followUpCtrl.dispose();
    _remarkCtrl.dispose();
    super.dispose();
  }

  Future<void> _showAddGoalDialog() async {
    final goalCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Add Fitness Goal',
          style: TextStyle(fontWeight: FontWeight.bold, color: _kDarkForest),
        ),
        content: TextField(
          controller: goalCtrl,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'Goal Name',
            hintText: 'e.g. Posture Correction, Strength',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _kAppBarForest,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () async {
              final newGoal = goalCtrl.text.trim();
              if (newGoal.isEmpty) return;
              Navigator.pop(ctx);
              try {
                await ApiService.post(
                  ApiConstants.nutraPlanGoals,
                  data: {'name': newGoal},
                );
                setState(() {
                  if (!_availableGoals.contains(newGoal)) {
                    _availableGoals.add(newGoal);
                  }
                  _fitnessGoal = newGoal;
                });
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('✅ Added goal "$newGoal"'),
                      backgroundColor: _kAppBarForest,
                    ),
                  );
                }
              } catch (e) {
                // If API fails, keep locally in dropdown so admin can proceed
                setState(() {
                  if (!_availableGoals.contains(newGoal)) {
                    _availableGoals.add(newGoal);
                  }
                  _fitnessGoal = newGoal;
                });
              }
            },
            child: const Text('Add Goal'),
          ),
        ],
      ),
    );
  }

  Future<void> _submitEnquiry() async {
    final name = _nameCtrl.text.trim();
    final rawMobile = _mobileCtrl.text.trim();
    final cleanMobile = rawMobile.replaceAll(RegExp(r'\D'), '');
    final email = _emailCtrl.text.trim().toLowerCase();
    final altMobile = _altMobileCtrl.text.trim().replaceAll(RegExp(r'\D'), '');

    String? nameErr;
    String? mobileErr;
    String? emailErr;
    String? altMobileErr;

    if (name.isEmpty) {
      nameErr = 'Full name is required.';
    }
    if (cleanMobile.length != 10) {
      mobileErr = 'Enter a 10-digit mobile number.';
    }
    if (email.isNotEmpty && !RegExp(r'^\S+@\S+\.\S+$').hasMatch(email)) {
      emailErr = 'Please enter a valid email address.';
    }
    if (altMobile.isNotEmpty && altMobile.length != 10) {
      altMobileErr = 'Enter a 10-digit alternate mobile number.';
    }

    if (nameErr != null ||
        mobileErr != null ||
        emailErr != null ||
        altMobileErr != null) {
      setState(() {
        _nameError = nameErr;
        _mobileError = mobileErr;
        _emailError = emailErr;
        _altMobileError = altMobileErr;
      });
      if (nameErr != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please enter full name'),
            backgroundColor: Colors.red,
          ),
        );
      } else if (mobileErr != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(mobileErr), backgroundColor: Colors.red),
        );
      } else if (emailErr != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(emailErr), backgroundColor: Colors.red),
        );
      } else if (altMobileErr != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(altMobileErr), backgroundColor: Colors.red),
        );
      }
      return;
    }

    setState(() {
      _nameError = null;
      _mobileError = null;
      _emailError = null;
      _altMobileError = null;
      _isSubmitting = true;
    });

    final auth = Provider.of<AuthProvider>(context, listen: false);
    final user = auth.nutraUser;
    final orgId =
        (user?['organizationAssigned'] is Map
            ? user!['organizationAssigned']['_id']?.toString()
            : user?['organizationAssigned']?.toString()) ??
        user?['organizationId']?.toString() ??
        (user?['organization'] is Map
            ? user!['organization']['_id']?.toString()
            : user?['organization']?.toString()) ??
        user?['orgId']?.toString() ??
        '';

    final userId = (user?['_id'] ?? user?['id'])?.toString() ?? '';

    final payload = <String, dynamic>{
      'fullName': name,
      'mobileNumber': cleanMobile,
      if (orgId.isNotEmpty) 'organizationId': orgId,
      if (userId.isNotEmpty) 'assignedToStaff': userId,
      if (_gender.isNotEmpty) 'gender': _gender,
      if (_cityCtrl.text.trim().isNotEmpty) 'city': _cityCtrl.text.trim(),
      if (altMobile.isNotEmpty) 'alternateMobile': altMobile,
      if (email.isNotEmpty) 'email': email,
      if (_addressCtrl.text.trim().isNotEmpty)
        'address': _addressCtrl.text.trim(),
      if (_inquiryType.isNotEmpty) 'inquiryType': _inquiryType,
      if (_fitnessGoal.isNotEmpty) 'fitnessGoal': _fitnessGoal,
      if (_preferredMembership.isNotEmpty &&
          _preferredMembership != 'Undecided')
        'preferredMembership': _preferredMembership,
      if (_workoutTime.isNotEmpty) 'preferredWorkoutTime': _workoutTime,
      if (_followUpDate != null)
        'followUpDate': DateFormat('yyyy-MM-dd').format(_followUpDate!),
      if (_remarkCtrl.text.trim().isNotEmpty) ...{
        'notes': _remarkCtrl.text.trim(),
        'message': _remarkCtrl.text.trim(),
      },
      if (_dateOfBirth != null)
        'dateOfBirth': DateFormat('yyyy-MM-dd').format(_dateOfBirth!),
      'source': 'Walk-in',
    };

    try {
      dynamic res;
      try {
        res = await ApiService.post(ApiConstants.gymInquiries, data: payload);
      } catch (postErr) {
        if (postErr is DioException &&
            (postErr.response?.statusCode == 404 ||
                postErr.response?.statusCode == 401)) {
          res = await ApiService.post('/api/gym/inquiry/public', data: payload);
        } else {
          rethrow;
        }
      }

      if (res.data != null && res.data['success'] == true) {
        widget.onEnquiryAdded();
        if (mounted) {
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('✅ Enquiry submitted successfully!'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } else {
        final msg =
            res.data?['message']?.toString() ?? 'Failed to submit enquiry.';
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(msg), backgroundColor: Colors.red),
          );
        }
      }
    } catch (e) {
      String serverMsg = 'Failed to submit enquiry.';
      String? field;
      if (e is DioException && e.response?.data != null) {
        final d = e.response!.data;
        if (d is Map) {
          serverMsg = (d['message'] ?? d['error'] ?? serverMsg).toString();
          field = d['field']?.toString();
        } else if (d is String && d.isNotEmpty) {
          serverMsg = d;
        }
      } else {
        serverMsg = e.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
      }

      // Keep entered values and display specific error beside the offending field
      setState(() {
        if (field == 'mobileNumber' ||
            serverMsg.toLowerCase().contains('mobile')) {
          _mobileError = serverMsg;
        } else if (field == 'email' ||
            serverMsg.toLowerCase().contains('email')) {
          _emailError = serverMsg;
        } else if (field == 'fullName' ||
            serverMsg.toLowerCase().contains('name')) {
          _nameError = serverMsg;
        }
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(serverMsg),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      appBar: AppBar(
        backgroundColor: _kAppBarForest,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Colors.white,
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: _buildCircularClinicLogo(26),
            ),
            const SizedBox(width: 10),
            const Text(
              'Add Enquiry',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enquiry Form',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: _kDarkForest,
              ),
            ),
            const SizedBox(height: 16),

            // ── Card 1: Personal Information ──
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _kCardBorder),
                boxShadow: const [
                  BoxShadow(
                    color: _kCardShadow,
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: _kPillGreenBg,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.badge_rounded,
                          color: _kAppBarForest,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Personal Information',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: _kDarkForest,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  _buildFormField(
                    label: 'Full name',
                    hint: 'Enter full name',
                    controller: _nameCtrl,
                    errorText: _nameError,
                    onChanged: (_) {
                      if (_nameError != null) setState(() => _nameError = null);
                    },
                  ),
                  const SizedBox(height: 14),

                  _buildFormField(
                    label: 'Mobile number',
                    hint: '10-digit mobile number',
                    controller: _mobileCtrl,
                    keyboardType: TextInputType.phone,
                    errorText: _mobileError,
                    onChanged: (_) {
                      if (_mobileError != null)
                        setState(() => _mobileError = null);
                    },
                  ),
                  const SizedBox(height: 14),

                  _buildFormField(
                    label: 'City',
                    hint: 'Your city',
                    controller: _cityCtrl,
                  ),
                  const SizedBox(height: 14),

                  // Gender dropdown
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Gender',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: _kDarkForest,
                        ),
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        value: _gender,
                        isExpanded: true,
                        dropdownColor: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        decoration: _inputDecoration(''),
                        selectedItemBuilder: (ctx) =>
                            ['Male', 'Female', 'Other']
                                .map(
                                  (g) => Text(
                                    g,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: _kDarkForest,
                                    ),
                                  ),
                                )
                                .toList(),
                        items: ['Male', 'Female', 'Other']
                            .map((g) => _buildDropdownMenuItem(g, _gender == g))
                            .toList(),
                        onChanged: (v) => setState(() => _gender = v!),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Date of birth
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Date of birth (optional)',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: _kDarkForest,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _dobCtrl,
                        readOnly: true,
                        decoration: _inputDecoration(
                          'mm/dd/yyyy',
                          suffixIcon: const Icon(
                            Icons.calendar_today_rounded,
                            size: 18,
                            color: Colors.grey,
                          ),
                        ),
                        onTap: () async {
                          final date = await _showClinicDatePicker(
                            context: context,
                            initialDate: DateTime(1995),
                            firstDate: DateTime(1940),
                            lastDate: DateTime.now(),
                          );
                          if (date != null) {
                            setState(() {
                              _dateOfBirth = date;
                              _dobCtrl.text = DateFormat(
                                'MM/dd/yyyy',
                              ).format(date);
                            });
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  _buildFormField(
                    label: 'Alternate mobile',
                    hint: 'Alternate number',
                    controller: _altMobileCtrl,
                    keyboardType: TextInputType.phone,
                    errorText: _altMobileError,
                    onChanged: (_) {
                      if (_altMobileError != null)
                        setState(() => _altMobileError = null);
                    },
                  ),
                  const SizedBox(height: 14),

                  _buildFormField(
                    label: 'Email (optional)',
                    hint: 'your@email.com',
                    controller: _emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    errorText: _emailError,
                    onChanged: (_) {
                      if (_emailError != null)
                        setState(() => _emailError = null);
                    },
                  ),
                  const SizedBox(height: 14),

                  _buildFormField(
                    label: 'Address (optional)',
                    hint: 'House / flat no., Street, Area, City, Pincode',
                    controller: _addressCtrl,
                    maxLines: 3,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ── Card 2: Fitness Preferences ──
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _kCardBorder),
                boxShadow: const [
                  BoxShadow(
                    color: _kCardShadow,
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: _kPillGreenBg,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.fitness_center_rounded,
                          color: _kAppBarForest,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Fitness Preferences',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: _kDarkForest,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Enquiry type
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Enquiry type (optional)',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: _kDarkForest,
                        ),
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        value: _inquiryType,
                        isExpanded: true,
                        dropdownColor: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        decoration: _inputDecoration(''),
                        selectedItemBuilder: (ctx) =>
                            [
                                  'Membership',
                                  'Training',
                                  'Personal Training',
                                  'Classes',
                                  'General Inquiry',
                                ]
                                .map(
                                  (t) => Text(
                                    t,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: _kDarkForest,
                                    ),
                                  ),
                                )
                                .toList(),
                        items:
                            [
                                  'Membership',
                                  'Training',
                                  'Personal Training',
                                  'Classes',
                                  'General Inquiry',
                                ]
                                .map(
                                  (t) => _buildDropdownMenuItem(
                                    t,
                                    _inquiryType == t,
                                  ),
                                )
                                .toList(),
                        onChanged: (v) => setState(() => _inquiryType = v!),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Fitness Goal with + Add button
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Fitness goal',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: _kDarkForest,
                            ),
                          ),
                          InkWell(
                            onTap: _showAddGoalDialog,
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 2,
                              ),
                              child: Text(
                                '+ Add',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: _kAppBarForest,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        value: _availableGoals.contains(_fitnessGoal)
                            ? _fitnessGoal
                            : (_availableGoals.isNotEmpty
                                  ? _availableGoals.first
                                  : null),
                        isExpanded: true,
                        dropdownColor: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        decoration: _inputDecoration(''),
                        selectedItemBuilder: (ctx) => _availableGoals
                            .map(
                              (g) => Text(
                                g,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: _kDarkForest,
                                ),
                              ),
                            )
                            .toList(),
                        items: _availableGoals
                            .map(
                              (g) =>
                                  _buildDropdownMenuItem(g, _fitnessGoal == g),
                            )
                            .toList(),
                        onChanged: (v) => setState(() => _fitnessGoal = v!),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Preferred membership
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Preferred membership',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: _kDarkForest,
                        ),
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        value: _preferredMembership,
                        isExpanded: true,
                        dropdownColor: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        decoration: _inputDecoration(''),
                        selectedItemBuilder: (ctx) =>
                            ['Undecided', '3 Months', '6 Months', '1 Year']
                                .map(
                                  (m) => Text(
                                    m,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: _kDarkForest,
                                    ),
                                  ),
                                )
                                .toList(),
                        items: ['Undecided', '3 Months', '6 Months', '1 Year']
                            .map(
                              (m) => _buildDropdownMenuItem(
                                m,
                                _preferredMembership == m,
                              ),
                            )
                            .toList(),
                        onChanged: (v) =>
                            setState(() => _preferredMembership = v!),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Workout time
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Workout time',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: _kDarkForest,
                        ),
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        value: _workoutTime,
                        isExpanded: true,
                        dropdownColor: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        decoration: _inputDecoration(''),
                        selectedItemBuilder: (ctx) =>
                            ['Morning', 'Afternoon', 'Evening', 'Any time']
                                .map(
                                  (t) => Text(
                                    t,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: _kDarkForest,
                                    ),
                                  ),
                                )
                                .toList(),
                        items: ['Morning', 'Afternoon', 'Evening', 'Any time']
                            .map(
                              (t) =>
                                  _buildDropdownMenuItem(t, _workoutTime == t),
                            )
                            .toList(),
                        onChanged: (v) => setState(() => _workoutTime = v!),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Follow-up date
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Follow-up date',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: _kDarkForest,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _followUpCtrl,
                        readOnly: true,
                        decoration: _inputDecoration(
                          'mm/dd/yyyy',
                          suffixIcon: const Icon(
                            Icons.calendar_today_rounded,
                            size: 18,
                            color: Colors.grey,
                          ),
                        ),
                        onTap: () async {
                          final date = await _showClinicDatePicker(
                            context: context,
                            initialDate:
                                _followUpDate ??
                                DateTime.now().add(const Duration(days: 1)),
                            firstDate: DateTime.now(),
                            lastDate: DateTime.now().add(
                              const Duration(days: 365),
                            ),
                          );
                          if (date != null) {
                            setState(() {
                              _followUpDate = date;
                              _followUpCtrl.text = DateFormat(
                                'MM/dd/yyyy',
                              ).format(date);
                            });
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Remark (optional)
                  _buildFormField(
                    label: 'Remark (optional)',
                    hint: 'Any questions or requirements?',
                    controller: _remarkCtrl,
                    maxLines: 3,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Submit Button
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kAppBarForest,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.edit_note_rounded, size: 22),
                label: Text(
                  _isSubmitting ? 'Submitting...' : 'Submit Enquiry',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                onPressed: _isSubmitting ? null : _submitEnquiry,
              ),
            ),
            const SizedBox(height: 10),
            const Center(
              child: Text(
                'By submitting, you agree to be contacted by our team.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildFormField({
    required String label,
    required String hint,
    required TextEditingController controller,
    TextInputType keyboardType = TextInputType.text,
    int maxLines = 1,
    String? errorText,
    ValueChanged<String>? onChanged,
  }) {
    final hasError = errorText != null && errorText.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: _kDarkForest,
          ),
        ),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          maxLines: maxLines,
          onChanged: onChanged,
          decoration: _inputDecoration(hint, isError: hasError),
        ),
        if (hasError) ...[
          const SizedBox(height: 4),
          Text(
            errorText,
            style: const TextStyle(
              fontSize: 12,
              color: Colors.red,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ],
    );
  }

  DropdownMenuItem<String> _buildDropdownMenuItem(
    String label,
    bool isSelected,
  ) {
    return DropdownMenuItem<String>(
      value: label,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? _kPillGreenBg : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected ? _kAppBarForest : _kDarkForest,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (isSelected)
              const Icon(Icons.check_rounded, color: _kAccentGreen, size: 18),
          ],
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(
    String hint, {
    Widget? suffixIcon,
    bool isError = false,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 13, color: Colors.grey),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: isError ? Colors.red : _kCardBorder,
          width: isError ? 1.2 : 1.0,
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: isError ? Colors.red : _kCardBorder,
          width: isError ? 1.2 : 1.0,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: isError ? Colors.red : _kAppBarForest,
          width: isError ? 1.5 : 1.5,
        ),
      ),
    );
  }
}
