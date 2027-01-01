import 'package:nutraite/core/brand/brand.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../core/constants/api_constants.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/services/api_service.dart';
import '../../core/services/org_features_service.dart';
import 'admin_navigation.dart';
import 'package:nutraite/core/extensions/string_extension.dart';

// Shared styling constants
const _teal = Color(BrandHex.primary);
const _tealLight = Color(BrandHex.tint1);
const _dark = Color(BrandHex.ink);
const _gray = Color(BrandHex.inkSubtle);
const _bg = Color(0xFFF7F7F2);

BoxDecoration _cardDecoration() {
  return BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: const Color(BrandHex.tint4)),
    boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 10, offset: const Offset(0, 3))],
  );
}

Widget _sectionHeader(String title, IconData icon) {
  return Row(children: [
    Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: _tealLight, borderRadius: BorderRadius.circular(12)),
      child: Icon(icon, color: _teal, size: 18),
    ),
    const SizedBox(width: 12),
    Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _dark)),
  ]);
}

InputDecoration _inputDeco(String label, {Widget? prefixIcon}) {
  return InputDecoration(
    labelText: label,
    labelStyle: TextStyle(color: _gray.withOpacity(0.8), fontSize: 13, fontWeight: FontWeight.w500),
    filled: true,
    fillColor: const Color(0xFFf8fafc),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _teal, width: 1.5)),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    prefixIcon: prefixIcon,
  );
}

class AdminOrganizationSettingsScreen extends StatefulWidget {
  const AdminOrganizationSettingsScreen({Key? key}) : super(key: key);

  @override
  State<AdminOrganizationSettingsScreen> createState() => _AdminOrganizationSettingsScreenState();
}

class _AdminOrganizationSettingsScreenState extends State<AdminOrganizationSettingsScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: _bg,
      drawer: NutraAdminDrawer(currentRoute: 'Organization Settings'),
      appBar: AppBar(
        title: Text('Organization Settings'.t, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: Colors.white)),
        elevation: 0,
        backgroundColor: const Color(BrandHex.primary),
        foregroundColor: Colors.white,
        centerTitle: false,
        leading: IconButton(
          icon: const Icon(Icons.menu_rounded, color: Colors.white),
          onPressed: () => _scaffoldKey.currentState?.openDrawer(),
        ),
        bottom: TabBar(
          controller: _tabController,
          labelColor: Colors.white,
          unselectedLabelColor: const Color(0xFFB9D0BF),
          indicatorColor: Colors.white,
          indicatorWeight: 3,
          labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: const [
            Tab(text: 'Profile', icon: Icon(Icons.business_rounded, size: 20)),
            Tab(text: 'Branding', icon: Icon(Icons.palette_rounded, size: 20)),
            Tab(text: 'Terminology', icon: Icon(Icons.translate_rounded, size: 20)),
            Tab(text: 'Access', icon: Icon(Icons.shield_rounded, size: 20)),
            Tab(text: 'Rewards', icon: Icon(Icons.emoji_events_rounded, size: 20)),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _CompanyProfileTab(),
          _BrandingThemeTab(),
          _TerminologyTab(),
          _OrgAccessTab(),
          _RewardSettingsTab(),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------------
// 1. Company Profile Tab
// ----------------------------------------------------------------------
class _CompanyProfileTab extends StatefulWidget {
  const _CompanyProfileTab({Key? key}) : super(key: key);

  @override
  State<_CompanyProfileTab> createState() => _CompanyProfileTabState();
}

class _CompanyProfileTabState extends State<_CompanyProfileTab> {
  bool _isLoading = true;
  bool _isSaving = false;

  Map<String, dynamic> _formData = {
    'companyName': '', 'legalEntityName': '', 'cin': '', 'gst': '', 'pan': '',
    'registeredAddress': '', 'corporateAddress': '', 'contactEmail': '', 'contactPhone': '',
    'website': '', 'financialYear': 'April-March', 'timeZone': 'Asia/Kolkata', 'dateFormat': 'DD/MM/YYYY',
    'bankAccounts': []
  };

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService.get(ApiConstants.hrSettings);
      if (res.data != null && res.data['status'] == 1 && res.data['data'] != null) {
        setState(() {
          final data = res.data['data'] as Map<String, dynamic>;
          _formData = {..._formData, ...data};
        });
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error loading profile: $e')));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveData() async {
    setState(() => _isSaving = true);
    try {
      final res = await ApiService.put(ApiConstants.hrSettings, data: _formData);
      if (res.data != null && res.data['status'] == 1) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile updated successfully')));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error saving profile: $e')));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _addBankAccount() {
    setState(() {
      _formData['bankAccounts'] = List.from(_formData['bankAccounts'] ?? [])
        ..add({'bankName': '', 'accountNumber': '', 'ifscCode': '', 'branchName': '', 'upiId': ''});
    });
  }

  void _removeBankAccount(int index) {
    setState(() {
      final list = List.from(_formData['bankAccounts']);
      list.removeAt(index);
      _formData['bankAccounts'] = list;
    });
  }

  Widget _buildTextField(String label, String key, {int maxLines = 1}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        initialValue: _formData[key]?.toString() ?? '',
        maxLines: maxLines,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _dark),
        decoration: _inputDeco(label),
        onChanged: (val) => _formData[key] = val,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    if (_isLoading) return const Center(child: CircularProgressIndicator(color: _teal));
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: _cardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionHeader('Identity & Tax', Icons.account_balance_rounded),
                const SizedBox(height: 20),
                _buildTextField('Company Name', 'companyName'),
                _buildTextField('Legal Entity Name', 'legalEntityName'),
                Row(
                  children: [
                    Expanded(child: _buildTextField('CIN', 'cin')),
                    const SizedBox(width: 14),
                    Expanded(child: _buildTextField('GSTIN', 'gst')),
                  ],
                ),
                _buildTextField('PAN', 'pan'),
              ],
            ),
          ),
          const SizedBox(height: 20),

          Container(
            padding: const EdgeInsets.all(20),
            decoration: _cardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionHeader('Contact Info', Icons.contact_mail_rounded),
                const SizedBox(height: 20),
                _buildTextField('Website', 'website'),
                Row(
                  children: [
                    Expanded(child: _buildTextField('Email', 'contactEmail')),
                    const SizedBox(width: 14),
                    Expanded(child: _buildTextField('Phone', 'contactPhone')),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          Container(
            padding: const EdgeInsets.all(20),
            decoration: _cardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionHeader('Locations', Icons.location_on_rounded),
                const SizedBox(height: 20),
                _buildTextField('Registered Address', 'registeredAddress', maxLines: 2),
                _buildTextField('Corporate Address', 'corporateAddress', maxLines: 2),
              ],
            ),
          ),
          const SizedBox(height: 20),

          Container(
            padding: const EdgeInsets.all(20),
            decoration: _cardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionHeader('System Configuration', Icons.settings_applications_rounded),
                const SizedBox(height: 20),
                DropdownButtonFormField<String>(
                  value: _formData['financialYear']?.toString() ?? 'April-March',
                  decoration: _inputDeco('Financial Year'),
                  items: const [
                    DropdownMenuItem(value: 'April-March', child: Text('April-March')),
                    DropdownMenuItem(value: 'January-December', child: Text('January-December')),
                  ],
                  onChanged: (val) => setState(() => _formData['financialYear'] = val),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  value: _formData['timeZone']?.toString() ?? 'Asia/Kolkata',
                  decoration: _inputDeco('Time Zone'),
                  items: const [
                    DropdownMenuItem(value: 'Asia/Kolkata', child: Text('IST (Asia/Kolkata)')),
                    DropdownMenuItem(value: 'UTC', child: Text('UTC')),
                  ],
                  onChanged: (val) => setState(() => _formData['timeZone'] = val),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  value: _formData['dateFormat']?.toString() ?? 'DD/MM/YYYY',
                  decoration: _inputDeco('Date Format'),
                  items: const [
                    DropdownMenuItem(value: 'DD/MM/YYYY', child: Text('DD/MM/YYYY')),
                    DropdownMenuItem(value: 'MM/DD/YYYY', child: Text('MM/DD/YYYY')),
                    DropdownMenuItem(value: 'YYYY-MM-DD', child: Text('YYYY-MM-DD')),
                  ],
                  onChanged: (val) => setState(() => _formData['dateFormat'] = val),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  value: _formData['enableEmployeeTravelLogVue'] == true ? 'true' : 'false',
                  decoration: _inputDeco('Employee Travel Log View'),
                  items: const [
                    DropdownMenuItem(value: 'false', child: Text('Disabled')),
                    DropdownMenuItem(value: 'true', child: Text('Enabled')),
                  ],
                  onChanged: (val) => setState(() => _formData['enableEmployeeTravelLogVue'] = (val == 'true')),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          Container(
            padding: const EdgeInsets.all(20),
            decoration: _cardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionHeader('Bank Accounts', Icons.account_balance_wallet_rounded),
                const SizedBox(height: 20),
                ...((_formData['bankAccounts'] as List?) ?? []).asMap().entries.map((e) {
                  int i = e.key;
                  Map<String, dynamic> bank = Map<String, dynamic>.from(e.value);
                  return Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFf8fafc),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.credit_card_rounded, color: _gray, size: 18),
                                const SizedBox(width: 8),
                                Text('Account ${i + 1}', style: const TextStyle(fontWeight: FontWeight.w800, color: _dark, fontSize: 14)),
                              ],
                            ),
                            InkWell(
                              onTap: () => _removeBankAccount(i),
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(color: const Color(0xFFFFF1F2), borderRadius: BorderRadius.circular(8)),
                                child: const Icon(Icons.delete_outline_rounded, color: Color(0xFFe11d48), size: 16),
                              ),
                            )
                          ],
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          initialValue: bank['bankName'],
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                          decoration: _inputDeco('Bank Name').copyWith(contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12), fillColor: Colors.white),
                          onChanged: (val) { bank['bankName'] = val; _formData['bankAccounts'][i] = bank; },
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          initialValue: bank['accountNumber'],
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                          decoration: _inputDeco('Account Number').copyWith(contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12), fillColor: Colors.white),
                          onChanged: (val) { bank['accountNumber'] = val; _formData['bankAccounts'][i] = bank; },
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          initialValue: bank['ifscCode'],
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                          decoration: _inputDeco('IFSC Code').copyWith(contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12), fillColor: Colors.white),
                          onChanged: (val) { bank['ifscCode'] = val; _formData['bankAccounts'][i] = bank; },
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          initialValue: bank['branchName']?.toString() ?? '',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                          decoration: _inputDeco('Branch Name').copyWith(contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12), fillColor: Colors.white),
                          onChanged: (val) { bank['branchName'] = val; _formData['bankAccounts'][i] = bank; },
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          initialValue: bank['upiId']?.toString() ?? '',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                          decoration: _inputDeco('UPI ID (Optional)').copyWith(contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12), fillColor: Colors.white),
                          onChanged: (val) { bank['upiId'] = val; _formData['bankAccounts'][i] = bank; },
                        ),
                      ],
                    ),
                  );
                }).toList(),
                Center(
                  child: TextButton.icon(
                    onPressed: _addBankAccount,
                    icon: const Icon(Icons.add_circle_outline_rounded),
                    label: const Text('Add Bank Account', style: TextStyle(fontWeight: FontWeight.w700)),
                    style: TextButton.styleFrom(foregroundColor: _teal, padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12)),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 30),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: _teal,
                padding: const EdgeInsets.symmetric(vertical: 18),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                elevation: 4,
                shadowColor: _teal.withOpacity(0.4),
              ),
              icon: _isSaving ? const SizedBox.shrink() : const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
              onPressed: _isSaving ? null : _saveData,
              label: _isSaving
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                  : const Text('Save Profile Changes', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 0.5)),
            ),
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------------
// 2. Branding & Theme Tab
// ----------------------------------------------------------------------
class _BrandingThemeTab extends StatefulWidget {
  const _BrandingThemeTab({Key? key}) : super(key: key);

  @override
  State<_BrandingThemeTab> createState() => _BrandingThemeTabState();
}

class _BrandingThemeTabState extends State<_BrandingThemeTab> {
  bool _isLoading = true;
  bool _isSaving = false;
  final ImagePicker _picker = ImagePicker();
  late TextEditingController _primaryCtrl;
  late TextEditingController _secondaryCtrl;

  Map<String, dynamic> _formData = {
    'logoUrl': '',
    'letterheadBgUrl': '',
    'brandPrimaryColor': '#000000',
    'brandSecondaryColor': '#ffffff',
    'fontFamily': 'Roboto',
    'footerText': '',
    // Clear space kept blank when no letterhead image is uploaded, so PDFs
    // print onto paper that already carries the clinic's letterhead.
    'letterheadTopMm': 45,
    'letterheadBottomMm': 25,
  };

  // The web's Branding offers these five.
  static const List<String> _fonts = ['Roboto', 'Open Sans', 'Lato', 'Montserrat', 'Inter'];

  late TextEditingController _topMmCtrl;
  late TextEditingController _bottomMmCtrl;

  @override
  void initState() {
    super.initState();
    _primaryCtrl = TextEditingController(text: '#000000');
    _secondaryCtrl = TextEditingController(text: '#ffffff');
    _topMmCtrl = TextEditingController(text: '45');
    _bottomMmCtrl = TextEditingController(text: '25');
    _fetchData();
  }

  @override
  void dispose() {
    _primaryCtrl.dispose();
    _secondaryCtrl.dispose();
    _topMmCtrl.dispose();
    _bottomMmCtrl.dispose();
    super.dispose();
  }

  static String _mmText(dynamic v, String fallback) {
    if (v == null) return fallback;
    final n = v is num ? v : num.tryParse(v.toString());
    if (n == null) return fallback;
    return n == n.roundToDouble() ? n.toInt().toString() : n.toString();
  }

  /// The top or bottom space typed in, or null when it is not 0 to 120.
  static num? _parseMm(String text) {
    final n = num.tryParse(text.trim());
    if (n == null || n < 0 || n > 120) return null;
    return n;
  }

  Future<void> _fetchData() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService.get(ApiConstants.hrSettings);
      if (res.data != null && res.data['status'] == 1 && res.data['data'] != null) {
        setState(() {
          final data = res.data['data'] as Map<String, dynamic>;
          _formData = {..._formData, ...data};
          _primaryCtrl.text = _formData['brandPrimaryColor']?.toString() ?? '#000000';
          _secondaryCtrl.text = _formData['brandSecondaryColor']?.toString() ?? '#ffffff';
          _topMmCtrl.text = _mmText(_formData['letterheadTopMm'], '45');
          _bottomMmCtrl.text = _mmText(_formData['letterheadBottomMm'], '25');
        });
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), behavior: SnackBarBehavior.floating));
  }

  Future<void> _saveData() async {
    final top = _parseMm(_topMmCtrl.text);
    final bottom = _parseMm(_bottomMmCtrl.text);
    if (top == null || bottom == null) {
      _toast('Space at top and bottom must be between 0 and 120 mm');
      return;
    }
    _formData['brandPrimaryColor'] = _primaryCtrl.text;
    _formData['brandSecondaryColor'] = _secondaryCtrl.text;
    _formData['letterheadTopMm'] = top;
    _formData['letterheadBottomMm'] = bottom;
    setState(() => _isSaving = true);
    try {
      final res = await ApiService.put(ApiConstants.hrSettings, data: _formData);
      if (res.data is Map && res.data['status'] == 1) {
        _toast('Branding Updated Successfully');
      } else {
        _toast((res.data is Map ? res.data['message']?.toString() : null) ?? 'Failed to update branding');
      }
    } on DioException catch (e) {
      final body = e.response?.data;
      _toast((body is Map ? body['message']?.toString() : null) ?? 'Failed to update branding');
    } catch (e) {
      _toast('Failed to update branding');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Color _parseHex(String hex) {
    try {
      final h = hex.replaceAll('#', '').trim();
      if (h.length == 6) return Color(int.parse('FF$h', radix: 16));
      if (h.length == 8) return Color(int.parse(h, radix: 16));
    } catch (_) {}
    return Colors.black;
  }

  Future<void> _pickColor(String label, TextEditingController ctrl, String key) async {
    final presets = [
      '#ef4444', '#f97316', '#f59e0b', '#eab308', '#84cc16',
      '#22c55e', '#10b981', '#14b8a6', '#06b6d4', '#3b82f6',
      '#6366f1', '#8b5cf6', '#a855f7', '#ec4899', '#f43f5e',
      '#0d9488', '#1e293b', '#475569', '#94a3b8', '#ffffff',
    ];
    final colorNotifier = ValueNotifier<String>(ctrl.text);
    final hexInputCtrl = TextEditingController(text: ctrl.text);

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 16),
            Text('Pick $label', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: _dark)),
            const SizedBox(height: 16),
            // Live preview bar
            ValueListenableBuilder<String>(
              valueListenable: colorNotifier,
              builder: (_, hex, __) => Container(
                height: 48,
                decoration: BoxDecoration(
                  color: _parseHex(hex),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Center(
                  child: Text(hex, style: TextStyle(
                    color: _parseHex(hex).computeLuminance() > 0.5 ? Colors.black : Colors.white,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'monospace',
                    fontSize: 15,
                  )),
                ),
              ),
            ),
            const SizedBox(height: 16),
            // Preset grid
            GridView.count(
              crossAxisCount: 5,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              children: presets.map((hex) => GestureDetector(
                onTap: () {
                  colorNotifier.value = hex;
                  hexInputCtrl.text = hex;
                },
                child: ValueListenableBuilder<String>(
                  valueListenable: colorNotifier,
                  builder: (_, selected, __) => Container(
                    decoration: BoxDecoration(
                      color: _parseHex(hex),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected == hex ? _teal : Colors.grey.shade300,
                        width: selected == hex ? 3 : 1,
                      ),
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.1), blurRadius: 4)],
                    ),
                    child: selected == hex ? const Icon(Icons.check, color: Colors.white, size: 16) : null,
                  ),
                ),
              )).toList(),
            ),
            const SizedBox(height: 16),
            // Custom hex input
            TextField(
              controller: hexInputCtrl,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, fontFamily: 'monospace', color: _dark),
              decoration: _inputDeco('Custom Hex Code', prefixIcon: const Icon(Icons.tag_rounded, color: _gray, size: 20)),
              onChanged: (val) {
                if (val.startsWith('#') && (val.length == 7 || val.length == 9)) {
                  colorNotifier.value = val;
                }
              },
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _teal,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                icon: const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
                label: const Text('Use This Color', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white)),
                onPressed: () {
                  ctrl.text = colorNotifier.value;
                  setState(() => _formData[key] = colorNotifier.value);
                  Navigator.pop(context);
                },
              ),
            ),
          ],
        ),
      ),
    );
    hexInputCtrl.dispose();
  }

  Future<void> _uploadImage(String fieldKey) async {
    final XFile? image = await _picker.pickImage(source: ImageSource.gallery);
    if (image == null) return;

    setState(() => _isSaving = true);
    try {
      FormData formData = FormData.fromMap({
        "file": await MultipartFile.fromFile(image.path, filename: image.name),
      });
      final res = await ApiService.postFormData(ApiConstants.hrSettingsUpload, formData: formData);
      if (res.data is Map && res.data['status'] == 1) {
        setState(() => _formData[fieldKey] = res.data['url']);
        _toast(fieldKey == 'logoUrl'
            ? 'Logo Uploaded. Save to apply.'
            : 'Background Uploaded. Save to apply.');
      } else {
        _toast('Upload failed');
      }
    } catch (e) {
      _toast('Upload failed');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Widget _buildColorField(String label, TextEditingController ctrl, String key) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: GestureDetector(
        onTap: () => _pickColor(label, ctrl, key),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: const Color(0xFFf8fafc),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: ctrl,
                builder: (_, val, __) => Container(
                  width: 32, height: 32,
                  decoration: BoxDecoration(
                    color: _parseHex(val.text),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.grey.shade300, width: 1.5),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: _gray)),
                    const SizedBox(height: 2),
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: ctrl,
                      builder: (_, val, __) => Text(
                        val.text.isEmpty ? 'Tap to pick' : val.text,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _dark, fontFamily: 'monospace'),
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.color_lens_rounded, color: _teal, size: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImageUploader(String label, String key) {
    final url = _formData[key]?.toString() ?? '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w700, color: _gray, fontSize: 13)),
          const SizedBox(height: 8),
          Container(
            height: 140,
            width: double.infinity,
            decoration: BoxDecoration(
              color: const Color(0xFFf8fafc),
              border: Border.all(color: Colors.grey.shade300),
              borderRadius: BorderRadius.circular(16),
            ),
            child: url.isNotEmpty
                ? Stack(
                    children: [
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Image.network(
                            url.startsWith('http') ? url : '${ApiConstants.imageBaseUrl}$url', 
                            fit: BoxFit.contain,
                            errorBuilder: (context, error, stackTrace) {
                              return const Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.broken_image_rounded, color: Colors.grey, size: 32),
                                  SizedBox(height: 8),
                                  Text('Failed to load image', style: TextStyle(color: Colors.grey, fontSize: 12)),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                      Positioned(
                        right: 8, top: 8,
                        child: InkWell(
                          onTap: () => _uploadImage(key),
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 4)]),
                            child: const Icon(Icons.edit_rounded, color: _teal, size: 16),
                          ),
                        ),
                      )
                    ],
                  )
                : Center(
                    child: TextButton.icon(
                      onPressed: () => _uploadImage(key),
                      icon: const Icon(Icons.cloud_upload_rounded),
                      label: const Text('Upload Image', style: TextStyle(fontWeight: FontWeight.w700)),
                      style: TextButton.styleFrom(foregroundColor: _teal, backgroundColor: _tealLight, padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _note(String bold, String rest) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: Colors.grey.shade300),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text.rich(
          TextSpan(children: [
            TextSpan(text: '$bold ', style: const TextStyle(fontWeight: FontWeight.w800, color: _dark)),
            TextSpan(text: rest),
          ]),
          style: const TextStyle(fontSize: 12, height: 1.4, color: _gray),
        ),
      );

  /// The web's letterhead box: an uploaded image is printed behind every PDF
  /// page; without one the PDF is content only, inset by the space below.
  Widget _buildLetterheadSection() {
    final hasImage = (_formData['letterheadBgUrl']?.toString() ?? '').isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasImage)
            _buildImageUploader('Letterhead Background (Image)', 'letterheadBgUrl')
          else ...[
            const Text('Letterhead Background (Image)',
                style: TextStyle(fontWeight: FontWeight.w700, color: _gray, fontSize: 13)),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _isSaving ? null : () => _uploadImage('letterheadBgUrl'),
                icon: const Icon(Icons.cloud_upload_rounded),
                label: const Text('Upload Letterhead Image', style: TextStyle(fontWeight: FontWeight.w700)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _teal,
                  backgroundColor: _tealLight,
                  side: BorderSide(color: Colors.grey.shade300),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (hasImage) ...[
            Transform.translate(
              offset: const Offset(0, -12),
              child: Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  key: const ValueKey('remove-letterhead'),
                  onPressed: _isSaving
                      ? null
                      : () {
                          setState(() => _formData['letterheadBgUrl'] = '');
                          _toast('Letterhead removed. Save to apply.');
                        },
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text('Remove', style: TextStyle(fontWeight: FontWeight.w700)),
                  style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
                ),
              ),
            ),
            _note(
              'Letterhead will be printed onto the PDF.',
              'Use a full A4 image: it is drawn behind the content on every page. '
                  'Remove it to print content only, for stationery that is already letterheaded.',
            ),
          ] else ...[
            _note(
              'No letterhead uploaded: content only.',
              'The page stays blank so it can be printed onto paper that already carries your '
                  'letterhead. Set how much space to leave clear for your printed header and footer.',
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    key: const ValueKey('letterhead-top-mm'),
                    controller: _topMmCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _dark),
                    decoration: _inputDeco('Space at top (mm)'),
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    validator: (v) => _parseMm(v ?? '') == null ? '0 to 120' : null,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    key: const ValueKey('letterhead-bottom-mm'),
                    controller: _bottomMmCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _dark),
                    decoration: _inputDeco('Space at bottom (mm)'),
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    validator: (v) => _parseMm(v ?? '') == null ? '0 to 120' : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Measure your printed header and footer with a ruler. A4 is 297 mm tall.',
              style: TextStyle(fontSize: 11.5, color: _gray),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    if (_isLoading) return const Center(child: CircularProgressIndicator(color: _teal));
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: _cardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionHeader('Visual Identity', Icons.color_lens_rounded),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(child: _buildColorField('Primary Color', _primaryCtrl, 'brandPrimaryColor')),
                    const SizedBox(width: 14),
                    Expanded(child: _buildColorField('Secondary Color', _secondaryCtrl, 'brandSecondaryColor')),
                  ],
                ),
                Builder(builder: (context) {
                  final current = (_formData['fontFamily']?.toString() ?? '').trim();
                  final fonts = [..._fonts, if (current.isNotEmpty && !_fonts.contains(current)) current];
                  return DropdownButtonFormField<String>(
                    initialValue: current.isEmpty ? 'Roboto' : current,
                    isExpanded: true,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _dark),
                    decoration: _inputDeco('Font Family', prefixIcon: const Icon(Icons.text_fields_rounded, color: _gray, size: 20)),
                    items: [for (final f in fonts) DropdownMenuItem(value: f, child: Text(f))],
                    onChanged: (val) => setState(() => _formData['fontFamily'] = val ?? 'Roboto'),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 20),

          Container(
            padding: const EdgeInsets.all(20),
            decoration: _cardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionHeader('Brand Assets', Icons.image_rounded),
                const SizedBox(height: 20),
                _buildImageUploader('Company Logo', 'logoUrl'),
                _buildLetterheadSection(),
              ],
            ),
          ),
          const SizedBox(height: 20),

          Container(
            padding: const EdgeInsets.all(20),
            decoration: _cardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionHeader('PDF Settings', Icons.picture_as_pdf_rounded),
                const SizedBox(height: 20),
                TextFormField(
                  initialValue: _formData['footerText']?.toString() ?? '',
                  maxLines: 3,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: _dark),
                  decoration: _inputDeco('PDF Footer Text').copyWith(
                    hintText: 'e.g. 123 Business Rd, City, Country',
                    helperText: 'Printed at the bottom of PDFs that use the letterhead image.',
                    helperMaxLines: 2,
                  ),
                  onChanged: (val) => _formData['footerText'] = val,
                ),
              ],
            ),
          ),

          const SizedBox(height: 30),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: _teal,
                padding: const EdgeInsets.symmetric(vertical: 18),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                elevation: 4,
                shadowColor: _teal.withOpacity(0.4),
              ),
              icon: _isSaving ? const SizedBox.shrink() : const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
              onPressed: _isSaving ? null : _saveData,
              label: _isSaving
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                  : const Text('Save Branding Changes', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 0.5)),
            ),
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------------
// 3. Reward Settings Tab
// ----------------------------------------------------------------------
class _RewardSettingsTab extends StatefulWidget {
  const _RewardSettingsTab({Key? key}) : super(key: key);

  @override
  State<_RewardSettingsTab> createState() => _RewardSettingsTabState();
}

class _RewardSettingsTabState extends State<_RewardSettingsTab> {
  bool _isLoading = true;
  bool _isSaving = false;

  Map<String, dynamic> _config = {
    'pointsPerWorkout': 50,
    'pointsPerMeal': 30,
    'streakTarget': 30,
    'minStreakForLeaderboard': 1
  };

  @override
  void initState() {
    super.initState();
    _fetchConfig();
  }

  Future<void> _fetchConfig() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService.get(ApiConstants.nutraAdminGamificationConfig);
      if (res.data != null) {
        setState(() {
          _config = {..._config, ...res.data};
        });
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error loading rewards: $e')));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveConfig() async {
    setState(() => _isSaving = true);
    try {
      final res = await ApiService.patch(ApiConstants.nutraAdminGamificationConfig, data: _config);
      if (res.statusCode == 200) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Reward settings updated!')));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error updating: $e')));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Widget _buildNumberField(String label, String key, String subtitle, String suffixText) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _dark)),
          const SizedBox(height: 8),
          TextFormField(
            initialValue: _config[key]?.toString() ?? '0',
            keyboardType: TextInputType.number,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _dark),
            decoration: _inputDeco('').copyWith(
              labelText: null,
              suffixText: suffixText,
              suffixStyle: TextStyle(color: _gray.withOpacity(0.8), fontWeight: FontWeight.w700, fontSize: 13),
            ),
            onChanged: (val) {
              _config[key] = int.tryParse(val) ?? 0;
            },
          ),
          const SizedBox(height: 6),
          Text(subtitle, style: TextStyle(fontSize: 11, color: _gray.withOpacity(0.8), fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    if (_isLoading) return const Center(child: CircularProgressIndicator(color: _teal));
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: _cardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionHeader('Points & XP System', Icons.star_rounded),
                const SizedBox(height: 24),
                _buildNumberField('Points per Workout Log', 'pointsPerWorkout', 'XP awarded for daily workout check-ins.', 'XP'),
                _buildNumberField('Points per Meal Log', 'pointsPerMeal', 'XP awarded for logging daily nutrition.', 'XP'),
              ],
            ),
          ),
          const SizedBox(height: 20),

          Container(
            padding: const EdgeInsets.all(20),
            decoration: _cardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionHeader('Streak & Social', Icons.local_fire_department_rounded),
                const SizedBox(height: 24),
                _buildNumberField('Global Streak Target', 'streakTarget', 'Target for the main progress ring.', 'Days'),
                _buildNumberField('Min Streak for Leaderboard', 'minStreakForLeaderboard', 'Minimum streak required to appear in community rankings.', 'Days'),
              ],
            ),
          ),
          const SizedBox(height: 20),

          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFFEF3C7)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: const BoxDecoration(color: Color(0xFFFEF3C7), shape: BoxShape.circle),
                  child: const Icon(Icons.generating_tokens_rounded, color: Color(0xFFd97706), size: 24),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Coin Economy', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF92400e), fontSize: 14)),
                      SizedBox(height: 4),
                      Text('The coin system is currently automated. Members earn 50 coins for every level up.'.t,
                        style: TextStyle(fontSize: 12, color: const Color(0xFF92400e).withOpacity(0.8), height: 1.4, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          
          const SizedBox(height: 30),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: _teal,
                padding: const EdgeInsets.symmetric(vertical: 18),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                elevation: 4,
                shadowColor: _teal.withOpacity(0.4),
              ),
              icon: _isSaving ? const SizedBox.shrink() : const Icon(Icons.save_rounded, color: Colors.white, size: 20),
              onPressed: _isSaving ? null : _saveConfig,
              label: _isSaving
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                  : const Text('Save Reward Settings', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 0.5)),
            ),
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------------
// 4. Terminology Tab
// ----------------------------------------------------------------------
class _TerminologyTab extends StatefulWidget {
  _TerminologyTab({Key? key}) : super(key: key);
  @override
  State<_TerminologyTab> createState() => _TerminologyTabState();
}

class _TerminologyTabState extends State<_TerminologyTab> {
  bool _isLoading = true;
  bool _isSaving = false;
  final _controllers = <String, TextEditingController>{};

  static final _standardTerms = [
    {'key': 'products', 'label': 'Products'.t},
    {'key': 'product', 'label': 'Product'.t},
    {'key': 'dealers', 'label': 'Dealers'.t},
    {'key': 'dealer', 'label': 'Dealer'.t},
    {'key': 'suppliers', 'label': 'Suppliers'.t},
    {'key': 'supplier', 'label': 'Supplier'.t},
    {'key': 'employees', 'label': 'Employees'.t},
    {'key': 'employee', 'label': 'Employee'.t},
    {'key': 'members', 'label': 'Members'.t},
    {'key': 'member', 'label': 'Member'.t},
    {'key': 'attendance', 'label': 'Attendance'.t},
    {'key': 'salary', 'label': 'Salary'.t},
    {'key': 'nav_dashboard', 'label': 'Dashboard'.t},
    {'key': 'organization', 'label': 'Organization'.t},
    {'key': 'department', 'label': 'Department'.t},
    {'key': 'branch', 'label': 'Branch'.t},
    {'key': 'logistics', 'label': 'Logistics'.t},
    {'key': 'warehouse', 'label': 'Warehouse'.t},
    {'key': 'driver', 'label': 'Driver'.t},
    {'key': 'transporter', 'label': 'Transporter'.t},
  ];

  @override
  void initState() {
    super.initState();
    for (final term in _standardTerms) {
      _controllers[term['key']!] = TextEditingController();
    }
    _fetchData();
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _fetchData() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService.get(ApiConstants.hrSettings);
      if (res.data != null && res.data['status'] == 1 && res.data['data'] != null) {
        final terminology = Map<String, dynamic>.from(res.data['data']['terminology'] ?? {});
        setState(() {
          for (final term in _standardTerms) {
            final key = term['key']!;
            final label = term['label']!;
            final val = terminology[key] ?? terminology[label] ?? terminology[label.toLowerCase()] ?? '';
            _controllers[key]!.text = val.toString();
          }
        });
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error loading terminology: $e')));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveData() async {
    final updated = <String, dynamic>{};
    for (final term in _standardTerms) {
      final key = term['key']!;
      final val = _controllers[key]!.text.trim();
      if (val.isNotEmpty) updated[key] = val;
    }
    setState(() => _isSaving = true);
    try {
      final res = await ApiService.put(ApiConstants.hrSettings, data: {'terminology': updated});
      if (res.data != null && res.data['status'] == 1) {
        // Mirror web's updateUser({ terminology }): update cache + notify all listeners
        if (mounted) context.read<AuthProvider>().updateTerminology(Map<String, String>.from(updated));
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Terminology updated! Navigation labels refreshed.')));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    if (_isLoading) return const Center(child: CircularProgressIndicator(color: _teal));
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: _cardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionHeader('System Terminology', Icons.translate_rounded),
                SizedBox(height: 6),
                Text('Customize how standard terms appear across your organization.'.t,
                  style: TextStyle(fontSize: 12, color: _gray.withOpacity(0.8)),
                ),
                const SizedBox(height: 20),
                ..._standardTerms.map((term) {
                  final key = term['key']!;
                  final label = term['label']!;
                  final ctrl = _controllers[key]!;
                  return StatefulBuilder(
                    builder: (_, setInner) => Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(label.toUpperCase(),
                                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: _gray, letterSpacing: 0.8)),
                              if (ctrl.text.trim().isNotEmpty)
                                InkWell(
                                  onTap: () => setInner(() => ctrl.clear()),
                                  borderRadius: BorderRadius.circular(6),
                                  child: Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(color: const Color(0xFFFFF1F2), borderRadius: BorderRadius.circular(6)),
                                    child: const Icon(Icons.refresh_rounded, color: Color(0xFFe11d48), size: 14),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: ctrl,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _dark),
                            decoration: _inputDeco(label),
                            onChanged: (_) => setInner(() {}),
                          ),
                          if (ctrl.text.trim().isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text('Will display as: ${ctrl.text.trim()}',
                                style: const TextStyle(fontSize: 11, color: _teal, fontWeight: FontWeight.w600)),
                          ],
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFFEF3C7)),
            ),
            child: Row(
              children: [
                const Icon(Icons.info_outline_rounded, color: Color(0xFFd97706), size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Changes apply after saving. All users may need to refresh to see updated labels.',
                    style: TextStyle(fontSize: 12, color: const Color(0xFF92400e).withOpacity(0.9), height: 1.4),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 30),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: _teal,
                padding: const EdgeInsets.symmetric(vertical: 18),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                elevation: 4,
                shadowColor: _teal.withOpacity(0.4),
              ),
              icon: _isSaving ? const SizedBox.shrink() : const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
              onPressed: _isSaving ? null : _saveData,
              label: _isSaving
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                  : const Text('Save Terminology', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 0.5)),
            ),
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------------
// 5. Organization Access Tab
// ----------------------------------------------------------------------
class _OrgAccessTab extends StatefulWidget {
  const _OrgAccessTab({Key? key}) : super(key: key);
  @override
  State<_OrgAccessTab> createState() => _OrgAccessTabState();
}


class _OrgAccessTabState extends State<_OrgAccessTab> {
  bool _isLoading = true;
  bool _isSaving = false;

  static final List<Map<String, Object>> _featureItems = [
    {
      'key': 'bloodTestTracking',
      'label': 'Blood Test Tracking',
      'subtitle': 'Enable members to log and track blood test results'.t,
      'icon': Icons.science_rounded,
      'color': Color(0xFFf43f5e),
      'bgColor': Color(0xFFfff1f2),
    },
    {
      'key': 'defaultMealPlans',
      'label': 'Default Meal Plans',
      'subtitle': 'Allow trainers to assign default meal plan templates',
      'icon': Icons.restaurant_rounded,
      'color': Color(0xFFf97316),
      'bgColor': Color(0xFFfff7ed),
    },
    {
      'key': 'defaultWorkoutPlans',
      'label': 'Default Workout Plans',
      'subtitle': 'Allow trainers to assign default workout plan templates',
      'icon': Icons.fitness_center_rounded,
      'color': Color(0xFF3b82f6),
      'bgColor': Color(0xFFeff6ff),
    },
    {
      'key': 'exerciseLibrary',
      'label': 'Exercise Library',
      'subtitle': 'Enable access to the shared exercise library',
      'icon': Icons.menu_book_rounded,
      'color': Color(BrandHex.staff),
      'bgColor': Color(BrandHex.staffTint),
    },
  ];

  Map<String, bool> _features = {
    'bloodTestTracking': false,
    'defaultMealPlans': true,
    'defaultWorkoutPlans': true,
    'exerciseLibrary': true,
  };
  String _exerciseLibraryAccessMode = 'all';
  List<String> _exerciseLibraryMemberIds = [];
  List<dynamic> _allMembers = [];
  String _mealPlanMetricsDisplay = 'both';
  Map<String, dynamic> _selfService = {
    'enabled': false,
    'enquiryViewOrgPlans': false,
    'enquiryCreatePlans': false,
    'memberCreatePlans': false,
    'billingEnabled': false,
    'freeDays': 30,
    'packages': <dynamic>[],
  };
  Map<String, dynamic> _extraNutraFeatures = {};

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData() async {
    setState(() => _isLoading = true);
    try {
      dynamic membersRes;
      try {
        membersRes = await ApiService.get(ApiConstants.nutraAdminMembers);
      } catch (_) {
        membersRes = null;
      }
      final res = await ApiService.get(ApiConstants.hrSettings);
      if (membersRes?.data != null) {
        final rawMembers = membersRes.data['data'] ?? membersRes.data;
        if (rawMembers is List) {
          _allMembers = List<dynamic>.from(rawMembers);
        }
      }
      if (res.data != null && res.data['status'] == 1 && res.data['data'] != null) {
        final data = res.data['data'] as Map<String, dynamic>;
        final nutraFeatures = data['nutraFeatures'];
        if (nutraFeatures is Map) {
          setState(() {
            _extraNutraFeatures = Map<String, dynamic>.from(nutraFeatures);
            for (final key in _features.keys) {
              if (nutraFeatures.containsKey(key)) {
                _features[key] = nutraFeatures[key] == true || nutraFeatures[key] == 1;
              }
            }
            _exerciseLibraryAccessMode =
                (nutraFeatures['exerciseLibraryAccessMode'] ?? 'all').toString() == 'specific'
                    ? 'specific'
                    : 'all';
            final rawIds = nutraFeatures['exerciseLibraryMemberIds'];
            _exerciseLibraryMemberIds = rawIds is List
                ? rawIds
                    .map((id) => id is Map ? (id['_id'] ?? id['id'] ?? '').toString() : id.toString())
                    .where((s) => s.trim().isNotEmpty)
                    .toList()
                : <String>[];
            _mealPlanMetricsDisplay = OrgFeaturesService.normalizeMetricsDisplay(
              nutraFeatures['mealPlanMetricsDisplay'],
            );
            if (nutraFeatures['selfService'] is Map) {
              _selfService = {
                ..._selfService,
                ...Map<String, dynamic>.from(nutraFeatures['selfService'] as Map),
              };
            }
          });
        }
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveData() async {
    setState(() => _isSaving = true);
    try {
      final payloadFeatures = <String, dynamic>{
        ..._extraNutraFeatures,
        ..._features,
        'exerciseLibraryAccessMode': _exerciseLibraryAccessMode,
        'exerciseLibraryMemberIds': _exerciseLibraryMemberIds,
        'mealPlanMetricsDisplay': _mealPlanMetricsDisplay,
        'selfService': _selfService,
      };
      final res = await ApiService.put(
        ApiConstants.hrSettings,
        data: {'nutraFeatures': payloadFeatures},
      );
      if (res.data != null && res.data['status'] == 1) {
        OrgFeaturesService.clearCache();
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Access settings saved')));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _openSpecificMembersPicker() async {
    final selected = Set<String>.from(_exerciseLibraryMemberIds);
    String search = '';
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final filtered = _allMembers.where((m) {
            if (search.trim().isEmpty) return true;
            final q = search.trim().toLowerCase();
            final name = (m['name'] ?? m['fullName'] ?? m['user']?['name'] ?? '').toString().toLowerCase();
            final email = (m['email'] ?? m['user']?['email'] ?? '').toString().toLowerCase();
            return name.contains(q) || email.contains(q);
          }).toList();
          return AlertDialog(
            title: const Text('Exercise Library Member Access'),
            content: SizedBox(
              width: double.maxFinite,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search members...',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                    onChanged: (v) => setDlgState(() => search = v),
                  ),
                  const SizedBox(height: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 280),
                    child: filtered.isEmpty
                        ? const Center(child: Text('No members found.'))
                        : ListView.builder(
                            shrinkWrap: true,
                            itemCount: filtered.length,
                            itemBuilder: (_, idx) {
                              final m = filtered[idx];
                              final id = (m['_id'] ?? m['id'] ?? '').toString();
                              final name = (m['name'] ?? m['fullName'] ?? m['user']?['name'] ?? 'Member').toString();
                              final checked = selected.contains(id);
                              return CheckboxListTile(
                                value: checked,
                                activeColor: _teal,
                                title: Text(name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                                onChanged: (val) {
                                  setDlgState(() {
                                    if (val == true) {
                                      selected.add(id);
                                    } else {
                                      selected.remove(id);
                                    }
                                  });
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white),
                onPressed: () {
                  setState(() => _exerciseLibraryMemberIds = selected.toList());
                  Navigator.pop(dialogCtx);
                },
                child: Text('Done (${selected.length})'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _toggleBtn(String label, bool isActive, bool value, String key) {
    final activeColor = value ? const Color(0xFF16a34a) : const Color(0xFFdc2626);
    final activeBg = value ? const Color(0xFFf0fdf4) : const Color(0xFFfff1f2);
    final activeBorder = value ? const Color(0xFF86efac) : const Color(0xFFfecaca);
    final isThis = isActive == value;
    return GestureDetector(
      onTap: () => setState(() => _features[key] = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          color: isThis ? activeBg : const Color(0xFFf8fafc),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isThis ? activeBorder : const Color(0xFFe2e8f0),
            width: isThis ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              value ? Icons.check_circle_rounded : Icons.cancel_rounded,
              size: 16,
              color: isThis ? activeColor : const Color(0xFF94a3b8),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isThis ? FontWeight.w700 : FontWeight.w500,
                color: isThis ? activeColor : const Color(0xFF94a3b8),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    if (_isLoading) return const Center(child: CircularProgressIndicator(color: _teal));
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: _cardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionHeader('Feature Access', Icons.shield_rounded),
                SizedBox(height: 8),
                Text('Control which features are enabled for your organization'.t,
                  style: TextStyle(fontSize: 13, color: _gray),
                ),
                const SizedBox(height: 20),
                ..._featureItems.map((item) {
                  final key = item['key'] as String;
                  final isEnabled = _features[key] ?? false;
                  final color = item['color'] as Color;
                  final bgColor = item['bgColor'] as Color;
                  final icon = item['icon'] as IconData;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isEnabled ? color.withValues(alpha: 0.25) : const Color(0xFFe2e8f0),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.03),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        )
                      ],
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(color: bgColor, borderRadius: BorderRadius.circular(12)),
                          child: Icon(icon, color: color, size: 22),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(item['label'] as String,
                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: _dark)),
                              const SizedBox(height: 4),
                              Text(item['subtitle'] as String,
                                  style: const TextStyle(fontSize: 12, color: _gray)),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(child: _toggleBtn('Enabled', isEnabled, true, key)),
                                  const SizedBox(width: 8),
                                  Expanded(child: _toggleBtn('Disabled', isEnabled, false, key)),
                                ],
                              ),
                              if (key == 'exerciseLibrary' && isEnabled) ...[
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    ChoiceChip(
                                      label: const Text('All Members', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                      selected: _exerciseLibraryAccessMode == 'all',
                                      selectedColor: _tealLight,
                                      onSelected: (_) => setState(() => _exerciseLibraryAccessMode = 'all'),
                                    ),
                                    ChoiceChip(
                                      label: const Text('Specific Members', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                      selected: _exerciseLibraryAccessMode == 'specific',
                                      selectedColor: _tealLight,
                                      onSelected: (_) => setState(() => _exerciseLibraryAccessMode = 'specific'),
                                    ),
                                    if (_exerciseLibraryAccessMode == 'specific')
                                      ActionChip(
                                        label: Text(
                                          'Select Members (${_exerciseLibraryMemberIds.length})',
                                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: _teal),
                                        ),
                                        onPressed: _openSpecificMembersPicker,
                                      ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }),
                const SizedBox(height: 6),
                const Text(
                  'Meal Plan Target Metrics',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: _dark),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final m in const [
                      {'id': 'both', 'label': 'Both Metrics'},
                      {'id': 'calories_only', 'label': 'Calories Only'},
                      {'id': 'protein_only', 'label': 'Protein Only'},
                    ])
                      ChoiceChip(
                        label: Text(m['label']!, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                        selected: _mealPlanMetricsDisplay == m['id'],
                        selectedColor: _tealLight,
                        onSelected: (_) => setState(() => _mealPlanMetricsDisplay = m['id']!),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: _teal,
                  title: const Text('Self-Service Meal Plans', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _dark)),
                  subtitle: const Text('Allow members to browse organization templates and build their own plan', style: TextStyle(fontSize: 12, color: _gray)),
                  value: _selfService['enabled'] == true,
                  onChanged: (v) => setState(() => _selfService = {..._selfService, 'enabled': v}),
                ),
                if (_selfService['enabled'] == true)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeThumbColor: _teal,
                    title: const Text('Allow Members to Create Custom Plans', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _dark)),
                    value: _selfService['memberCreatePlans'] == true,
                    onChanged: (v) => setState(() => _selfService = {..._selfService, 'memberCreatePlans': v}),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 30),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: _teal,
                padding: const EdgeInsets.symmetric(vertical: 18),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                elevation: 4,
                shadowColor: _teal.withValues(alpha: 0.4),
              ),
              icon: _isSaving ? const SizedBox.shrink() : const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
              onPressed: _isSaving ? null : _saveData,
              label: _isSaving
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                  : const Text('Save Access Settings', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 0.5)),
            ),
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }
}
