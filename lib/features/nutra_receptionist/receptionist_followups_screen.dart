import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/constants/api_constants.dart';
import '../../core/services/api_service.dart';
import 'receptionist_navigation.dart';

class ReceptionistFollowUpsScreen extends StatefulWidget {
  final Function(int)? onNavigate;
  const ReceptionistFollowUpsScreen({Key? key, this.onNavigate}) : super(key: key);

  @override
  State<ReceptionistFollowUpsScreen> createState() => _ReceptionistFollowUpsScreenState();
}

class _ReceptionistFollowUpsScreenState extends State<ReceptionistFollowUpsScreen> {
  bool _isLoading = true;
  List<dynamic> _followUps = [];
  String _search = '';

  @override
  void initState() {
    super.initState();
    _fetchFollowUps();
  }

  Future<void> _fetchFollowUps() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService.get('${ApiConstants.gymInquiries}?limit=200&todayFollowup=true');
      if (mounted && res.data['success'] == true) {
        setState(() {
          _followUps = res.data['data'] ?? [];
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<dynamic> get _filtered {
    final q = _search.trim().toLowerCase();
    if (q.isEmpty) return _followUps;
    return _followUps.where((e) {
      return (e['fullName'] ?? '').toString().toLowerCase().contains(q) ||
          (e['mobileNumber'] ?? '').toString().toLowerCase().contains(q) ||
          (e['status'] ?? '').toString().toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _callMember(String? phone) async {
    if (phone == null || phone.isEmpty) return;
    final uri = Uri.parse('tel:$phone');
    try { await launchUrl(uri); } catch (_) {}
  }

  void _showUpdateStatusModal(Map<String, dynamic> enquiry) {
    String selectedStatus = enquiry['status']?.toString() ?? 'New';
    final noteCtrl = TextEditingController();
    DateTime? followUpDate;
    final followUpCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Update Follow-Up Status', style: TextStyle(fontWeight: FontWeight.bold)),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: selectedStatus,
                  decoration: const InputDecoration(labelText: 'Status', border: OutlineInputBorder()),
                  items: ['New', 'Follow-up', 'Interested', 'Not Interested', 'Cold', 'Converted'].map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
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
                    suffixIcon: Icon(Icons.calendar_today),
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
                        followUpCtrl.text = DateFormat('yyyy-MM-dd').format(date);
                      });
                    }
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(BrandHex.staff), foregroundColor: Colors.white),
              onPressed: () async {
                Navigator.pop(ctx);
                try {
                  final id = enquiry['_id'];
                  final payload = {
                    'status': selectedStatus,
                    'notes': noteCtrl.text,
                    if (followUpDate != null) 'followUpDate': DateFormat('yyyy-MM-dd').format(followUpDate!),
                  };
                  // Update enquiry status via PUT/PATCH
                  await ApiService.put('${ApiConstants.gymInquiries}/$id', data: payload);
                  _fetchFollowUps();
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Status updated!'), backgroundColor: Colors.green));
                } catch (e) {
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e'), backgroundColor: Colors.red));
                }
              },
              child: const Text('Update'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final today = DateFormat('EEEE, dd MMMM yyyy').format(DateTime.now());

    return Scaffold(
      backgroundColor: const Color(0xFFf8fafc),
      drawer: NutraReceptionistDrawer(currentRoute: 'Follow-Ups', onNavigate: widget.onNavigate),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: Color(BrandHex.staff)),
        title: const Text("Today's Follow-Ups", style: TextStyle(color: Color(0xFF0f172a), fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            onPressed: _fetchFollowUps,
            icon: const Icon(Icons.refresh, color: Color(BrandHex.staff)),
          ),
        ],
      ),
      body: Column(
        children: [
          // Date header
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('TODAY\'S FOLLOW-UPS', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(BrandHex.staff), letterSpacing: 1)),
                    Text(today, style: const TextStyle(fontSize: 13, color: Color(0xFF64748b), fontWeight: FontWeight.w500)),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(BrandHex.staffTint),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(BrandHex.staffTintStrong)),
                  ),
                  child: Column(
                    children: [
                      Text('${_followUps.length}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Color(BrandHex.staff))),
                      const Text('DUE TODAY', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Color(BrandHex.staffDeep), letterSpacing: 1.5)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Search
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: TextField(
              onChanged: (v) => setState(() => _search = v),
              decoration: InputDecoration(
                hintText: 'Search by name or phone...',
                prefixIcon: const Icon(Icons.search, size: 18, color: Colors.grey),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFe2e8f0))),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFe2e8f0))),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(BrandHex.staff), width: 2)),
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
              ),
            ),
          ),

          // List
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: Color(BrandHex.staff)))
                : _filtered.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.calendar_today_outlined, size: 64, color: Colors.grey.shade300),
                            const SizedBox(height: 16),
                            Text(
                              _followUps.isEmpty ? 'No follow-ups scheduled for today!' : 'No results match your search.',
                              style: const TextStyle(color: Colors.grey, fontSize: 14, fontWeight: FontWeight.w500),
                            ),
                            if (_followUps.isEmpty) ...[
                              const SizedBox(height: 8),
                              const Text('Great work! All follow-ups are done.', style: TextStyle(color: Colors.grey, fontSize: 12)),
                            ],
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _fetchFollowUps,
                        color: const Color(BrandHex.staff),
                        child: ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                          itemCount: _filtered.length,
                          itemBuilder: (context, index) {
                            final e = _filtered[index];
                            final name = e['fullName'] ?? 'Unknown';
                            final phone = e['mobileNumber'] ?? '';
                            final status = e['status'] ?? 'New';
                            final followUp = e['followUpDate'];
                            final fitnessGoal = e['fitnessGoal'] ?? '';
                            final inquiryType = e['inquiryType'] ?? e['EnquiryType'] ?? '';
                            final notes = e['notes'] ?? e['message'] ?? '';

                            return Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: const Color(0xFFf1f5f9)),
                              ),
                              child: Column(
                                children: [
                                  // Main content
                                  Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Container(
                                          width: 48,
                                          height: 48,
                                          decoration: BoxDecoration(
                                            gradient: const LinearGradient(
                                              colors: [Color(BrandHex.staff), Color(BrandHex.staffBright)],
                                            ),
                                            borderRadius: BorderRadius.circular(14),
                                          ),
                                          child: Center(
                                            child: Text(
                                              name.isNotEmpty ? name[0].toUpperCase() : 'N',
                                              style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 16),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0f172a))),
                                                  ),
                                                  _buildStatusBadge(status),
                                                ],
                                              ),
                                              const SizedBox(height: 4),
                                              Row(
                                                children: [
                                                  const Icon(Icons.phone, size: 14, color: Color(BrandHex.staff)),
                                                  const SizedBox(width: 4),
                                                  Text(phone, style: const TextStyle(fontSize: 13, color: Color(0xFF64748b), fontWeight: FontWeight.w500)),
                                                ],
                                              ),
                                              if (fitnessGoal.isNotEmpty || inquiryType.isNotEmpty) ...[
                                                const SizedBox(height: 6),
                                                Wrap(
                                                  spacing: 6,
                                                  children: [
                                                    if (inquiryType.isNotEmpty) _buildChip(inquiryType, Colors.indigo),
                                                    if (fitnessGoal.isNotEmpty) _buildChip(fitnessGoal, Colors.green),
                                                  ],
                                                ),
                                              ],
                                              if (notes.isNotEmpty) ...[
                                                const SizedBox(height: 8),
                                                Container(
                                                  padding: const EdgeInsets.all(10),
                                                  decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(8)),
                                                  child: Text(notes, style: const TextStyle(fontSize: 12, color: Color(0xFF64748b), fontStyle: FontStyle.italic), maxLines: 2, overflow: TextOverflow.ellipsis),
                                                ),
                                              ],
                                              if (followUp != null) ...[
                                                const SizedBox(height: 8),
                                                Row(
                                                  children: [
                                                    Icon(Icons.alarm_on_rounded, size: 14, color: Colors.orange.shade700),
                                                    const SizedBox(width: 4),
                                                    Text(
                                                      'Follow-up: ${DateFormat('dd MMM yyyy').format(DateTime.parse(followUp))}',
                                                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.orange.shade700),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),

                                  // Action bar
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFf8fafc),
                                      border: Border(top: BorderSide(color: Colors.grey.shade100)),
                                      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
                                    ),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        if (phone.isNotEmpty)
                                          TextButton.icon(
                                            onPressed: () => _callMember(phone),
                                            icon: const Icon(Icons.call_rounded, size: 16, color: Color(BrandHex.staff)),
                                            label: const Text('Call', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(BrandHex.staff))),
                                          ),
                                        TextButton.icon(
                                          onPressed: () => _showUpdateStatusModal(Map<String, dynamic>.from(e)),
                                          icon: const Icon(Icons.edit_note_rounded, size: 16, color: Colors.indigo),
                                          label: const Text('Update', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.indigo)),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBadge(String status) {
    Color color = Colors.blue;
    final s = status.toLowerCase();
    if (s == 'new') color = Colors.blue;
    else if (s == 'follow-up') color = Colors.orange;
    else if (s == 'interested') color = const Color(BrandHex.staff);
    else if (s == 'converted') color = Colors.green;
    else if (s == 'not interested' || s == 'cold') color = Colors.red;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(20)),
      child: Text(status.toUpperCase(), style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: color)),
    );
  }

  Widget _buildChip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: color.withOpacity(0.08), borderRadius: BorderRadius.circular(6)),
      child: Text(label, style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600)),
    );
  }
}
