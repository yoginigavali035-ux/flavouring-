import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import '../../core/constants/api_constants.dart';
import '../../core/services/api_service.dart';
import 'admin_navigation.dart';
import 'package:nutraite/core/extensions/string_extension.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:provider/provider.dart';

class AdminFeedbackScreen extends StatefulWidget {
  const AdminFeedbackScreen({Key? key}) : super(key: key);

  @override
  State<AdminFeedbackScreen> createState() => _AdminFeedbackScreenState();
}

class _AdminFeedbackScreenState extends State<AdminFeedbackScreen> {
  static const _teal = Color(BrandHex.primary);
  static const _bg = Color(0xFFF7F7F2);
  static const _dark = Color(BrandHex.ink);
  static const _gray = Color(BrandHex.inkSubtle);
  
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  
  bool _isLoading = true;
  List<dynamic> _feedbacks = [];
  String _searchTerm = '';
  String _filterType = 'All';

  @override
  void initState() {
    super.initState();
    _fetchFeedbacks();
  }

  Future<void> _fetchFeedbacks() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService.get(ApiConstants.nutraAdminFeedbackAll);
      if (res.data != null && res.data['success'] == true) {
        setState(() {
          _feedbacks = res.data['data'] ?? [];
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load feedback: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<dynamic> get _filteredFeedbacks {
    return _feedbacks.where((item) {
      final subject = (item['subject']?.toString() ?? '').toLowerCase();
      final memberName = (item['memberId']?['name']?.toString() ?? '').toLowerCase();
      final matchesSearch = subject.contains(_searchTerm.toLowerCase()) || memberName.contains(_searchTerm.toLowerCase());
      final matchesFilter = _filterType == 'All' || item['type'] == _filterType;
      return matchesSearch && matchesFilter;
    }).toList();
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'Pending': return Colors.amber.shade700;
      case 'Reviewed': return Colors.blue.shade600;
      case 'Resolved': return Colors.green.shade600;
      default: return _gray;
    }
  }

  Color _getStatusBgColor(String status) {
    switch (status) {
      case 'Pending': return Colors.amber.shade50;
      case 'Reviewed': return Colors.blue.shade50;
      case 'Resolved': return Colors.green.shade50;
      default: return Colors.grey.shade100;
    }
  }

  void _showFeedbackDetails(Map<String, dynamic> item) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _FeedbackDetailSheet(item: item),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: _bg,
      drawer: const NutraAdminDrawer(currentRoute: 'Feedback & Complaints'),
      appBar: AppBar(
        title: const Text('Feedback Logs', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: Colors.white)),
        elevation: 0,
        backgroundColor: const Color(BrandHex.primary),
        foregroundColor: Colors.white,
        centerTitle: false,
        leading: IconButton(
          icon: const Icon(Icons.menu_rounded, color: Colors.white),
          onPressed: () => _scaffoldKey.currentState?.openDrawer(),
        ),
      ),
      body: Column(
        children: [
          // Search & Filter Header
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              children: [
                TextField(
                  onChanged: (val) => setState(() => _searchTerm = val),
                  decoration: InputDecoration(
                    hintText: 'Search subjects or members...',
                    hintStyle: TextStyle(color: _gray.withOpacity(0.6), fontSize: 14),
                    prefixIcon: const Icon(Icons.search_rounded, color: _gray, size: 20),
                    filled: true,
                    fillColor: const Color(0xFFf8fafc),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  height: 36,
                  decoration: BoxDecoration(
                    color: const Color(0xFFf8fafc),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: ['All', 'Feedback', 'Complaint'].map((t) {
                      final isSelected = _filterType == t;
                      return Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _filterType = t),
                          child: Container(
                            margin: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              color: isSelected ? Colors.white : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                              boxShadow: isSelected ? [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 4, offset: const Offset(0, 2))] : null,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              t,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                color: isSelected ? _teal : _gray,
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                )
              ],
            ),
          ),

          // List
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: _teal))
                : _filteredFeedbacks.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.inbox_rounded, size: 64, color: _gray.withOpacity(0.3)),
                            const SizedBox(height: 16),
                            Text('No logs found', style: TextStyle(color: _gray.withOpacity(0.7), fontSize: 16, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _filteredFeedbacks.length,
                        itemBuilder: (context, index) {
                          final item = _filteredFeedbacks[index];
                          final isComplaint = item['type'] == 'Complaint';
                          final status = item['status']?.toString() ?? 'Pending';
                          
                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 10, offset: const Offset(0, 4))],
                            ),
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: () => _showFeedbackDetails(item),
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: isComplaint ? Colors.red.shade50 : _teal.withOpacity(0.1),
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                        child: Icon(
                                          isComplaint ? Icons.warning_rounded : Icons.chat_bubble_rounded,
                                          color: isComplaint ? Colors.red.shade500 : _teal,
                                          size: 20,
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                  decoration: BoxDecoration(
                                                    color: _getStatusBgColor(status),
                                                    borderRadius: BorderRadius.circular(6),
                                                  ),
                                                  child: Text(
                                                    status.toUpperCase(),
                                                    style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: _getStatusColor(status)),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Text(
                                                  (item['category']?.toString() ?? '').toUpperCase(),
                                                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: _gray.withOpacity(0.6), letterSpacing: 0.5),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 6),
                                            Text(
                                              item['subject']?.toString() ?? 'No Subject',
                                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: _dark),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            const SizedBox(height: 6),
                                            Row(
                                              children: [
                                                Icon(Icons.person_rounded, size: 12, color: _gray.withOpacity(0.6)),
                                                const SizedBox(width: 4),
                                                Text(
                                                  item['memberId']?['name']?.toString() ?? 'Unknown',
                                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: _gray),
                                                ),
                                                const Spacer(),
                                                Text(
                                                  _formatDate(item['createdAt']),
                                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _gray.withOpacity(0.8)),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  String _formatDate(String? isoString) {
    if (isoString == null) return '';
    try {
      final d = DateTime.parse(isoString);
      return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
    } catch (e) {
      return '';
    }
  }
}

class _FeedbackDetailSheet extends StatelessWidget {
  final Map<String, dynamic> item;
  
  const _FeedbackDetailSheet({Key? key, required this.item}) : super(key: key);

  static const _teal = Color(BrandHex.staff);
  static const _dark = Color(0xFF1e2d10);
  static const _gray = Color(0xFF64748b);

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final status = item['status']?.toString() ?? 'Pending';
    final memberName = item['memberId']?['name']?.toString() ?? 'Unknown';
    final trainer = item['trainerId']?['user'];
    final trainerName = trainer != null ? (trainer['fullName'] ?? trainer['name'] ?? 'Unknown Trainer') : null;

    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFFF8FAFC),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)))),
              const SizedBox(height: 24),
              
              Text(item['subject']?.toString() ?? '', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: _dark)),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(item['type']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: _teal)),
                  const Padding(padding: EdgeInsets.symmetric(horizontal: 6), child: Text('•', style: TextStyle(color: _gray))),
                  Text(item['category']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: _gray)),
                ],
              ),
              const SizedBox(height: 24),

              const Text('MESSAGE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.grey, letterSpacing: 1)),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.grey.shade200)),
                child: Text(
                  item['description']?.toString() ?? '',
                  style: const TextStyle(fontSize: 14, color: _dark, height: 1.5, fontWeight: FontWeight.w500),
                ),
              ),
              const SizedBox(height: 20),

              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.grey.shade200)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('STATUS', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Colors.grey, letterSpacing: 1)),
                          const SizedBox(height: 4),
                          Text(status, style: const TextStyle(fontWeight: FontWeight.bold, color: _dark, fontSize: 14)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.grey.shade200)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('DATE', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Colors.grey, letterSpacing: 1)),
                          const SizedBox(height: 4),
                          Text(_formatDate(item['createdAt']), style: const TextStyle(fontWeight: FontWeight.bold, color: _dark, fontSize: 14)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              const Text('SUBMITTED BY', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.grey, letterSpacing: 1)),
              const SizedBox(height: 12),
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: _teal.withOpacity(0.1),
                    radius: 20,
                    child: Text(memberName[0].toUpperCase(), style: const TextStyle(fontWeight: FontWeight.bold, color: _teal)),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(memberName, style: TextStyle(fontWeight: FontWeight.bold, color: _dark, fontSize: 14)),
                      Text('MEMBER'.t, style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Colors.grey, letterSpacing: 0.5)),
                    ],
                  ),
                ],
              ),

              if (trainerName != null) ...[
                const SizedBox(height: 24),
                const Text('REPORTED TRAINER', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.grey, letterSpacing: 1)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: Colors.red.shade50,
                      radius: 20,
                      child: Text(trainerName[0].toUpperCase(), style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red.shade600)),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(trainerName, style: const TextStyle(fontWeight: FontWeight.bold, color: _dark, fontSize: 14)),
                        const Text('TRAINER', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Colors.grey, letterSpacing: 0.5)),
                      ],
                    ),
                  ],
                ),
              ],

              const SizedBox(height: 32),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade300, style: BorderStyle.solid),
                ),
                child: Row(
                  children: [
                    Icon(Icons.shield_rounded, size: 16, color: Colors.grey.shade400),
                    const SizedBox(width: 8),
                    const Text('Administrator Read-Only View', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey)),
                  ],
                ),
              )
            ],
          ),
        ),
      ),
    );
  }

  String _formatDate(String? isoString) {
    if (isoString == null) return '';
    try {
      final d = DateTime.parse(isoString);
      return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
    } catch (e) {
      return '';
    }
  }
}
