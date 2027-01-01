import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/constants/api_constants.dart';
import '../../core/services/api_service.dart';
import '../nutra_admin/admin_create_member_modal.dart';
import 'receptionist_navigation.dart';
import 'package:nutraite/core/extensions/string_extension.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:provider/provider.dart';

class ReceptionistMembersScreen extends StatefulWidget {
  final bool openCreateModal;
  final Function(int)? onNavigate;
  const ReceptionistMembersScreen({Key? key, this.openCreateModal = false, this.onNavigate}) : super(key: key);

  @override
  State<ReceptionistMembersScreen> createState() => _ReceptionistMembersScreenState();
}

class _ReceptionistMembersScreenState extends State<ReceptionistMembersScreen> {
  bool _isLoading = true;
  List<dynamic> _members = [];
  String _search = '';
  String _viewMode = 'grid';
  bool _isEditLoading = false;

  // Create/Edit Modal
  bool _showCreateModal = false;
  bool _isEditing = false;
  Map<String, dynamic>? _editingData;

  // View Profile
  bool _showProfileModal = false;
  Map<String, dynamic>? _profileData;
  bool _isProfileLoading = false;

  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _fetchMembers();
    if (widget.openCreateModal) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        setState(() => _showCreateModal = true);
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchMembers() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService.get(ApiConstants.nutraAdminMembers);
      if (mounted && res.data['success'] == true) {
        setState(() {
          _members = res.data['data'] ?? [];
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _getMemberName(Map m) =>
      m['name'] ?? m['fullName'] ?? m['user']?['fullName'] ?? m['user']?['name'] ?? 'Unknown';

  String _getMemberEmail(Map m) =>
      m['email'] ?? m['user']?['email'] ?? 'No email';

  String _getTrainer(Map m) {
    final t1 = m['assignedTrainer'] ?? m['assignTrainer'] ?? m['trainerId']?['user']?['name'] ?? m['trainerId']?['name'] ?? '';
    final t2 = m['assignedTrainer2'] ?? m['assignTrainer2'] ?? m['trainer2Id']?['user']?['name'] ?? '';
    if (t1.toString().isNotEmpty && t2.toString().isNotEmpty) return '$t1 & $t2';
    return t1.toString().isNotEmpty ? t1.toString() : (t2.toString().isNotEmpty ? t2.toString() : 'Unassigned');
  }

  String _getJoinDate(Map m) {
    final raw = m['joinDate'] ?? m['createdAt'] ?? m['startDate'];
    if (raw == null) return 'N/A';
    try {
      return DateFormat('dd MMM yyyy').format(DateTime.parse(raw));
    } catch (_) {
      return raw.toString();
    }
  }

  List<dynamic> get _filtered {
    final q = _search.trim().toLowerCase();
    if (q.isEmpty) return _members;
    return _members.where((m) {
      return _getMemberName(m).toLowerCase().contains(q) ||
          _getMemberEmail(m).toLowerCase().contains(q) ||
          _getTrainer(m).toLowerCase().contains(q) ||
          (m['status'] ?? '').toString().toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _handleViewProfile(Map member) async {
    setState(() => _isProfileLoading = true);
    try {
      final id = member['id'] ?? member['_id'];
      final res = await ApiService.get(ApiConstants.nutraMemberDetail(id.toString()));
      setState(() {
        _profileData = res.data['data'] ?? member;
        _showProfileModal = true;
        _isProfileLoading = false;
      });
    } catch (_) {
      setState(() {
        _profileData = Map<String, dynamic>.from(member);
        _showProfileModal = true;
        _isProfileLoading = false;
      });
    }
  }

  Future<void> _handleEdit(Map member) async {
    setState(() => _isEditLoading = true);
    try {
      final id = member['id'] ?? member['_id'];
      final res = await ApiService.get(ApiConstants.nutraMemberDetail(id.toString()));
      setState(() {
        _editingData = Map<String, dynamic>.from(res.data['data'] ?? member);
        _isEditing = true;
        _showCreateModal = true;
        _isEditLoading = false;
      });
    } catch (_) {
      setState(() {
        _editingData = Map<String, dynamic>.from(member);
        _isEditing = true;
        _showCreateModal = true;
        _isEditLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    return Scaffold(
      backgroundColor: const Color(0xFFf8fafc),
      drawer: NutraReceptionistDrawer(currentRoute: 'Members', onNavigate: widget.onNavigate),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: IconThemeData(color: Color(BrandHex.staff)),
        title: Text('Members'.t, style: TextStyle(color: Color(0xFF0f172a), fontWeight: FontWeight.bold)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: ElevatedButton.icon(
              onPressed: () {
                setState(() {
                  _isEditing = false;
                  _editingData = null;
                  _showCreateModal = true;
                });
              },
              icon: Icon(Icons.person_add_rounded, size: 16),
              label: Text('New Member'.t),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(BrandHex.staff),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                elevation: 0,
              ),
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              // Stats bar
              Container(
                color: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                child: Row(
                  children: [
                    _buildStatBadge('Total', _members.length.toString(), const Color(BrandHex.staff)),
                    const SizedBox(width: 16),
                    _buildStatBadge('Active', _members.where((m) => m['status'] == 'Active').length.toString(), Colors.green),
                    const SizedBox(width: 16),
                    _buildStatBadge('Unassigned', _members.where((m) => _getTrainer(m) == 'Unassigned').length.toString(), Colors.orange),
                  ],
                ),
              ),
              const Divider(height: 1),

              // Search + View toggle
              Container(
                color: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        onChanged: (v) => setState(() => _search = v),
                        decoration: InputDecoration(
                          hintText: 'Search members by name or email...',
                          prefixIcon: const Icon(Icons.search, size: 18, color: Colors.grey),
                          filled: true,
                          fillColor: const Color(0xFFf8fafc),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: Color(0xFFe2e8f0)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: Color(0xFFe2e8f0)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: Color(BrandHex.staff), width: 2),
                          ),
                          contentPadding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFFf8fafc),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFe2e8f0)),
                      ),
                      child: Row(
                        children: [
                          _buildViewToggleBtn('Grid', Icons.grid_view_rounded, 'grid'),
                          _buildViewToggleBtn('List', Icons.view_list_rounded, 'list'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),

              Expanded(
                child: _isLoading
                    ? const Center(child: CircularProgressIndicator(color: Color(BrandHex.staff)))
                    : _viewMode == 'grid'
                        ? _buildGrid()
                        : _buildList(),
              ),
            ],
          ),

          // Create/Edit Modal overlay
          if (_showCreateModal)
            _buildModalOverlay(
              title: _isEditing ? 'Edit Member Details' : 'Add New Member',
              onClose: () => setState(() => _showCreateModal = false),
              child: AdminCreateMemberModal(
                member: _isEditing ? _editingData : null,
                onSuccess: () {
                  setState(() => _showCreateModal = false);
                  _fetchMembers();
                },
              ),
            ),

          // View Profile Modal overlay
          if (_showProfileModal && _profileData != null)
            _buildModalOverlay(
              title: 'Member Profile',
              onClose: () => setState(() => _showProfileModal = false),
              child: _buildProfileContent(),
            ),
        ],
      ),
    );
  }

  Widget _buildStatBadge(String label, String value, Color color) {
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text('$label: ', style: const TextStyle(fontSize: 12, color: Color(0xFF64748b), fontWeight: FontWeight.w500)),
        Text(value, style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.bold)),
      ],
    );
  }

  Widget _buildViewToggleBtn(String label, IconData icon, String mode) {
    final isActive = _viewMode == mode;
    return GestureDetector(
      onTap: () => setState(() => _viewMode = mode),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isActive ? const Color(BrandHex.staff) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: isActive ? Colors.white : const Color(0xFF64748b)),
            const SizedBox(width: 4),
            Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isActive ? Colors.white : const Color(0xFF64748b))),
          ],
        ),
      ),
    );
  }

  Widget _buildGrid() {
    final list = _filtered;
    if (list.isEmpty) {
      return Center(child: Text('No members found.'.t, style: TextStyle(color: Color(0xFF64748b))));
    }
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: MediaQuery.of(context).size.width > 900 ? 3 : (MediaQuery.of(context).size.width > 600 ? 2 : 1),
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
        childAspectRatio: 1.3,
      ),
      itemCount: list.length,
      itemBuilder: (context, index) {
        final m = list[index];
        final name = _getMemberName(m);
        final isActive = m['status'] == 'Active';
        final trainer = _getTrainer(m);
        return Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFf1f5f9)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: const Color(BrandHex.staffTint),
                    child: Text(
                      name.isNotEmpty ? name[0].toUpperCase() : 'U',
                      style: const TextStyle(color: Color(BrandHex.staff), fontWeight: FontWeight.bold, fontSize: 18),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: isActive ? const Color(BrandHex.staffTint) : const Color(0xFFf8fafc),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: isActive ? const Color(BrandHex.staffTintStrong) : const Color(0xFFe2e8f0)),
                    ),
                    child: Text(
                      (m['status'] ?? 'Unknown').toString().toUpperCase(),
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: isActive ? const Color(BrandHex.staffDeep) : const Color(0xFF64748b)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0f172a)), maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(_getMemberEmail(m), style: const TextStyle(fontSize: 12, color: Color(0xFF64748b)), maxLines: 1, overflow: TextOverflow.ellipsis),
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('TRAINER', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF94a3b8), letterSpacing: 1)),
                      Text(
                        trainer,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: trainer == 'Unassigned' ? Colors.orange : const Color(0xFF0f172a)),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      const Text('JOINED', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF94a3b8), letterSpacing: 1)),
                      Text(_getJoinDate(m), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF0f172a))),
                    ],
                  ),
                ],
              ),
              const Divider(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: _isProfileLoading ? null : () => _handleViewProfile(m),
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Row(
                      children: [
                        Text('View Profile', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(BrandHex.staff))),
                        SizedBox(width: 2),
                        Icon(Icons.chevron_right, size: 14, color: Color(BrandHex.staff)),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: _isEditLoading ? null : () => _handleEdit(m),
                    icon: const Icon(Icons.edit_outlined, size: 18, color: Color(0xFF64748b)),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildList() {
    final list = _filtered;
    if (list.isEmpty) {
      return Center(child: Text('No members found.'.t, style: TextStyle(color: Color(0xFF64748b))));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: list.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final m = list[index];
        final name = _getMemberName(m);
        final isActive = m['status'] == 'Active';
        final trainer = _getTrainer(m);
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFf1f5f9)),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: const Color(BrandHex.staffTint),
                child: Text(
                  name.isNotEmpty ? name[0].toUpperCase() : 'U',
                  style: const TextStyle(color: Color(BrandHex.staff), fontWeight: FontWeight.bold, fontSize: 16),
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
                          child: Text(name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF0f172a)), maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: isActive ? const Color(BrandHex.staffTint) : const Color(0xFFf8fafc),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            (m['status'] ?? 'Unknown').toString().toUpperCase(),
                            style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: isActive ? const Color(BrandHex.staffDeep) : const Color(0xFF94a3b8)),
                          ),
                        ),
                      ],
                    ),
                    Text(_getMemberEmail(m), style: const TextStyle(fontSize: 12, color: Color(0xFF64748b)), maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Text('Trainer: ', style: const TextStyle(fontSize: 11, color: Color(0xFF94a3b8))),
                        Text(
                          trainer,
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: trainer == 'Unassigned' ? Colors.orange : const Color(0xFF475569)),
                        ),
                        const SizedBox(width: 16),
                        Text('Joined: ', style: const TextStyle(fontSize: 11, color: Color(0xFF94a3b8))),
                        Text(_getJoinDate(m), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF475569))),
                      ],
                    ),
                  ],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton(
                    onPressed: _isProfileLoading ? null : () => _handleViewProfile(m),
                    child: const Text('View', style: TextStyle(fontSize: 12, color: Color(BrandHex.staff), fontWeight: FontWeight.bold)),
                  ),
                  TextButton(
                    onPressed: _isEditLoading ? null : () => _handleEdit(m),
                    child: const Text('Edit', style: TextStyle(fontSize: 12, color: Color(0xFF64748b), fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildModalOverlay({required String title, required VoidCallback onClose, required Widget child}) {
    return Container(
      color: Colors.black54,
      child: Center(
        child: Container(
          constraints: BoxConstraints(
            maxWidth: 720,
            maxHeight: MediaQuery.of(context).size.height * 0.9,
          ),
          margin: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 12, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0f172a))),
                    ),
                    IconButton(onPressed: onClose, icon: const Icon(Icons.close)),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(child: child),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProfileContent() {
    final d = _profileData!;
    final name = d['name'] ?? d['fullName'] ?? 'Unknown';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Profile header
          Row(
            children: [
              CircleAvatar(
                radius: 36,
                backgroundColor: const Color(BrandHex.staffTint),
                child: Text(
                  name.isNotEmpty ? name[0].toUpperCase() : 'U',
                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(BrandHex.staff)),
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF0f172a))),
                    const SizedBox(height: 4),
                    Text(d['email'] ?? 'No email', style: const TextStyle(fontSize: 13, color: Color(0xFF64748b))),
                    Text(d['phone'] ?? d['mobileNumber'] ?? '', style: const TextStyle(fontSize: 13, color: Color(0xFF64748b))),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Plan Details
          _buildProfileSection('Plan Details', [
            _buildProfileRow('Plan Name', d['membershipPlan'] ?? 'N/A'),
            _buildProfileRow('Plan Amount', '₹${d['planAmount'] ?? 0}'),
            _buildProfileRow('Paid Amount', '₹${d['paidAmount'] ?? 0}'),
            _buildProfileRow('Due Amount', '₹${d['dueAmount'] ?? 0}'),
            _buildProfileRow('Payment Mode', d['paymentMode'] ?? 'N/A'),
            _buildProfileRow('Start Date', _formatDate(d['startDate'])),
            _buildProfileRow('End Date', _formatDate(d['endDate'])),
          ]),

          const SizedBox(height: 20),

          // Health Focus
          _buildProfileSection('Health Focus', [
            _buildProfileRow('Fitness Goal', d['fitnessGoal'] ?? 'N/A'),
            _buildProfileRow('BMI', d['bmi']?.toString() ?? 'N/A'),
            _buildProfileRow('BMR', '${d['bmr'] ?? 'N/A'} cal'),
            _buildProfileRow('Primary Trainer', d['assignedTrainer'] ?? d['assignTrainer'] ?? 'Unassigned'),
            _buildProfileRow('Medical Conditions', d['medicalConditions'] ?? 'None'),
          ]),

          const SizedBox(height: 20),

          // Personal Details
          _buildProfileSection('Personal Details', [
            _buildProfileRow('Date of Birth', _formatDate(d['dateOfBirth'])),
            _buildProfileRow('Gender', d['gender'] ?? 'N/A'),
            _buildProfileRow('Address', [d['address'], d['city'], d['state']].where((e) => e != null && e.toString().isNotEmpty).join(', ')),
          ]),

          const SizedBox(height: 20),

          // Emergency Contact
          _buildProfileSection('Emergency Contact', [
            _buildProfileRow('Contact Person', d['emergencyContactPerson'] ?? 'N/A'),
            _buildProfileRow('Contact Number', d['emergencyContactNumber'] ?? 'N/A'),
          ]),

          const SizedBox(height: 24),

          // Actions
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    setState(() => _showProfileModal = false);
                    _handleEdit(_profileData!);
                  },
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('Edit Profile', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: ElevatedButton(
                  onPressed: () => setState(() => _showProfileModal = false),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(BrandHex.staff),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    elevation: 0,
                  ),
                  child: const Text('Done', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildProfileSection(String title, List<Widget> rows) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border.all(color: const Color(0xFFf1f5f9)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title.toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF94a3b8), letterSpacing: 1.5)),
          const SizedBox(height: 12),
          ...rows,
        ],
      ),
    );
  }

  Widget _buildProfileRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 13, color: Color(0xFF64748b), fontWeight: FontWeight.w500)),
          Flexible(
            child: Text(
              value.isEmpty ? 'N/A' : value,
              style: const TextStyle(fontSize: 13, color: Color(0xFF0f172a), fontWeight: FontWeight.w600),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(dynamic raw) {
    if (raw == null) return 'N/A';
    try {
      return DateFormat('dd MMM yyyy').format(DateTime.parse(raw.toString()));
    } catch (_) {
      return raw.toString();
    }
  }
}
