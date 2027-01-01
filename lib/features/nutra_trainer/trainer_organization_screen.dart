import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import '../../core/constants/api_constants.dart';
import '../../core/services/api_service.dart';
import 'trainer_navigation.dart';
import 'package:nutraite/core/extensions/string_extension.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:provider/provider.dart';

const _teal = Color(BrandHex.staff);
const _tealLight = Color(BrandHex.tintLeaf);
const _dark = Color(0xFF1e2d10);
const _gray = Color(0xFF64748b);
const _bg = Color(0xFFF5F8F2);

BoxDecoration _cardDeco() => BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: const Color(BrandHex.tint4)),
      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 10, offset: const Offset(0, 3))],
    );

Widget _secHeader(String title, IconData icon) => Row(children: [
      Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: _tealLight, borderRadius: BorderRadius.circular(12)),
        child: Icon(icon, color: _teal, size: 18),
      ),
      const SizedBox(width: 12),
      Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _dark)),
    ]);

InputDecoration _inputDeco(String label) => InputDecoration(
      labelText: label,
      labelStyle: TextStyle(color: _gray.withValues(alpha: 0.8), fontSize: 13, fontWeight: FontWeight.w500),
      filled: true,
      fillColor: const Color(0xFFf8fafc),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _teal, width: 1.5)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    );

class TrainerOrganizationScreen extends StatefulWidget {
  const TrainerOrganizationScreen({Key? key}) : super(key: key);
  @override
  State<TrainerOrganizationScreen> createState() => _TrainerOrganizationScreenState();
}

class _TrainerOrganizationScreenState extends State<TrainerOrganizationScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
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
      drawer: NutraTrainerDrawer(currentRoute: 'Organization'),
      appBar: AppBar(
        title: Text('Organization'.t, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: _dark)),
        elevation: 0,
        backgroundColor: Colors.white,
        centerTitle: false,
        leading: IconButton(
          icon: const Icon(Icons.menu_rounded, color: _dark),
          onPressed: () => _scaffoldKey.currentState?.openDrawer(),
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 16),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(color: _tealLight, borderRadius: BorderRadius.circular(20)),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.visibility_rounded, size: 13, color: _teal),
                SizedBox(width: 4),
                Text('View Only', style: TextStyle(fontSize: 11, color: _teal, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          labelColor: _teal,
          unselectedLabelColor: _gray.withValues(alpha: 0.6),
          indicatorColor: _teal,
          indicatorWeight: 3,
          labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          tabs: const [
            Tab(text: 'Profile', icon: Icon(Icons.business_rounded, size: 20)),
            Tab(text: 'Branding', icon: Icon(Icons.palette_rounded, size: 20)),
            Tab(text: 'Offices', icon: Icon(Icons.location_city_rounded, size: 20)),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          _OrgProfileReadOnly(),
          _OrgBrandingReadOnly(),
          _OrgOfficesReadOnly(),
        ],
      ),
    );
  }
}

// ── Profile (read-only) ───────────────────────────────────────────────────────

class _OrgProfileReadOnly extends StatefulWidget {
  const _OrgProfileReadOnly({Key? key}) : super(key: key);
  @override
  State<_OrgProfileReadOnly> createState() => _OrgProfileReadOnlyState();
}

class _OrgProfileReadOnlyState extends State<_OrgProfileReadOnly> {
  bool _isLoading = true;
  Map<String, dynamic> _data = {};

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService.get(ApiConstants.hrSettings);
      if (res.data?['status'] == 1 && res.data['data'] != null) {
        setState(() => _data = Map<String, dynamic>.from(res.data['data']));
      }
    } catch (_) {} finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Widget _field(String label, String? value) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextFormField(
          initialValue: value ?? '',
          readOnly: true,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _dark),
          decoration: _inputDeco(label),
        ),
      );

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    if (_isLoading) return const Center(child: CircularProgressIndicator(color: _teal));
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: _cardDeco(),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _secHeader('Identity & Tax', Icons.account_balance_rounded),
            const SizedBox(height: 20),
            _field('Company Name', _data['companyName']),
            _field('Legal Entity Name', _data['legalEntityName']),
            Row(children: [
              Expanded(child: _field('CIN', _data['cin'])),
              const SizedBox(width: 14),
              Expanded(child: _field('GSTIN', _data['gst'])),
            ]),
            _field('PAN', _data['pan']),
          ]),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: _cardDeco(),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _secHeader('Contact Info', Icons.contact_mail_rounded),
            const SizedBox(height: 20),
            _field('Website', _data['website']),
            Row(children: [
              Expanded(child: _field('Email', _data['contactEmail'])),
              const SizedBox(width: 14),
              Expanded(child: _field('Phone', _data['contactPhone'])),
            ]),
          ]),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: _cardDeco(),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _secHeader('Addresses', Icons.location_on_rounded),
            const SizedBox(height: 20),
            _field('Registered Address', _data['registeredAddress']),
            _field('Corporate Address', _data['corporateAddress']),
          ]),
        ),
        const SizedBox(height: 40),
      ]),
    );
  }
}

// ── Branding (read-only) ──────────────────────────────────────────────────────

class _OrgBrandingReadOnly extends StatefulWidget {
  const _OrgBrandingReadOnly({Key? key}) : super(key: key);
  @override
  State<_OrgBrandingReadOnly> createState() => _OrgBrandingReadOnlyState();
}

class _OrgBrandingReadOnlyState extends State<_OrgBrandingReadOnly> {
  bool _isLoading = true;
  Map<String, dynamic> _data = {};

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService.get(ApiConstants.hrSettings);
      if (res.data?['status'] == 1 && res.data['data'] != null) {
        setState(() => _data = Map<String, dynamic>.from(res.data['data']));
      }
    } catch (_) {} finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Color _parseHex(String? hex) {
    if (hex == null || hex.isEmpty) return _teal;
    try {
      return Color(int.parse(hex.replaceFirst('#', '0xFF')));
    } catch (_) {
      return _teal;
    }
  }

  Widget _colorRow(String label, String key) {
    final hex = _data[key]?.toString() ?? '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: _parseHex(hex),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.grey.shade300),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: TextFormField(
            initialValue: hex,
            readOnly: true,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _dark, fontFamily: 'monospace'),
            decoration: _inputDeco(label),
          ),
        ),
      ]),
    );
  }

  /// As on the web: an uploaded letterhead is shown; without one the PDFs are
  /// content only, with blank space kept for pre-printed paper.
  Widget _letterheadPreview() {
    if ((_data['letterheadBgUrl']?.toString() ?? '').isNotEmpty) {
      return _imagePreview('Letterhead Background', 'letterheadBgUrl');
    }
    String mm(dynamic v, String fallback) {
      final n = v is num ? v : num.tryParse('${v ?? ''}');
      if (n == null) return fallback;
      return n == n.roundToDouble() ? '${n.toInt()}' : '$n';
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Letterhead', style: TextStyle(fontWeight: FontWeight.w700, color: _gray, fontSize: 13)),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFf8fafc),
            border: Border.all(color: Colors.grey.shade300),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Content only (no background)',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _dark)),
            const SizedBox(height: 4),
            const Text('Prints onto paper that already carries your letterhead.',
                style: TextStyle(fontSize: 12, color: _gray)),
            const SizedBox(height: 6),
            Text(
              'Clear space: ${mm(_data['letterheadTopMm'], '45')} mm top, '
              '${mm(_data['letterheadBottomMm'], '25')} mm bottom',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _gray),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _imagePreview(String label, String key) {
    final url = _data[key]?.toString() ?? '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w700, color: _gray, fontSize: 13)),
        const SizedBox(height: 8),
        Container(
          height: 130,
          width: double.infinity,
          decoration: BoxDecoration(
            color: const Color(0xFFf8fafc),
            border: Border.all(color: Colors.grey.shade300),
            borderRadius: BorderRadius.circular(16),
          ),
          child: url.isNotEmpty
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.network(
                    url.startsWith('http') ? url : '${ApiConstants.imageBaseUrl}$url',
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => Center(
                      child: Icon(Icons.broken_image_rounded, color: _gray.withValues(alpha: 0.4), size: 32),
                    ),
                  ),
                )
              : Center(
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.image_not_supported_rounded, color: _gray.withValues(alpha: 0.3), size: 32),
                    const SizedBox(height: 6),
                    Text('No image uploaded', style: TextStyle(fontSize: 12, color: _gray.withValues(alpha: 0.5))),
                  ]),
                ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    if (_isLoading) return const Center(child: CircularProgressIndicator(color: _teal));
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: _cardDeco(),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _secHeader('Brand Colors', Icons.color_lens_rounded),
            const SizedBox(height: 20),
            _colorRow('Primary Color', 'brandPrimaryColor'),
            _colorRow('Secondary Color', 'brandSecondaryColor'),
            TextFormField(
              initialValue: _data['fontFamily']?.toString() ?? '',
              readOnly: true,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _dark),
              decoration: _inputDeco('Font Family'),
            ),
          ]),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: _cardDeco(),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _secHeader('Brand Assets', Icons.image_rounded),
            const SizedBox(height: 20),
            _imagePreview('Company Logo', 'logoUrl'),
            _letterheadPreview(),
          ]),
        ),
        const SizedBox(height: 40),
      ]),
    );
  }
}

// ── Offices (read-only) ───────────────────────────────────────────────────────

class _OrgOfficesReadOnly extends StatefulWidget {
  const _OrgOfficesReadOnly({Key? key}) : super(key: key);
  @override
  State<_OrgOfficesReadOnly> createState() => _OrgOfficesReadOnlyState();
}

class _OrgOfficesReadOnlyState extends State<_OrgOfficesReadOnly> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _offices = [];

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService.get(ApiConstants.hrOffices);
      if (res.data != null) {
        final raw = res.data['data'] ?? res.data;
        if (raw is List) {
          setState(() => _offices = raw.map((e) => Map<String, dynamic>.from(e as Map)).toList());
        }
      }
    } catch (_) {} finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _coords(Map<String, dynamic> office) {
    final loc = office['location'];
    if (loc is Map && loc['coordinates'] is List) {
      final c = loc['coordinates'] as List;
      if (c.length >= 2) return '${(c[1] as num).toStringAsFixed(5)}, ${(c[0] as num).toStringAsFixed(5)}';
    }
    return '--';
  }

  Widget _chip(IconData icon, String label, {Color? color}) {
    final c = color ?? _gray;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.withValues(alpha: 0.18)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 12, color: c),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: c)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    if (_isLoading) return const Center(child: CircularProgressIndicator(color: _teal));
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _secHeader('Office Locations', Icons.location_city_rounded),
        const SizedBox(height: 20),
        if (_offices.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(40),
            decoration: _cardDeco(),
            child: Column(children: [
              Icon(Icons.location_off_rounded, size: 48, color: _gray.withValues(alpha: 0.35)),
              const SizedBox(height: 12),
              Text('No offices configured', style: TextStyle(color: _gray.withValues(alpha: 0.7), fontWeight: FontWeight.w600)),
            ]),
          )
        else
          ..._offices.map((office) {
            final enforce = office['enforceLocationCheck'] == true;
            final radius = office['allowedRadius'] ?? 100;
            final wh = office['workingHours'] is Map ? office['workingHours'] as Map : <dynamic, dynamic>{};
            return Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(18),
              decoration: _cardDeco(),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: _tealLight, borderRadius: BorderRadius.circular(10)),
                    child: const Icon(Icons.business_rounded, color: _teal, size: 18),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(office['name']?.toString() ?? '--',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: _dark)),
                  ),
                ]),
                if (office['address'] != null) ...[
                  const SizedBox(height: 10),
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(Icons.place_rounded, size: 14, color: _gray.withValues(alpha: 0.6)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(office['address'].toString(),
                          style: TextStyle(fontSize: 12, color: _gray.withValues(alpha: 0.9))),
                    ),
                  ]),
                ],
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 6, children: [
                  _chip(Icons.gps_fixed_rounded, _coords(office)),
                  _chip(Icons.radar_rounded, '${radius}m'),
                  _chip(
                    enforce ? Icons.lock_rounded : Icons.lock_open_rounded,
                    enforce ? 'Geofence On' : 'Geofence Off',
                    color: enforce ? _teal : _gray,
                  ),
                  if (wh['startTime'] != null && wh['endTime'] != null)
                    _chip(Icons.access_time_rounded,
                        '${wh['startTime']} – ${wh['endTime']}  (${wh['graceMinutes'] ?? 0}m grace)'),
                ]),
              ]),
            );
          }),
        const SizedBox(height: 20),
      ]),
    );
  }
}
