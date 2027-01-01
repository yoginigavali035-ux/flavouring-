import 'package:nutraite/core/brand/brand.dart';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/constants/api_constants.dart';
import '../../core/services/api_service.dart';

typedef BloodTestReportsFetcher = Future<Map<String, dynamic>> Function();
typedef BloodTestReportUploader = Future<List<dynamic>?> Function({
  required String title,
  required String notes,
  XFile? file,
});
typedef BloodTestPdfPicker = Future<XFile?> Function();

class MemberBloodTestScreen extends StatefulWidget {
  final List<String> assignedTests;
  final int uploadedCount;
  final Future<void> Function() onRefresh;
  final List<dynamic>? initialReports;
  final BloodTestReportsFetcher? onFetchReports;
  final BloodTestReportUploader? onUploadReport;
  final BloodTestPdfPicker? onPickPdf;

  const MemberBloodTestScreen({
    super.key,
    required this.assignedTests,
    required this.uploadedCount,
    required this.onRefresh,
    this.initialReports,
    this.onFetchReports,
    this.onUploadReport,
    this.onPickPdf,
  });

  @override
  State<MemberBloodTestScreen> createState() => _MemberBloodTestScreenState();
}

class _MemberBloodTestScreenState extends State<MemberBloodTestScreen> {
  static const Color _forestGreen = Color(BrandHex.primary);
  static const Color _warmIvory = Color(0xFFF7F8F1);
  static const Color _warmWhite = Color(0xFFFCFDF9);
  static const Color _paleSage = Color(BrandHex.tint9);
  static const Color _sageBorder = Color(BrandHex.tint8);
  static const Color _amber = Color(0xFFD97706);
  static const Color _dark = Color(BrandHex.ink);
  static const Color _gray = Color(BrandHex.inkMuted);

  bool _isLoading = true;
  List<dynamic> _uploadedReports = [];
  List<String> _assignedTests = [];
  bool _isUploading = false;

  final _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _assignedTests = List.from(widget.assignedTests);
    if (widget.initialReports != null) {
      _uploadedReports = List<dynamic>.from(widget.initialReports!);
      _isLoading = false;
    } else {
      _fetchReports();
    }
  }

  static List<String> _parseAssignedTests(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .map<String>((t) {
          if (t is String) return t;
          if (t is Map) {
            return (t['name'] ?? t['test'] ?? t['testName'] ?? '').toString();
          }
          return t.toString();
        })
        .where((t) => t.trim().isNotEmpty)
        .toList();
  }

  Future<void> _fetchReports() async {
    setState(() => _isLoading = true);
    try {
      Map<String, dynamic>? inner;
      Map<String, dynamic> root = <String, dynamic>{};

      if (widget.onFetchReports != null) {
        final custom = await widget.onFetchReports!();
        root = custom;
        if (custom['data'] is Map) {
          inner = Map<String, dynamic>.from(custom['data'] as Map);
        } else {
          inner = custom;
        }
      } else {
        // Backend stores member blood tests & reports on profile (`bloodTests`, `bloodTestReports`),
        // and optionally exposes `/member/blood-tests` or `/members/:id`.
        dynamic res;
        try {
          res = await ApiService.get(ApiConstants.nutraMemberProfile);
        } catch (_) {}
        var payload = res?.data;
        if (payload is Map && payload['data'] is Map) {
          root = Map<String, dynamic>.from(payload);
          inner = Map<String, dynamic>.from(payload['data'] as Map);
        }

        final hasReportsInProfile = inner != null &&
            (inner['bloodTestReports'] is List ||
                inner['reports'] is List ||
                inner['uploadedReports'] is List);
        if (!hasReportsInProfile) {
          final memberId = (inner?['_id'] ?? inner?['id'] ?? '').toString();
          if (memberId.isNotEmpty) {
            try {
              final detailRes =
                  await ApiService.get(ApiConstants.nutraMemberDetail(memberId));
              if (detailRes.data is Map && detailRes.data['data'] is Map) {
                final detailMap = Map<String, dynamic>.from(
                  detailRes.data['data'] as Map,
                );
                inner = {...?inner, ...detailMap};
              }
            } catch (_) {}
          }
        }
      }

      List<dynamic> pickList(dynamic source, List<String> keys) {
        if (source is! Map) return const [];
        for (final k in keys) {
          final v = source[k];
          if (v is List) return v;
        }
        return const [];
      }

      final nestedBloodTests = inner?['bloodTests'] is Map
          ? inner!['bloodTests'] as Map
          : (root['bloodTests'] is Map ? root['bloodTests'] as Map : null);

      final assignedRaw = nestedBloodTests?['assignedTests'] ??
          pickList(inner, ['assignedTests', 'tests', 'assigned']);
      final uploadedRaw = pickList(
        inner,
        ['bloodTestReports', 'uploadedReports', 'reports', 'uploads'],
      );

      if (mounted) {
        setState(() {
          if (assignedRaw is List && assignedRaw.isNotEmpty) {
            _assignedTests = _parseAssignedTests(assignedRaw);
          }
          _uploadedReports = List<dynamic>.from(uploadedRaw);
        });
      }
    } catch (e) {
      debugPrint('[BloodTestScreen] fetch error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _pickAndUpload() async {
    await _showUploadSheet();
  }

  Future<void> _showUploadSheet() async {
    final titleCtrl = TextEditingController(
      text: _assignedTests.isNotEmpty ? _assignedTests.first : 'Blood Test Report',
    );
    final notesCtrl = TextEditingController();
    String? localSelected = _assignedTests.isNotEmpty ? _assignedTests.first : null;
    bool usingCustomTitle = _assignedTests.isEmpty;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          return Container(
            decoration: const BoxDecoration(
              color: _warmWhite,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: EdgeInsets.fromLTRB(
              24,
              16,
              24,
              MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: _sageBorder,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Upload Blood Test Report',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: _dark,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _assignedTests.isNotEmpty
                        ? 'Select an assigned test or enter a report title'
                        : 'Add a report title and choose a document or photo',
                    style: const TextStyle(fontSize: 13, color: _gray),
                  ),
                  const SizedBox(height: 18),
                  if (_assignedTests.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: _sageBorder),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: usingCustomTitle ? '__custom__' : localSelected,
                          isExpanded: true,
                          style: const TextStyle(
                            fontSize: 14,
                            color: _dark,
                            fontWeight: FontWeight.w600,
                          ),
                          items: [
                            ..._assignedTests.map(
                              (t) => DropdownMenuItem(value: t, child: Text(t)),
                            ),
                            const DropdownMenuItem(
                              value: '__custom__',
                              child: Text('Other blood test report'),
                            ),
                          ],
                          onChanged: (v) {
                            setS(() {
                              if (v == '__custom__') {
                                usingCustomTitle = true;
                                titleCtrl.text = 'Blood Test Report';
                              } else {
                                usingCustomTitle = false;
                                localSelected = v;
                                if (v != null) titleCtrl.text = v;
                              }
                            });
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (usingCustomTitle) ...[
                    TextField(
                      controller: titleCtrl,
                      style: const TextStyle(fontSize: 14, color: _dark),
                      decoration: InputDecoration(
                        labelText: 'Report title',
                        hintText: 'e.g. Complete Blood Count',
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: _sageBorder),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: _sageBorder),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: _forestGreen,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: notesCtrl,
                    maxLines: 2,
                    style: const TextStyle(fontSize: 14, color: _dark),
                    decoration: InputDecoration(
                      hintText: 'Notes (optional)',
                      hintStyle: TextStyle(color: _gray.withValues(alpha: 0.7)),
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: _sageBorder),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: _sageBorder),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: _forestGreen,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (widget.onUploadReport != null && widget.onPickPdf == null)
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _forestGreen,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.upload_file_rounded, size: 18),
                        label: const Text(
                          'Submit Report',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        onPressed: () async {
                          final resolvedTitle = titleCtrl.text.trim().isNotEmpty
                              ? titleCtrl.text.trim()
                              : (localSelected ?? 'Blood Test Report');
                          Navigator.pop(ctx);
                          await _submitUpload(
                            title: resolvedTitle,
                            notes: notesCtrl.text.trim(),
                            file: null,
                          );
                        },
                      ),
                    )
                  else
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () async {
                            final resolvedTitle =
                                titleCtrl.text.trim().isNotEmpty
                                    ? titleCtrl.text.trim()
                                    : (localSelected ?? 'Blood Test Report');
                            Navigator.pop(ctx);
                            await _pickPdfAndSubmit(
                              title: resolvedTitle,
                              notes: notesCtrl.text.trim(),
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 16,
                            ),
                            decoration: BoxDecoration(
                              color: _paleSage.withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: _sageBorder,
                                width: 1.4,
                              ),
                            ),
                            child: const Column(
                              children: [
                                Icon(
                                  Icons.upload_file_rounded,
                                  color: _forestGreen,
                                  size: 28,
                                ),
                                SizedBox(height: 6),
                                Text(
                                  'Click to upload files',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: _dark,
                                  ),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  'PDF or image formats accepted',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: _gray,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: _forestGreen,
                                  side: const BorderSide(color: _forestGreen),
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                icon: const Icon(Icons.image_rounded, size: 18),
                                label: const Text(
                                  'Gallery',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                                onPressed: () async {
                                  final resolvedTitle =
                                      titleCtrl.text.trim().isNotEmpty
                                          ? titleCtrl.text.trim()
                                          : (localSelected ??
                                              'Blood Test Report');
                                  Navigator.pop(ctx);
                                  await _pickFileAndSubmit(
                                    title: resolvedTitle,
                                    notes: notesCtrl.text.trim(),
                                    source: ImageSource.gallery,
                                  );
                                },
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _forestGreen,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.camera_alt_rounded,
                                  size: 18,
                                ),
                                label: const Text(
                                  'Camera',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                                onPressed: () async {
                                  final resolvedTitle =
                                      titleCtrl.text.trim().isNotEmpty
                                          ? titleCtrl.text.trim()
                                          : (localSelected ??
                                              'Blood Test Report');
                                  Navigator.pop(ctx);
                                  await _pickFileAndSubmit(
                                    title: resolvedTitle,
                                    notes: notesCtrl.text.trim(),
                                    source: ImageSource.camera,
                                  );
                                },
                              ),
                            ),
                          ],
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

  Future<void> _pickFileAndSubmit({
    required String title,
    required String notes,
    required ImageSource source,
  }) async {
    final file = await _picker.pickImage(source: source, imageQuality: 85);
    if (file == null) return;
    await _submitUpload(title: title, notes: notes, file: file);
  }

  static bool _isSupportedReportFile(String nameOrPath) {
    final lower = nameOrPath.toLowerCase().trim();
    return lower.endsWith('.pdf') ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp');
  }

  Future<void> _pickPdfAndSubmit({
    required String title,
    required String notes,
  }) async {
    XFile? file;
    try {
      if (widget.onPickPdf != null) {
        file = await widget.onPickPdf!();
      } else {
        List<PlatformFile> result;
        try {
          result = await FilePicker.pickFiles(
            type: FileType.custom,
            allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png', 'webp'],
          );
        } catch (_) {
          result = await FilePicker.pickFiles(type: FileType.any);
        }
        if (result.isEmpty) return;
        final picked = result.single;
        final name = picked.name;
        if (!_isSupportedReportFile(name)) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Please select a PDF or image file.'),
                backgroundColor: Colors.red,
              ),
            );
          }
          return;
        }
        if (picked.path != null && picked.path!.isNotEmpty) {
          file = XFile(
            picked.path!,
            name: name,
            mimeType: name.toLowerCase().endsWith('.pdf')
                ? 'application/pdf'
                : null,
          );
        }
      }
    } catch (e) {
      debugPrint('[BloodTestScreen] File pick error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not open file picker. Please rebuild and try again.',
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }
    if (file == null) return;
    final fileName = (file.name.isNotEmpty ? file.name : file.path).trim();
    if (!_isSupportedReportFile(fileName)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please select a PDF or image file.'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }
    await _submitUpload(title: title, notes: notes, file: file);
  }

  Future<void> _submitUpload({
    required String title,
    required String notes,
    XFile? file,
  }) async {
    setState(() => _isUploading = true);
    try {
      if (widget.onUploadReport != null) {
        final updated = await widget.onUploadReport!(
          title: title,
          notes: notes,
          file: file,
        );
        if (mounted) {
          if (updated != null) {
            setState(() => _uploadedReports = List<dynamic>.from(updated));
          } else {
            await _fetchReports();
          }
          await widget.onRefresh();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Report uploaded successfully!'),
                backgroundColor: _forestGreen,
              ),
            );
          }
        }
        return;
      }

      if (file == null) return;
      final metadata = jsonEncode([
        {'title': title, 'notes': notes},
      ]);
      final isPdf = file.name.toLowerCase().endsWith('.pdf') ||
          file.path.toLowerCase().endsWith('.pdf');
      final multipart = file.path.isNotEmpty
          ? await MultipartFile.fromFile(
              file.path,
              filename: file.name,
              contentType:
                  isPdf ? DioMediaType('application', 'pdf') : null,
            )
          : MultipartFile.fromBytes(
              await file.readAsBytes(),
              filename: file.name,
              contentType:
                  isPdf ? DioMediaType('application', 'pdf') : null,
            );
      final formData = FormData.fromMap({
        'documents': multipart,
        'metadata': metadata,
        'title': title,
        if (notes.isNotEmpty) 'notes': notes,
      });
      final res = await ApiService.postFormData(
        ApiConstants.nutraMemberBloodTestUpload,
        formData: formData,
      );
      if (mounted) {
        if (res.data?['success'] == true) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Report uploaded successfully!'),
              backgroundColor: _forestGreen,
            ),
          );
          final resData = res.data?['data'];
          if (resData is List) {
            setState(() => _uploadedReports = List<dynamic>.from(resData));
          } else {
            await _fetchReports();
          }
          await widget.onRefresh();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(res.data?['message'] ?? 'Upload failed'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to upload report. Please try again.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  String _resolveReportUrl(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return '';
    if (value.startsWith('http://') || value.startsWith('https://')) {
      return value;
    }
    if (value.startsWith('/')) return '${ApiConstants.imageBaseUrl}$value';
    return '${ApiConstants.imageBaseUrl}/$value';
  }

  Future<void> _viewReport(String url) async {
    final resolved = _resolveReportUrl(url);
    if (resolved.isEmpty) return;
    final uri = Uri.parse(resolved);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _warmIvory,
      appBar: AppBar(
        backgroundColor: _forestGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          onPressed: () => Navigator.pop(context, _uploadedReports.length),
        ),
        title: const Text(
          'Blood Test Reports',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: Colors.white,
            fontSize: 18,
          ),
        ),
        actions: [
          if (_isUploading)
            const Padding(
              padding: EdgeInsets.all(14),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: TextButton.icon(
                onPressed: _pickAndUpload,
                style: TextButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: 0.14),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                ),
                icon: const Icon(Icons.upload_rounded, size: 16),
                label: const Text(
                  'Upload',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
              ),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _forestGreen))
          : RefreshIndicator(
              color: _forestGreen,
              onRefresh: _fetchReports,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildAssignedSection(),
                    const SizedBox(height: 22),
                    _buildReportsSection(),
                    const SizedBox(height: 22),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _forestGreen,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(Icons.upload_file_rounded, size: 20),
                        label: const Text(
                          'Upload New Report',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                        onPressed: _isUploading ? null : _pickAndUpload,
                      ),
                    ),
                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildAssignedSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: _amber.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.science_rounded, color: _amber, size: 20),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'ASSIGNED TESTS',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: _gray,
                    letterSpacing: 1.2,
                  ),
                ),
                Text(
                  _assignedTests.isEmpty
                      ? 'No tests assigned'
                      : '${_assignedTests.length} test${_assignedTests.length == 1 ? '' : 's'} pending review',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _dark,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_assignedTests.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _warmWhite,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _sageBorder),
            ),
            child: const Row(
              children: [
                Icon(Icons.check_circle_rounded, color: _forestGreen, size: 20),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'No blood tests assigned yet. You can still upload a report below.',
                    style: TextStyle(color: _gray, fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ),
              ],
            ),
          )
        else
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _warmWhite,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _sageBorder),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _assignedTests
                  .map(
                    (t) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _amber.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: _amber.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        t,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _amber,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
      ],
    );
  }

  Widget _buildReportsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: _paleSage,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.folder_open_rounded,
                color: _forestGreen,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'UPLOADED REPORTS',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: _gray,
                      letterSpacing: 1.2,
                    ),
                  ),
                  Text(
                    '${_uploadedReports.length} report${_uploadedReports.length == 1 ? '' : 's'} uploaded',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _dark,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: _paleSage,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _sageBorder),
              ),
              child: Text(
                '${_uploadedReports.length}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: _forestGreen,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_uploadedReports.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: _warmWhite,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _sageBorder),
            ),
            child: const Center(
              child: Column(
                children: [
                  Icon(
                    Icons.upload_file_rounded,
                    size: 36,
                    color: _sageBorder,
                  ),
                  SizedBox(height: 8),
                  Text(
                    'No reports uploaded yet',
                    style: TextStyle(fontWeight: FontWeight.w700, color: _gray),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Upload your blood test reports below',
                    style: TextStyle(fontSize: 12, color: _gray),
                  ),
                ],
              ),
            ),
          )
        else
          Column(
            children: _uploadedReports.map(_buildReportCard).toList(),
          ),
      ],
    );
  }

  Widget _buildReportCard(dynamic report) {
    final map = report is Map ? report : const <String, dynamic>{};
    final testName = (map['title'] ??
            map['testName'] ??
            map['name'] ??
            map['fileName'] ??
            map['originalName'] ??
            'Blood Test Report')
        .toString();
    final notesText =
        (map['notes'] ?? map['note'] ?? map['description'] ?? '').toString();
    final url = (map['documentUrl'] ??
            map['url'] ??
            map['fileUrl'] ??
            map['reportUrl'] ??
            map['filePath'] ??
            map['path'] ??
            '')
        .toString();
    DateTime? uploadedAt;
    final rawDate = map['uploadedAt'] ?? map['createdAt'] ?? map['date'];
    if (rawDate != null) {
      uploadedAt = DateTime.tryParse(rawDate.toString());
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _warmWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _sageBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: _paleSage,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  url.toLowerCase().contains('.pdf')
                      ? Icons.picture_as_pdf_rounded
                      : Icons.description_rounded,
                  color: _forestGreen,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      testName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                        color: _dark,
                      ),
                    ),
                    if (uploadedAt != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        'Uploaded: ${DateFormat('dd MMM yyyy, HH:mm').format(uploadedAt.toLocal())}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: _forestGreen,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (notesText.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              '"$notesText"',
              style: const TextStyle(
                fontSize: 12,
                color: _gray,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
          if (url.isNotEmpty) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton(
                onPressed: () => _viewReport(url),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _forestGreen,
                  side: const BorderSide(color: _forestGreen, width: 1.4),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Text(
                  'VIEW REPORT',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
