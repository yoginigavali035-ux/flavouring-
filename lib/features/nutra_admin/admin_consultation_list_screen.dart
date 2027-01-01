import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import '../../core/services/api_service.dart';
import '../../core/constants/api_constants.dart';
import 'package:intl/intl.dart';
import 'admin_consultation_form_screen.dart';
import 'package:nutraite/core/extensions/string_extension.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:provider/provider.dart';

class AdminConsultationListScreen extends StatefulWidget {
  final String? initialSearchQuery;
  const AdminConsultationListScreen({Key? key, this.initialSearchQuery}) : super(key: key);

  @override
  State<AdminConsultationListScreen> createState() => _AdminConsultationListScreenState();
}

class _AdminConsultationListScreenState extends State<AdminConsultationListScreen> {
  List<dynamic> _consultations = [];
  bool _isLoading = true;
  late TextEditingController _searchController;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.initialSearchQuery ?? '');
    _searchQuery = widget.initialSearchQuery ?? '';
    _fetchConsultations();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchConsultations() async {
    setState(() => _isLoading = true);
    try {
      final response = await ApiService.get(ApiConstants.nutraConsultationsAll);
      if (response.data['success'] == true) {
        setState(() {
          _consultations = response.data['data'] ?? [];
          _isLoading = false;
        });
      } else {
        setState(() => _isLoading = false);
      }
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load assessments: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  List<dynamic> get _filteredConsultations {
    if (_searchQuery.isEmpty) return _consultations;
    final q = _searchQuery.toLowerCase();
    return _consultations.where((item) {
      final name = (item['userId']?['name'] ?? '').toLowerCase();
      final email = (item['userId']?['email'] ?? '').toLowerCase();
      return name.contains(q) || email.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F2),
      appBar: AppBar(
        backgroundColor: const Color(BrandHex.primary),
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text('Member Assessments'.t, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(BrandHex.primary)))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeaderStats(),
                _buildSearchBar(),
                Expanded(
                  child: _filteredConsultations.isEmpty
                      ? _buildEmptyState()
                      : _buildGrid(),
                ),
              ],
            ),
    );
  }

  Widget _buildHeaderStats() {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.indigo.shade600,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(color: Colors.indigo.shade100, blurRadius: 10, offset: const Offset(0, 4)),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('TOTAL ASSESSMENTS', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 1)),
            Text('${_consultations.length}', style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900)),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: TextField(
          controller: _searchController,
          decoration: const InputDecoration(
            hintText: 'Search by member name or email...',
            prefixIcon: Icon(Icons.search, color: Colors.grey),
            border: InputBorder.none,
            contentPadding: EdgeInsets.symmetric(vertical: 14),
          ),
          onChanged: (val) => setState(() => _searchQuery = val),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.assignment_outlined, size: 64, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          const Text('No assessments found', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.grey)),
          const SizedBox(height: 8),
          const Text('Try adjusting your search criteria', style: TextStyle(color: Colors.grey)),
        ],
      ),
    );
  }

  Widget _buildGrid() {
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: MediaQuery.of(context).size.width > 600 ? 3 : 2,
        childAspectRatio: MediaQuery.of(context).size.width < 400 ? 0.68 : 0.75,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: _filteredConsultations.length,
      itemBuilder: (context, index) {
        final item = _filteredConsultations[index];
        final bool isCompleted = item['hasAssessment'] == true;
        final name = item['userId']?['name'] ?? 'Unknown User';
        final email = item['userId']?['email'] ?? 'No email provided';
        
        return Card(
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: Colors.grey.shade200)),
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(color: Colors.indigo.shade50, borderRadius: BorderRadius.circular(10)),
                      child: const Icon(Icons.people, color: Colors.indigo, size: 18),
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        decoration: BoxDecoration(
                          color: isCompleted ? Colors.green.shade50 : Colors.amber.shade50,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(isCompleted ? Icons.check_circle : Icons.warning_amber_rounded, size: 10, color: isCompleted ? Colors.green : Colors.amber.shade700),
                            const SizedBox(width: 4),
                            Flexible(child: Text(isCompleted ? 'COMPLETED' : 'PENDING', style: TextStyle(fontSize: 8, fontWeight: FontWeight.w900, color: isCompleted ? Colors.green.shade700 : Colors.amber.shade700), maxLines: 1, overflow: TextOverflow.ellipsis)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14), maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(email, style: TextStyle(color: Colors.grey.shade500, fontSize: 11, fontWeight: FontWeight.w500), maxLines: 1, overflow: TextOverflow.ellipsis),
                const Spacer(),
                const Divider(height: 1),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.calendar_today, size: 12, color: Colors.grey),
                    const SizedBox(width: 4),
                    Flexible(child: Text(item['updatedAt'] != null ? DateFormat('dd MMM yyyy').format(DateTime.parse(item['updatedAt'])) : 'N/A', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey), maxLines: 1, overflow: TextOverflow.ellipsis)),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.grey.shade50,
                      foregroundColor: Colors.indigo,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                    onPressed: () {
                      final uid = (item['userId'] is Map) 
                          ? (item['userId']['_id'] ?? item['userId']['id'] ?? '') 
                          : (item['userId'] ?? item['_id'] ?? item['id'] ?? '');
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => AdminConsultationFormScreen(
                            userId: uid.toString(),
                            userName: name,
                          ),
                        ),
                      );
                    },
                    child: const Text('View', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
