import 'package:nutraite/core/brand/brand.dart';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:excel/excel.dart' as excel_lib;
import 'package:path_provider/path_provider.dart';
import 'package:open_file/open_file.dart';
import '../../core/constants/api_constants.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/services/api_service.dart';
import 'receptionist_navigation.dart';
import 'package:nutraite/core/extensions/string_extension.dart';

class ReceptionistEnquiriesScreen extends StatefulWidget {
  final Function(int)? onNavigate;
  const ReceptionistEnquiriesScreen({Key? key, this.onNavigate}) : super(key: key);

  @override
  State<ReceptionistEnquiriesScreen> createState() => _ReceptionistEnquiriesScreenState();
}

class _ReceptionistEnquiriesScreenState extends State<ReceptionistEnquiriesScreen> {
  bool _isLoading = true;
  String? _apiError;
  List<dynamic> _enquiries = [];
  Map<String, dynamic>? _stats;
  String _filterStatus = 'All';
  String _searchTerm = '';
  String _startDate = '';
  String _endDate = '';
  bool _showQR = false;
  List<dynamic> _membershipPlans = [];
  List<dynamic> _trainers = [];
  List<dynamic> _nutraGoals = [];
  DateTime? _searchDebounce;

  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _startDateCtrl = TextEditingController();
  final TextEditingController _endDateCtrl = TextEditingController();
  final _addNameCtrl = TextEditingController();
  final _addMobileCtrl = TextEditingController();
  final _addAltMobileCtrl = TextEditingController();
  final _addEmailCtrl = TextEditingController();
  final _addAgeCtrl = TextEditingController();
  final _addCityCtrl = TextEditingController();
  final _addAddressCtrl = TextEditingController();
  final _addMessageCtrl = TextEditingController();
  final _addFollowUpCtrl = TextEditingController();

  static const List<String> _statusFilters = ['All', 'Today Follow-up', 'New', 'Follow-up', 'Interested', 'Converted', 'Not Interested', 'Cold'];

  @override
  void initState() {
    super.initState();
    _fetchEnquiries();
    _fetchStats();
    _fetchHelpers();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _startDateCtrl.dispose();
    _endDateCtrl.dispose();
    _addNameCtrl.dispose();
    _addMobileCtrl.dispose();
    _addAltMobileCtrl.dispose();
    _addEmailCtrl.dispose();
    _addAgeCtrl.dispose();
    _addCityCtrl.dispose();
    _addAddressCtrl.dispose();
    _addMessageCtrl.dispose();
    _addFollowUpCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchHelpers() async {
    try {
      final results = await Future.wait([
        ApiService.get(ApiConstants.nutraMembershipPlans),
        ApiService.get(ApiConstants.nutraTrainers),
        ApiService.get(ApiConstants.nutraPlanGoals),
      ]);
      if (!mounted) return;
      setState(() {
        if (results[0].data['success'] == true) _membershipPlans = results[0].data['data'] ?? [];
        if (results[1].data['success'] == true) _trainers = results[1].data['data'] ?? [];
        if (results[2].data['success'] == true) _nutraGoals = results[2].data['data'] ?? [];
      });
    } catch (_) {}
  }

  Future<void> _fetchStats() async {
    try {
      final res = await ApiService.get(ApiConstants.gymInquiryStats);
      debugPrint('STATS RESPONSE: ${res.data}');
      if (mounted) {
        final d = res.data;
        // Try multiple possible response formats
        if (d['success'] == true) {
          setState(() => _stats = d['data'] ?? d['stats'] ?? d);
        } else if (d['totalInquiries'] != null || d['total'] != null) {
          // Response IS the stats object directly
          setState(() => _stats = d);
        }
      }
    } catch (e) {
      debugPrint('STATS ERROR: $e');
    }
  }

  Future<void> _fetchEnquiries() async {
    if (mounted) setState(() => _isLoading = true);
    try {
      String url = '${ApiConstants.gymInquiries}?limit=200';
      if (_filterStatus == 'Today Follow-up') {
        url += '&todayFollowup=true';
      } else if (_filterStatus != 'All') {
        url += '&status=${Uri.encodeComponent(_filterStatus)}';
      }
      if (_searchTerm.isNotEmpty) url += '&search=${Uri.encodeComponent(_searchTerm)}';
      if (_startDate.isNotEmpty) url += '&startDate=$_startDate';
      if (_endDate.isNotEmpty) url += '&endDate=$_endDate';

      final res = await ApiService.get(url);
      debugPrint('ENQUIRIES RESPONSE status=${res.statusCode} success=${res.data['success']}');
      if (mounted) {
        final d = res.data;
        List<dynamic> list = [];
        if (d['success'] == true) {
          final raw = d['data'] ?? d['inquiries'] ?? d['results'] ?? [];
          list = raw is List ? raw : [];
        } else if (d['inquiries'] != null) {
          list = d['inquiries'] is List ? d['inquiries'] : [];
        } else if (d['data'] is List) {
          list = d['data'];
        }
        debugPrint('ENQUIRIES COUNT: ${list.length}');
        if (list.isNotEmpty) debugPrint('FIRST ITEM KEYS: ${(list[0] as Map?)?.keys.toList()}');
        setState(() {
          _enquiries = list;
          _isLoading = false;
          _apiError = list.isEmpty && d['success'] != true ? (d['message']?.toString() ?? d['error']?.toString()) : null;
        });
      }
    } catch (e) {
      debugPrint('ENQUIRIES ERROR: $e');
      if (mounted) setState(() { _isLoading = false; _apiError = e.toString(); });
    }
  }

  Future<void> _exportToExcel() async {
    if (_enquiries.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No enquiries to export')));
      return;
    }
    try {
      final excelDoc = excel_lib.Excel.createExcel();
      final sheet = excelDoc['Enquiries'];
      excelDoc.delete('Sheet1');
      final headers = ['Full Name', 'Mobile', 'Email', 'Gender', 'Age', 'City', 'Inquiry Type', 'Fitness Goal', 'Status', 'Follow-up Date', 'Created At'];
      sheet.appendRow(headers.map((h) => excel_lib.TextCellValue(h)).toList());
      for (var e in _enquiries) {
        sheet.appendRow([
          excel_lib.TextCellValue(e['fullName']?.toString() ?? ''),
          excel_lib.TextCellValue(e['mobileNumber']?.toString() ?? ''),
          excel_lib.TextCellValue(e['email']?.toString() ?? ''),
          excel_lib.TextCellValue(e['gender']?.toString() ?? ''),
          excel_lib.TextCellValue(e['age']?.toString() ?? ''),
          excel_lib.TextCellValue(e['city']?.toString() ?? ''),
          excel_lib.TextCellValue((e['inquiryType'] ?? e['EnquiryType'])?.toString() ?? ''),
          excel_lib.TextCellValue(e['fitnessGoal']?.toString() ?? ''),
          excel_lib.TextCellValue(e['status']?.toString() ?? ''),
          excel_lib.TextCellValue(e['followUpDate'] != null ? DateFormat('dd MMM yyyy').format(DateTime.parse(e['followUpDate'])) : ''),
          excel_lib.TextCellValue(e['createdAt'] != null ? DateFormat('dd MMM yyyy').format(DateTime.parse(e['createdAt'])) : ''),
        ]);
      }
      final bytes = excelDoc.save();
      if (bytes != null) {
        Directory dir;
        if (Platform.isAndroid) {
          final d = Directory('/storage/emulated/0/Download');
          dir = await d.exists() ? d : (await getExternalStorageDirectory() ?? await getTemporaryDirectory());
        } else {
          dir = await getTemporaryDirectory();
        }
        final fileName = 'Enquiries_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.xlsx';
        final file = File('${dir.path}/$fileName');
        await file.writeAsBytes(bytes);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Saved: $fileName'),
            action: SnackBarAction(label: 'Open', textColor: Colors.greenAccent, onPressed: () => OpenFile.open(file.path)),
            backgroundColor: const Color(BrandHex.staff),
          ));
        }
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Export failed: $e'), backgroundColor: Colors.red));
    }
  }

  Future<void> _callMember(String phone) async {
    if (phone.isEmpty) return;
    try { await launchUrl(Uri.parse('tel:$phone')); } catch (_) {}
  }

  Future<void> _handleNotInterested(String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Mark Not Interested'),
        content: const Text('Mark this enquiry as Not Interested?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirm', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ApiService.put('${ApiConstants.gymInquiries}/$id', data: {'status': 'Not Interested', 'followUpDate': null});
      _fetchEnquiries();
      _fetchStats();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Marked as Not Interested'), backgroundColor: Colors.orange));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to update'), backgroundColor: Colors.red));
    }
  }

  void _showFollowUpModal(Map<String, dynamic> e) {
    String selectedStatus = e['status']?.toString() ?? 'Follow-up';
    final noteCtrl = TextEditingController(text: e['notes']?.toString() ?? e['message']?.toString() ?? '');
    DateTime? followUpDate;
    final followUpCtrl = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
          child: DraggableScrollableSheet(
            initialChildSize: 0.55,
            maxChildSize: 0.85,
            minChildSize: 0.4,
            expand: false,
            builder: (_, ctrl) => Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
                  child: Row(
                    children: [
                      const Expanded(child: Text('Update Follow-Up', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold))),
                      IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx), padding: EdgeInsets.zero),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView(
                    controller: ctrl,
                    padding: const EdgeInsets.all(20),
                    children: [
                      DropdownButtonFormField<String>(
                        value: selectedStatus,
                        decoration: const InputDecoration(labelText: 'Status', border: OutlineInputBorder()),
                        items: ['New', 'Follow-up', 'Interested', 'Not Interested', 'Cold', 'Converted']
                            .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                            .toList(),
                        onChanged: (v) => setModalState(() => selectedStatus = v!),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: noteCtrl,
                        maxLines: 3,
                        decoration: const InputDecoration(labelText: 'Notes', border: OutlineInputBorder()),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: followUpCtrl,
                        readOnly: true,
                        decoration: const InputDecoration(
                          labelText: 'Next Follow-up Date',
                          border: OutlineInputBorder(),
                          suffixIcon: Icon(Icons.calendar_today, size: 18),
                        ),
                        onTap: () async {
                          final date = await showDatePicker(
                            context: context,
                            initialDate: DateTime.now().add(const Duration(days: 1)),
                            firstDate: DateTime.now(),
                            lastDate: DateTime.now().add(const Duration(days: 365)),
                          );
                          if (date != null) {
                            setModalState(() {
                              followUpDate = date;
                              followUpCtrl.text = DateFormat('dd MMM yyyy').format(date);
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 20),
                      Row(children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(ctx),
                            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                            child: const Text('Cancel'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(backgroundColor: const Color(BrandHex.staff), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                            onPressed: () async {
                              Navigator.pop(ctx);
                              try {
                                final payload = {
                                  'status': selectedStatus,
                                  'message': noteCtrl.text,
                                  if (followUpDate != null) 'followUpDate': DateFormat('yyyy-MM-dd').format(followUpDate!),
                                };
                                await ApiService.put('${ApiConstants.gymInquiries}/${e['_id']}', data: payload);
                                _fetchEnquiries();
                                if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Follow-up updated!'), backgroundColor: Colors.green));
                              } catch (_) {
                                if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Update failed'), backgroundColor: Colors.red));
                              }
                            },
                            child: const Text('Save', style: TextStyle(fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ]),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showDeleteConfirm(String id) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete Enquiry'),
        content: const Text('Are you sure you want to delete this enquiry?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await ApiService.delete(ApiConstants.deleteGymInquiry(id));
                _fetchEnquiries();
                _fetchStats();
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Deleted successfully'), backgroundColor: Colors.green));
              } catch (_) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to delete'), backgroundColor: Colors.red));
              }
            },
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  void _showViewModal(Map<String, dynamic> e) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        minChildSize: 0.4,
        expand: false,
        builder: (_, ctrl) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)))),
              const SizedBox(height: 16),
              Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: const Color(BrandHex.staff),
                    child: Text((e['fullName'] ?? 'N').toString()[0].toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(e['fullName'] ?? 'N/A', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      Text(e['mobileNumber'] ?? '', style: const TextStyle(fontSize: 13, color: Colors.grey)),
                    ]),
                  ),
                  _statusBadge(e['status']?.toString() ?? 'New'),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(),
              Expanded(
                child: ListView(
                  controller: ctrl,
                  children: [
                    _detailRow('Email', e['email']),
                    _detailRow('Gender', e['gender']),
                    _detailRow('Age', e['age']?.toString()),
                    _detailRow('City', e['city']),
                    _detailRow('Address', e['address']),
                    _detailRow('Enquiry Type', e['inquiryType'] ?? e['EnquiryType']),
                    _detailRow('Fitness Goal', e['fitnessGoal']),
                    _detailRow('Follow-up Date', e['followUpDate'] != null ? DateFormat('dd MMM yyyy').format(DateTime.parse(e['followUpDate'])) : null),
                    _detailRow('Remark', e['message'] ?? e['notes']),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailRow(String label, String? value) {
    if (value == null || value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 110, child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey))),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 13, color: Color(0xFF0f172a)))),
        ],
      ),
    );
  }

  void _showConvertModal(Map<String, dynamic> enquiry) {
    if (enquiry['convertedToMember'] == true || enquiry['status']?.toString().toLowerCase() == 'converted') {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Already converted!'), backgroundColor: Colors.orange));
      return;
    }

    String selectedPlanId = _membershipPlans.isNotEmpty ? (_membershipPlans.first['_id'] ?? '') : '';
    String assignTrainer = '';
    String discountType = 'Amount';
    double discount = 0;
    double paidAmount = 0;
    String paymentMode = 'Cash';
    DateTime startDate = DateTime.now();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final selectedPlan = _membershipPlans.firstWhere((p) => p['_id'] == selectedPlanId, orElse: () => <String, dynamic>{});
          final planPrice = double.tryParse(selectedPlan['price']?.toString() ?? '0') ?? 0;
          final billingCycle = selectedPlan['billingCycle']?.toString().toLowerCase() ?? '';
          int planDuration;
          if (billingCycle == 'monthly') planDuration = 30;
          else if (billingCycle == 'quarterly') planDuration = 90;
          else if (billingCycle == 'half-yearly') planDuration = 180;
          else if (billingCycle == 'yearly') planDuration = 365;
          else if (billingCycle == 'lifetime') planDuration = 3650;
          else if (billingCycle == 'custom') planDuration = int.tryParse(selectedPlan['customDurationDays']?.toString() ?? '30') ?? 30;
          else planDuration = int.tryParse(selectedPlan['duration']?.toString() ?? '30') ?? 30;
          final discountVal = discountType == 'Percentage' ? (planPrice * discount / 100) : discount;
          final finalAmount = (planPrice - discountVal).clamp(0.0, double.infinity);
          final dueAmount = (finalAmount - paidAmount).clamp(0.0, double.infinity);
          final endDate = startDate.add(Duration(days: planDuration));

          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
            child: DraggableScrollableSheet(
              initialChildSize: 0.75,
              maxChildSize: 0.95,
              minChildSize: 0.5,
              expand: false,
              builder: (_, ctrl) => Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
                    child: Row(
                      children: [
                        Expanded(child: Text('Convert to Member'.t, style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold))),
                        IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx), padding: EdgeInsets.zero),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: ListView(
                      controller: ctrl,
                      padding: const EdgeInsets.all(20),
                      children: [
                        DropdownButtonFormField<String>(
                          value: selectedPlanId.isEmpty ? null : selectedPlanId,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Select Plan *', border: OutlineInputBorder()),
                          items: _membershipPlans.map((p) => DropdownMenuItem<String>(value: p['_id']?.toString() ?? '', child: Text('${p['name']} — ₹${p['price']}', overflow: TextOverflow.ellipsis))).toList(),
                          onChanged: (v) => setModalState(() => selectedPlanId = v ?? ''),
                        ),
                        const SizedBox(height: 12),
                        Row(children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: discountType,
                              isExpanded: true,
                              decoration: const InputDecoration(labelText: 'Discount Type', border: OutlineInputBorder()),
                              items: const [
                                DropdownMenuItem(value: 'Amount', child: Text('₹ Fixed')),
                                DropdownMenuItem(value: 'Percentage', child: Text('% Percentage')),
                              ],
                              onChanged: (v) => setModalState(() => discountType = v!),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextFormField(
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(labelText: 'Discount', border: const OutlineInputBorder(), prefixText: discountType == 'Percentage' ? '% ' : '₹ '),
                              onChanged: (v) => setModalState(() => discount = double.tryParse(v) ?? 0),
                            ),
                          ),
                        ]),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(BrandHex.staff).withOpacity(0.25))),
                          child: Row(children: [
                            const Text('Final Amount:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                            const Spacer(),
                            Text('₹ ${finalAmount.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold, color: Color(BrandHex.staff), fontSize: 16)),
                          ]),
                        ),
                        const SizedBox(height: 12),
                        Row(children: [
                          Expanded(
                            child: TextFormField(
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(labelText: 'Paid Amount *', border: OutlineInputBorder(), prefixText: '₹ '),
                              onChanged: (v) => setModalState(() => paidAmount = double.tryParse(v) ?? 0),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: paymentMode,
                              isExpanded: true,
                              decoration: const InputDecoration(labelText: 'Payment Mode', border: OutlineInputBorder()),
                              items: ['Cash', 'Card', 'UPI', 'Bank Transfer', 'Cheque'].map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(),
                              onChanged: (v) => setModalState(() => paymentMode = v!),
                            ),
                          ),
                        ]),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          value: assignTrainer.isEmpty ? null : assignTrainer,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Trainer (Optional)', border: OutlineInputBorder()),
                          items: [
                            const DropdownMenuItem(value: '', child: Text('No trainer')),
                            ..._trainers.map((t) => DropdownMenuItem<String>(
                              value: t['_id']?.toString() ?? '',
                              child: Text(t['name']?.toString() ?? 'Trainer', overflow: TextOverflow.ellipsis),
                            )),
                          ],
                          onChanged: (v) => setModalState(() => assignTrainer = v ?? ''),
                        ),
                        if (selectedPlan.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(color: Colors.grey.shade50, borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.grey.shade200)),
                            child: Row(children: [
                              const Icon(Icons.calendar_today, size: 14, color: Colors.grey),
                              const SizedBox(width: 8),
                              Expanded(child: Text('${DateFormat('dd MMM').format(startDate)} → ${DateFormat('dd MMM yyyy').format(endDate)} ($planDuration days)', style: const TextStyle(fontSize: 12, color: Colors.grey))),
                            ]),
                          ),
                        ],
                        const SizedBox(height: 8),
                        if (dueAmount > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(color: Colors.orange.shade50, borderRadius: BorderRadius.circular(8)),
                            child: Row(children: [
                              Icon(Icons.info_outline, size: 14, color: Colors.orange.shade700),
                              const SizedBox(width: 6),
                              Text('Due Amount: ₹${dueAmount.toStringAsFixed(2)}', style: TextStyle(fontSize: 12, color: Colors.orange.shade700, fontWeight: FontWeight.w600)),
                            ]),
                          ),
                        const SizedBox(height: 20),
                        Row(children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.pop(ctx),
                              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                              child: const Text('Cancel'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(backgroundColor: const Color(BrandHex.staff), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                              onPressed: () async {
                                if (selectedPlanId.isEmpty) {
                                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select a plan'), backgroundColor: Colors.orange));
                                  return;
                                }
                                Navigator.pop(ctx);
                                try {
                                  final payload = {
                                    'conversionModule': 'nutra',
                                    'membershipPlan': selectedPlan['name'] ?? '',
                                    'membershipPlanId': selectedPlanId,
                                    'planAmount': planPrice,
                                    'planDuration': planDuration,
                                    'assignTrainer': assignTrainer.isEmpty ? null : assignTrainer,
                                    'discountType': discountType,
                                    'discount': discount,
                                    'finalAmount': finalAmount,
                                    'paidAmount': paidAmount,
                                    'dueAmount': dueAmount,
                                    'paymentMode': paymentMode,
                                    'startDate': DateFormat('yyyy-MM-dd').format(startDate),
                                    'endDate': DateFormat('yyyy-MM-dd').format(endDate),
                                    'nextPaymentDate': DateFormat('yyyy-MM-dd').format(endDate),
                                  };
                                  final res = await ApiService.post(ApiConstants.convertGymInquiry(enquiry['_id']), data: payload);
                                  if (res.data['success'] == true) {
                                    _fetchEnquiries();
                                    _fetchStats();
                                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Converted successfully!'), backgroundColor: Colors.green));
                                  }
                                } catch (_) {
                                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Conversion failed'), backgroundColor: Colors.red));
                                }
                              },
                              child: Text('Convert to Member'.t, style: TextStyle(fontWeight: FontWeight.bold)),
                            ),
                          ),
                        ]),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showAddEnquiryModal() {
    String gender = 'Male';
    String inquiryType = 'Membership';
    String fitnessGoal = _nutraGoals.isNotEmpty ? (_nutraGoals.first['name'] ?? 'General Fitness') : 'General Fitness';
    DateTime? followUpDate;

    _addNameCtrl.clear(); _addMobileCtrl.clear(); _addAltMobileCtrl.clear();
    _addEmailCtrl.clear(); _addAgeCtrl.clear(); _addCityCtrl.clear();
    _addAddressCtrl.clear(); _addMessageCtrl.clear(); _addFollowUpCtrl.clear();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
          child: DraggableScrollableSheet(
            initialChildSize: 0.85,
            maxChildSize: 0.95,
            minChildSize: 0.5,
            expand: false,
            builder: (_, ctrl) => Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
                  child: Row(
                    children: [
                      const Expanded(child: Text('Add New Enquiry', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold))),
                      IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx), padding: EdgeInsets.zero),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView(
                    controller: ctrl,
                    padding: const EdgeInsets.all(20),
                    children: [
                      TextFormField(controller: _addNameCtrl, decoration: const InputDecoration(labelText: 'Full Name *', border: OutlineInputBorder())),
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: gender,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'Gender *', border: OutlineInputBorder()),
                            items: ['Male', 'Female', 'Other'].map((g) => DropdownMenuItem(value: g, child: Text(g))).toList(),
                            onChanged: (v) => setModalState(() => gender = v!),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: TextFormField(controller: _addAgeCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Age *', border: OutlineInputBorder()))),
                      ]),
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(child: TextFormField(controller: _addMobileCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Mobile *', border: OutlineInputBorder()))),
                        const SizedBox(width: 12),
                        Expanded(child: TextFormField(controller: _addAltMobileCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Alt Mobile', border: OutlineInputBorder()))),
                      ]),
                      const SizedBox(height: 12),
                      TextFormField(controller: _addEmailCtrl, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder())),
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(child: TextFormField(controller: _addCityCtrl, decoration: const InputDecoration(labelText: 'City', border: OutlineInputBorder()))),
                        const SizedBox(width: 12),
                        Expanded(child: TextFormField(controller: _addAddressCtrl, decoration: const InputDecoration(labelText: 'Address', border: OutlineInputBorder()))),
                      ]),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value: inquiryType,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Enquiry Type *', border: OutlineInputBorder()),
                        items: ['Membership', 'Training', 'Personal Training', 'Classes', 'General Inquiry'].map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                        onChanged: (v) => setModalState(() => inquiryType = v!),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value: fitnessGoal,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Fitness Goal', border: OutlineInputBorder()),
                        items: _nutraGoals.isEmpty
                            ? ['General Fitness', 'Weight Loss', 'Muscle Building'].map((g) => DropdownMenuItem(value: g, child: Text(g))).toList()
                            : _nutraGoals.map((g) => DropdownMenuItem<String>(value: g['name']?.toString() ?? '', child: Text(g['name']?.toString() ?? ''))).toList(),
                        onChanged: (v) => setModalState(() => fitnessGoal = v!),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _addFollowUpCtrl,
                        readOnly: true,
                        decoration: const InputDecoration(labelText: 'Follow-up Date', border: OutlineInputBorder(), suffixIcon: Icon(Icons.calendar_today, size: 18)),
                        onTap: () async {
                          final date = await showDatePicker(context: context, initialDate: DateTime.now(), firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 365)));
                          if (date != null) {
                            setModalState(() {
                              followUpDate = date;
                              _addFollowUpCtrl.text = DateFormat('dd MMM yyyy').format(date);
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(controller: _addMessageCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Remark (Optional)', border: OutlineInputBorder())),
                      const SizedBox(height: 20),
                      Row(children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(ctx),
                            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                            child: const Text('Cancel'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(backgroundColor: const Color(BrandHex.staff), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                            onPressed: () async {
                              if (_addNameCtrl.text.isEmpty || _addMobileCtrl.text.isEmpty) {
                                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please fill Name & Mobile (*)'), backgroundColor: Colors.orange));
                                return;
                              }
                              Navigator.pop(ctx);
                              try {
                                final user = Provider.of<AuthProvider>(context, listen: false).nutraUser;
                                final payload = {
                                  'fullName': _addNameCtrl.text,
                                  'gender': gender,
                                  'age': int.tryParse(_addAgeCtrl.text) ?? 0,
                                  'mobileNumber': _addMobileCtrl.text,
                                  'alternateMobile': _addAltMobileCtrl.text,
                                  'email': _addEmailCtrl.text,
                                  'city': _addCityCtrl.text,
                                  'address': _addAddressCtrl.text,
                                  'inquiryType': inquiryType,
                                  'fitnessGoal': fitnessGoal,
                                  'followUpDate': followUpDate != null ? DateFormat('yyyy-MM-dd').format(followUpDate!) : null,
                                  'message': _addMessageCtrl.text,
                                  'organizationId': user?['organizationAssigned']?.toString() ?? user?['organizationId']?.toString() ?? (user?['organization'] is Map ? user!['organization']['_id']?.toString() : user?['organization']?.toString()) ?? user?['orgId']?.toString() ?? '',
                                };
                                final res = await ApiService.post(ApiConstants.gymInquiries, data: payload);
                                if (res.data['success'] == true) {
                                  _fetchEnquiries();
                                  _fetchStats();
                                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enquiry added!'), backgroundColor: Colors.green));
                                }
                              } catch (_) {
                                if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to add enquiry'), backgroundColor: Colors.red));
                              }
                            },
                            child: const Text('Add Enquiry', style: TextStyle(fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ]),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final user = Provider.of<AuthProvider>(context).nutraUser;
    final orgId = user?['organizationAssigned']?.toString() ?? user?['organizationId']?.toString() ?? (user?['organization'] is Map ? user!['organization']['_id']?.toString() : user?['organization']?.toString()) ?? user?['orgId']?.toString() ?? '';
    final enquiryUrl = 'https://acczite.in/nutra/public-Enquiry${orgId.isNotEmpty ? "?orgId=$orgId" : ""}';

    return Scaffold(
      backgroundColor: const Color(0xFFf8fafc),
      drawer: NutraReceptionistDrawer(currentRoute: 'Enquiries', onNavigate: widget.onNavigate),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: Color(BrandHex.staff)),
        title: const Text('Enquiries', style: TextStyle(color: Color(0xFF0f172a), fontWeight: FontWeight.bold)),
        actions: [
          IconButton(icon: const Icon(Icons.qr_code, color: Color(BrandHex.staff)), onPressed: () => setState(() => _showQR = !_showQR), tooltip: 'Show QR'),
          IconButton(icon: const Icon(Icons.table_chart_rounded, color: Colors.green), onPressed: _exportToExcel, tooltip: 'Export Excel'),
          IconButton(icon: const Icon(Icons.refresh, color: Color(BrandHex.staff)), onPressed: () { _fetchEnquiries(); _fetchStats(); }),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddEnquiryModal,
        backgroundColor: const Color(BrandHex.staff),
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('Add Enquiry', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
      body: Column(
        children: [
          // Stats bar
          if (_stats != null) _buildStatsBar(),

          // QR Panel
          if (_showQR) _buildQRPanel(enquiryUrl),

          // Search + Filters
          _buildFilters(),

          // List
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: Color(BrandHex.staff)))
                : _enquiries.isEmpty
                    ? _buildEmpty()
                    : RefreshIndicator(
                        onRefresh: _fetchEnquiries,
                        color: const Color(BrandHex.staff),
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                          itemCount: _enquiries.length,
                          itemBuilder: (context, index) => _buildCard(_enquiries[index]),
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  int _statVal(String key) {
    if (_stats == null) return 0;
    final v = _stats![key];
    if (v is int) return v;
    if (v is double) return v.toInt();
    if (v is List && v.isNotEmpty) {
      final first = v[0];
      if (first is Map) return (first['count'] ?? first['total'] ?? 0) as int;
    }
    if (v is Map) return (v['count'] ?? v['total'] ?? 0) as int;
    return 0;
  }

  int _numFrom(dynamic v) {
    if (v == null) return 0;
    if (v is int) return v;
    if (v is double) return v.toInt();
    return int.tryParse(v.toString()) ?? 0;
  }

  Widget _buildStatsBar() {
    // Handle both {total:[{count:N}]} and {totalInquiries:N} and {total:N} formats
    final total = _statVal('total') > 0
        ? _statVal('total')
        : _numFrom(_stats!['totalInquiries'] ?? _stats!['totalCount'] ?? _enquiries.length);
    final converted = _statVal('converted') > 0
        ? _statVal('converted')
        : _numFrom(_stats!['convertedCount'] ?? _stats!['totalConverted'] ?? 0);
    final pending = total - converted;
    final rate = total > 0 ? ((converted / total) * 100).toStringAsFixed(1) : '0';

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      child: Row(
        children: [
          _statChip('Total', total.toString(), Colors.blue),
          const SizedBox(width: 8),
          _statChip('Converted', converted.toString(), Colors.green),
          const SizedBox(width: 8),
          _statChip('Pending', pending.toString(), Colors.orange),
          const SizedBox(width: 8),
          _statChip('Rate', '$rate%', Colors.purple),
        ],
      ),
    );
  }

  Widget _statChip(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(color: color.withOpacity(0.08), borderRadius: BorderRadius.circular(10), border: Border.all(color: color.withOpacity(0.2))),
        child: Column(
          children: [
            FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: color))),
            Text(label, style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: color.withOpacity(0.8)), textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }

  Widget _buildQRPanel(String url) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(border: Border.all(color: const Color(BrandHex.staff)), borderRadius: BorderRadius.circular(10)),
            child: QrImageView(data: url, version: QrVersions.auto, size: 80, foregroundColor: const Color(BrandHex.staff)),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Visitor Enquiry QR', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                const SizedBox(height: 4),
                const Text('Display at reception for walk-ins to scan.', style: TextStyle(fontSize: 12, color: Colors.grey)),
                const SizedBox(height: 8),
                ElevatedButton.icon(
                  onPressed: () => launchUrl(Uri.parse(url)),
                  icon: const Icon(Icons.open_in_new, size: 14),
                  label: const Text('Open Form', style: TextStyle(fontSize: 12)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(BrandHex.staff),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ],
            ),
          ),
          IconButton(icon: const Icon(Icons.close, size: 20), onPressed: () => setState(() => _showQR = false)),
        ],
      ),
    );
  }

  Widget _buildFilters() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: Column(
        children: [
          // Search + Date row
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    hintText: 'Search name, phone...',
                    hintStyle: const TextStyle(fontSize: 13),
                    prefixIcon: const Icon(Icons.search, color: Colors.grey, size: 18),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFe2e8f0))),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFe2e8f0))),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(BrandHex.staff), width: 1.5)),
                    contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                    isDense: true,
                  ),
                  onChanged: (v) {
                    _searchDebounce = DateTime.now();
                    final snap = _searchDebounce!;
                    Future.delayed(const Duration(milliseconds: 600), () {
                      if (_searchDebounce == snap && mounted) {
                        setState(() => _searchTerm = v);
                        _fetchEnquiries();
                      }
                    });
                  },
                  onSubmitted: (v) { setState(() => _searchTerm = v); _fetchEnquiries(); },
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: () async {
                  if (_startDate.isNotEmpty) {
                    setState(() { _startDate = ''; _endDate = ''; });
                    _fetchEnquiries();
                    return;
                  }
                  final range = await showDateRangePicker(
                    context: context,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2100),
                    initialDateRange: DateTimeRange(start: DateTime.now().subtract(const Duration(days: 30)), end: DateTime.now()),
                  );
                  if (range != null) {
                    setState(() {
                      _startDate = DateFormat('yyyy-MM-dd').format(range.start);
                      _endDate = DateFormat('yyyy-MM-dd').format(range.end);
                    });
                    _fetchEnquiries();
                  }
                },
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: _startDate.isNotEmpty ? const Color(BrandHex.staffTint) : const Color(0xFFf8fafc),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _startDate.isNotEmpty ? const Color(BrandHex.staff) : const Color(0xFFe2e8f0)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.date_range, size: 16, color: _startDate.isNotEmpty ? const Color(BrandHex.staff) : Colors.grey),
                      if (_startDate.isNotEmpty) ...[
                        const SizedBox(width: 4),
                        const Icon(Icons.close, size: 14, color: Color(BrandHex.staff)),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Status filter chips
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _statusFilters.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final s = _statusFilters[i];
                final isSel = _filterStatus == s;
                return GestureDetector(
                  onTap: () { setState(() => _filterStatus = s); _fetchEnquiries(); },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: isSel ? const Color(BrandHex.staff) : Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: isSel ? const Color(BrandHex.staff) : const Color(0xFFe2e8f0)),
                    ),
                    child: Text(s, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isSel ? Colors.white : const Color(0xFF64748b))),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          const Divider(height: 1),
        ],
      ),
    );
  }

  Color _followUpColor(String? followUpStr) {
    if (followUpStr == null) return Colors.grey;
    try {
      final date = DateTime.parse(followUpStr);
      final today = DateTime.now();
      final todayOnly = DateTime(today.year, today.month, today.day);
      final dateOnly = DateTime(date.year, date.month, date.day);
      if (dateOnly.isAtSameMomentAs(todayOnly)) return Colors.amber.shade700;
      if (dateOnly.isBefore(todayOnly)) return Colors.red;
      return const Color(BrandHex.staff);
    } catch (_) { return Colors.grey; }
  }

  Widget _buildCard(Map<String, dynamic> e) {
    final isConverted = e['convertedToMember'] == true || e['status']?.toString().toLowerCase() == 'converted';
    final name = e['fullName'] ?? 'Unknown';
    final phone = e['mobileNumber'] ?? '';
    final city = e['city'] ?? '';
    final status = e['status']?.toString() ?? 'New';
    final type = e['inquiryType'] ?? e['EnquiryType'] ?? '';
    final goal = e['fitnessGoal'] ?? '';
    final followUp = e['followUpDate'];
    final addedBy = e['assignedToStaff']?['fullName']?.toString() ?? e['addedBy']?.toString() ?? '';
    final fuColor = _followUpColor(followUp);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isConverted ? const Color(BrandHex.staff).withOpacity(0.4) : const Color(0xFFe2e8f0),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: isConverted ? const Color(BrandHex.staff) : const Color(0xFF6366f1),
                  child: Text(name.isNotEmpty ? name[0].toUpperCase() : 'N', style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF0f172a)), overflow: TextOverflow.ellipsis),
                      Text(
                        [if (phone.isNotEmpty) phone, if (city.isNotEmpty) city].join(' · '),
                        style: const TextStyle(fontSize: 11, color: Colors.grey),
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (addedBy.isNotEmpty)
                        Text('By: $addedBy', style: const TextStyle(fontSize: 10, color: Colors.grey), overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
                _statusBadge(status),
              ],
            ),
            if (type.isNotEmpty || goal.isNotEmpty || followUp != null) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  if (type.isNotEmpty) _tag(type, const Color(0xFF6366f1)),
                  if (goal.isNotEmpty) _tag(goal, const Color(BrandHex.staff)),
                  if (followUp != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: fuColor.withOpacity(0.1), borderRadius: BorderRadius.circular(6), border: Border.all(color: fuColor.withOpacity(0.3))),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.alarm_on_rounded, size: 11, color: fuColor),
                          const SizedBox(width: 3),
                          Text(DateFormat('dd MMM').format(DateTime.parse(followUp)), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fuColor)),
                        ],
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            const Divider(height: 1),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  if (phone.isNotEmpty)
                    _actionBtn(Icons.call_rounded, 'Call', Colors.teal, () => _callMember(phone)),
                  if (!isConverted) ...[
                    _actionBtn(Icons.update_rounded, 'Follow-Up', Colors.orange, () => _showFollowUpModal(e)),
                    _actionBtn(Icons.thumb_down_alt_outlined, 'Not Int.', Colors.red.shade400, () => _handleNotInterested(e['_id']?.toString() ?? '')),
                    _actionBtn(Icons.check_circle_outline_rounded, 'Convert', Colors.green, () => _showConvertModal(e)),
                  ],
                  _actionBtn(Icons.visibility_outlined, 'View', const Color(BrandHex.staff), () => _showViewModal(e)),
                  _actionBtn(Icons.delete_outline_rounded, 'Del', Colors.red, () => _showDeleteConfirm(e['_id']?.toString() ?? '')),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _actionBtn(IconData icon, String label, Color color, VoidCallback onTap) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), minimumSize: Size.zero, tapTargetSize: MaterialTapTargetSize.shrinkWrap),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 3),
          Text(label, style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(_apiError != null ? Icons.wifi_off_rounded : Icons.inbox_outlined, size: 64, color: Colors.grey.shade300),
          const SizedBox(height: 12),
          Text(
            _apiError != null ? 'Failed to load data' : (_filterStatus == 'All' ? 'No enquiries yet' : 'No $_filterStatus enquiries'),
            style: const TextStyle(color: Colors.grey, fontSize: 14),
          ),
          if (_apiError != null) ...[
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(_apiError!, style: const TextStyle(color: Colors.red, fontSize: 11), textAlign: TextAlign.center),
            ),
          ],
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: () { _fetchEnquiries(); _fetchStats(); },
            icon: const Icon(Icons.refresh, size: 16),
            label: const Text('Retry'),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(BrandHex.staff), foregroundColor: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _statusBadge(String status) {
    Color color = Colors.blue;
    final s = status.toLowerCase();
    if (s == 'follow-up') color = Colors.orange;
    else if (s == 'converted') color = Colors.green;
    else if (s == 'interested') color = const Color(BrandHex.staff);
    else if (s == 'not interested' || s == 'cold') color = Colors.red;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(20)),
      child: Text(status, style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: color), overflow: TextOverflow.ellipsis),
    );
  }

  Widget _tag(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: color.withOpacity(0.08), borderRadius: BorderRadius.circular(6), border: Border.all(color: color.withOpacity(0.2))),
      child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color)),
    );
  }
}
