import 'package:nutraite/core/brand/brand.dart';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/constants/api_constants.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/services/api_service.dart';
import 'admin_navigation.dart';

/// Admin About Us / Organization Public Profile Editor (`/nutraadmin/org-profile`).
class AdminAboutUsScreen extends StatefulWidget {
  final Future<Map<String, dynamic>?> Function()? loadProfile;
  final Future<bool> Function(Map<String, dynamic> draft)? saveProfile;
  final Future<bool> Function()? publishProfile;
  final Future<Map<String, dynamic>?> Function()? syncOrgSettings;
  final Future<Map<String, dynamic>?> Function()? pickAndUploadLogo;

  const AdminAboutUsScreen({
    super.key,
    this.loadProfile,
    this.saveProfile,
    this.publishProfile,
    this.syncOrgSettings,
    this.pickAndUploadLogo,
  });

  @override
  State<AdminAboutUsScreen> createState() => _AdminAboutUsScreenState();
}

class _AdminAboutUsScreenState extends State<AdminAboutUsScreen> {
  static const Color _forestGreen = Color(BrandHex.primary);
  static const Color _warmOffWhite = Color(0xFFF7F7F2);
  static const Color _sageBorder = Color(BrandHex.tint6);
  static const Color _sageSurface = Color(BrandHex.tint9);
  static const Color _mutedText = Color(0xFF64748B);
  static const Color _inkText = Color(BrandHex.ink);

  static const List<Map<String, String>> _tabs = [
    {'id': 'basic', 'label': 'Basic Info'},
    {'id': 'description', 'label': 'About Us'},
    {'id': 'lists', 'label': 'Sections'},
    {'id': 'gallery', 'label': 'Gallery'},
    {'id': 'settings', 'label': 'Visibility'},
  ];

  static const List<Map<String, String>> _visibilityKeys = [
    {'key': 'description', 'label': 'About Us Description'},
    {'key': 'services', 'label': 'Services'},
    {'key': 'coreValues', 'label': 'Core Values'},
    {'key': 'statistics', 'label': 'Statistics'},
    {'key': 'leadershipTeam', 'label': 'Leadership Team'},
    {'key': 'certifications', 'label': 'Certifications'},
    {'key': 'faqs', 'label': 'FAQs'},
    {'key': 'testimonials', 'label': 'Testimonials'},
    {'key': 'gallery', 'label': 'Media Gallery'},
  ];

  final TextEditingController _companyCtrl = TextEditingController();
  final TextEditingController _taglineCtrl = TextEditingController();
  final TextEditingController _websiteCtrl = TextEditingController();
  final TextEditingController _openingCtrl = TextEditingController();
  final TextEditingController _closingCtrl = TextEditingController();
  final TextEditingController _descriptionCtrl = TextEditingController();

  final ImagePicker _picker = ImagePicker();

  bool _loading = true;
  bool _saving = false;
  bool _publishing = false;
  bool _uploadingLogo = false;
  bool _syncing = false;
  String? _error;
  String _activeTab = 'basic';
  bool _isPublished = false;
  Uint8List? _localLogoBytes;

  Map<String, dynamic> _profile = _defaultProfile();
  List<Map<String, dynamic>> _gallery = const [];

  static Map<String, dynamic> _defaultProfile() => {
    'companyName': '',
    'tagline': '',
    'description': '',
    'logoUrl': '',
    'logoMediaId': null,
    'websiteUrl': '',
    'openingTime': '',
    'closingTime': '',
    'socialLinks': <dynamic>[],
    'services': <dynamic>[],
    'coreValues': <dynamic>[],
    'leadershipTeam': <dynamic>[],
    'certifications': <dynamic>[],
    'faqs': <dynamic>[],
    'testimonials': <dynamic>[],
    'statistics': <dynamic>[],
    'sectionSettings': <String, dynamic>{
      'description': true,
      'services': true,
      'coreValues': true,
      'leadershipTeam': true,
      'certifications': true,
      'faqs': true,
      'testimonials': true,
      'statistics': true,
      'gallery': true,
    },
  };

  @override
  void initState() {
    super.initState();
    _fetchProfile();
  }

  @override
  void dispose() {
    _companyCtrl.dispose();
    _taglineCtrl.dispose();
    _websiteCtrl.dispose();
    _openingCtrl.dispose();
    _closingCtrl.dispose();
    _descriptionCtrl.dispose();
    super.dispose();
  }

  void _syncControllersFromProfile() {
    _companyCtrl.text = (_profile['companyName'] ?? '').toString();
    _taglineCtrl.text = (_profile['tagline'] ?? '').toString();
    _websiteCtrl.text = (_profile['websiteUrl'] ?? '').toString();
    _openingCtrl.text = (_profile['openingTime'] ?? '').toString();
    _closingCtrl.text = (_profile['closingTime'] ?? '').toString();
    _descriptionCtrl.text = (_profile['description'] ?? '').toString();
  }

  Map<String, dynamic> _collectPayload() {
    final next = Map<String, dynamic>.from(_profile);
    next['companyName'] = _companyCtrl.text.trim();
    next['tagline'] = _taglineCtrl.text.trim();
    next['websiteUrl'] = _websiteCtrl.text.trim();
    next['openingTime'] = _openingCtrl.text.trim();
    next['closingTime'] = _closingCtrl.text.trim();
    next['description'] = _descriptionCtrl.text.trim();
    return next;
  }

  Future<void> _fetchProfile() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      Map<String, dynamic>? body;
      if (widget.loadProfile != null) {
        body = await widget.loadProfile!();
      } else {
        final res = await ApiService.get(ApiConstants.nutraAdminOrgProfile);
        if (res.data is Map) {
          body = Map<String, dynamic>.from(res.data as Map);
        }
      }

      final draft = _defaultProfile();
      if (body != null && body['draft'] is Map) {
        final rawDraft = Map<String, dynamic>.from(body['draft'] as Map);
        draft.addAll(rawDraft);
        if (rawDraft['sectionSettings'] is Map) {
          draft['sectionSettings'] = {
            ...Map<String, dynamic>.from(draft['sectionSettings'] as Map),
            ...Map<String, dynamic>.from(rawDraft['sectionSettings'] as Map),
          };
        }
      }

      if ((draft['companyName'] ?? '').toString().trim().isEmpty ||
          (draft['logoUrl'] ?? '').toString().trim().isEmpty) {
        try {
          Map<String, dynamic>? hrData;
          if (widget.syncOrgSettings != null) {
            hrData = await widget.syncOrgSettings!();
          } else {
            final hrRes = await ApiService.get(ApiConstants.hrSettings);
            if (hrRes.data is Map && hrRes.data['data'] is Map) {
              hrData = Map<String, dynamic>.from(hrRes.data['data'] as Map);
            }
          }
          if (hrData != null) {
            if ((draft['companyName'] ?? '').toString().trim().isEmpty) {
              draft['companyName'] = (hrData['companyName'] ?? '').toString();
            }
            if ((draft['logoUrl'] ?? '').toString().trim().isEmpty) {
              draft['logoUrl'] = (hrData['logoUrl'] ?? '').toString();
            }
          }
        } catch (_) {
          // Branding fallback is optional.
        }
      }

      final rawGallery = body?['gallery'];
      final galleryList = rawGallery is List
          ? rawGallery
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
          : <Map<String, dynamic>>[];

      if (!mounted) return;
      setState(() {
        _profile = draft;
        _gallery = galleryList;
        _localLogoBytes = null;
        _isPublished =
            body?['isPublished'] == true || body?['published'] != null;
        _loading = false;
      });
      _syncControllersFromProfile();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Failed to load About Us profile settings.';
      });
    }
  }

  bool _isValidHttpUrl(String value) {
    final uri = Uri.tryParse(value);
    return uri != null && (uri.scheme == 'http' || uri.scheme == 'https');
  }

  Future<bool> _saveDraft({bool showMessage = true}) async {
    final payload = _collectPayload();
    final website = (payload['websiteUrl'] ?? '').toString();
    if (website.isNotEmpty && !_isValidHttpUrl(website)) {
      _showSnack(
        'Please enter a valid website URL (http/https).',
        isError: true,
      );
      return false;
    }

    setState(() => _saving = true);
    try {
      bool ok = false;
      if (widget.saveProfile != null) {
        ok = await widget.saveProfile!(payload);
      } else {
        final res = await ApiService.put(
          ApiConstants.nutraAdminOrgProfile,
          data: payload,
        );
        ok = res.data is Map && res.data['success'] == true;
      }
      if (!mounted) return ok;
      if (ok) {
        _profile = payload;
        if (showMessage) _showSnack('Draft saved successfully.');
      } else if (showMessage) {
        _showSnack('Failed to save draft.', isError: true);
      }
      return ok;
    } catch (_) {
      if (mounted && showMessage) {
        _showSnack('Failed to save draft settings.', isError: true);
      }
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _publish() async {
    final saved = await _saveDraft(showMessage: false);
    if (!saved) return;

    setState(() => _publishing = true);
    try {
      bool ok = false;
      if (widget.publishProfile != null) {
        ok = await widget.publishProfile!();
      } else {
        final res = await ApiService.post(
          ApiConstants.nutraAdminOrgProfilePublish,
        );
        ok = res.data is Map && res.data['success'] == true;
      }
      if (!mounted) return;
      if (ok) {
        setState(() => _isPublished = true);
        _showSnack('About Us profile published.');
      } else {
        _showSnack('Failed to publish About Us profile.', isError: true);
      }
    } catch (_) {
      if (mounted) {
        _showSnack('Failed to publish profile.', isError: true);
      }
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  Future<void> _syncBranding() async {
    setState(() => _syncing = true);
    try {
      Map<String, dynamic>? hrData;
      if (widget.syncOrgSettings != null) {
        hrData = await widget.syncOrgSettings!();
      } else {
        final res = await ApiService.get(ApiConstants.hrSettings);
        if (res.data is Map && res.data['data'] is Map) {
          hrData = Map<String, dynamic>.from(res.data['data'] as Map);
        }
      }
      if (!mounted) return;
      if (hrData == null) {
        _showSnack('No organization branding found.');
        return;
      }
      setState(() {
        final name = (hrData!['companyName'] ?? '').toString();
        final logo = (hrData['logoUrl'] ?? '').toString();
        if (name.isNotEmpty) {
          _profile['companyName'] = name;
          _companyCtrl.text = name;
        }
        if (logo.isNotEmpty) {
          _profile['logoUrl'] = logo;
          _localLogoBytes = null;
        }
      });
      _showSnack('Synced branding from Organization Settings.');
    } catch (_) {
      if (mounted) {
        _showSnack('Failed to sync organization branding.', isError: true);
      }
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  String _extractUploadedLogoUrl(dynamic data) {
    if (data is! Map) return '';
    final map = Map<String, dynamic>.from(data);
    final media = map['media'] is Map
        ? Map<String, dynamic>.from(map['media'] as Map)
        : (map['data'] is Map
              ? Map<String, dynamic>.from(map['data'] as Map)
              : const <String, dynamic>{});
    for (final candidate in [
      media['filePath'],
      media['url'],
      media['logoUrl'],
      map['filePath'],
      map['url'],
      map['logoUrl'],
    ]) {
      final s = (candidate ?? '').toString().trim();
      if (s.isNotEmpty) return s;
    }
    final files = map['files'];
    if (files is List && files.isNotEmpty && files.first is Map) {
      final s = ((files.first as Map)['url'] ?? '').toString().trim();
      if (s.isNotEmpty) return s;
    }
    return '';
  }

  dynamic _extractUploadedMediaId(dynamic data) {
    if (data is! Map) return null;
    final media = data['media'] is Map ? data['media'] as Map : null;
    final inner = data['data'] is Map ? data['data'] as Map : null;
    return media?['_id'] ??
        media?['id'] ??
        inner?['_id'] ??
        inner?['id'] ??
        data['logoMediaId'] ??
        data['mediaId'];
  }

  Future<Map<String, dynamic>?> _uploadLogoBytes(
    Uint8List bytes,
    String filename,
  ) async {
    Future<Map<String, dynamic>?> tryEndpoint(
      String endpoint,
      String fieldName, {
      Map<String, dynamic>? extra,
    }) async {
      try {
        final formData = FormData.fromMap({
          fieldName: MultipartFile.fromBytes(bytes, filename: filename),
          ...?extra,
        });
        final res = await ApiService.postFormData(endpoint, formData: formData);
        final url = _extractUploadedLogoUrl(res.data);
        if (url.isNotEmpty) {
          return {
            'logoUrl': url,
            'logoMediaId': _extractUploadedMediaId(res.data),
          };
        }
      } catch (_) {
        // Fall back to alternate upload endpoint.
      }
      return null;
    }

    return await tryEndpoint(
          ApiConstants.nutraAdminOrgProfileMedia,
          'file',
          extra: {'type': 'logo'},
        ) ??
        await tryEndpoint(ApiConstants.hrSettingsUpload, 'file') ??
        await tryEndpoint(ApiConstants.fileUpload, 'files');
  }

  Future<void> _pickAndUploadLogo() async {
    if (_uploadingLogo) return;

    if (widget.pickAndUploadLogo != null) {
      setState(() => _uploadingLogo = true);
      try {
        final result = await widget.pickAndUploadLogo!();
        if (!mounted || result == null) return;
        final url =
            (result['logoUrl'] ?? result['url'] ?? result['filePath'] ?? '')
                .toString()
                .trim();
        final rawBytes = result['bytes'];
        if (url.isEmpty && rawBytes is! Uint8List) {
          _showSnack('Failed to update logo.', isError: true);
          return;
        }
        setState(() {
          if (url.isNotEmpty) _profile['logoUrl'] = url;
          if (result.containsKey('logoMediaId')) {
            _profile['logoMediaId'] = result['logoMediaId'];
          }
          _localLogoBytes = rawBytes is Uint8List ? rawBytes : null;
        });
        _showSnack(
          'Logo updated. Tap ${_isPublished ? 'Update Live' : 'Publish'} or Save Draft to keep changes.',
        );
      } catch (_) {
        if (mounted) {
          _showSnack('Failed to upload logo.', isError: true);
        }
      } finally {
        if (mounted) setState(() => _uploadingLogo = false);
      }
      return;
    }

    try {
      final XFile? picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 90,
      );
      if (picked == null || !mounted) return;

      final bytes = await picked.readAsBytes();
      if (!mounted) return;

      setState(() => _uploadingLogo = true);
      final uploaded = await _uploadLogoBytes(bytes, picked.name);
      if (!mounted) return;

      if (uploaded == null) {
        _showSnack('Failed to upload logo. Please try again.', isError: true);
        return;
      }

      setState(() {
        _profile['logoUrl'] = uploaded['logoUrl'];
        _profile['logoMediaId'] = uploaded['logoMediaId'];
        _localLogoBytes = bytes;
      });
      _showSnack(
        'Logo updated. Tap ${_isPublished ? 'Update Live' : 'Publish'} or Save Draft to keep changes.',
      );
    } catch (_) {
      if (mounted) {
        _showSnack('Could not select or upload logo.', isError: true);
      }
    } finally {
      if (mounted) setState(() => _uploadingLogo = false);
    }
  }

  void _openPreview() {
    final draft = _collectPayload();
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _AboutUsPreviewScreen(
          profile: draft,
          gallery: _gallery,
          localLogoBytes: _localLogoBytes,
          isPublished: _isPublished,
          resolveMediaUrl: _fullMediaUrl,
        ),
      ),
    );
  }

  void _showSnack(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? const Color(0xFFB91C1C) : _forestGreen,
      ),
    );
  }

  String _fullMediaUrl(String? raw) {
    final s = (raw ?? '').trim();
    if (s.isEmpty) return '';
    if (s.startsWith('http://') || s.startsWith('https://')) return s;
    final clean = s.startsWith('/') ? s : '/$s';
    return '${ApiConstants.imageBaseUrl}$clean';
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();

    return Scaffold(
      backgroundColor: _warmOffWhite,
      drawer: const NutraAdminDrawer(currentRoute: 'About Us'),
      appBar: AppBar(
        backgroundColor: _forestGreen,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
        title: const Text(
          'About Us',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 18,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            tooltip: 'Refresh',
            onPressed: _fetchProfile,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _forestGreen))
          : _error != null
          ? _buildErrorState()
          : Column(
              children: [
                _buildActionHeader(),
                _buildSubTabBar(),
                Expanded(
                  child: RefreshIndicator(
                    color: _forestGreen,
                    onRefresh: _fetchProfile,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                      children: [_buildActiveTabContent()],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.info_outline_rounded, size: 48, color: _mutedText),
            const SizedBox(height: 12),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _mutedText, fontSize: 14),
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: _fetchProfile,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _forestGreen,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      color: Colors.white,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _saving ? null : () => _saveDraft(),
                  icon: _saving
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined, size: 16),
                  label: const Text('Save Draft'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _forestGreen,
                    side: const BorderSide(color: _sageBorder),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: (_publishing || _saving) ? null : _publish,
                  icon: _publishing
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.publish_outlined, size: 16),
                  label: Text(_isPublished ? 'Update Live' : 'Publish'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _forestGreen,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _openPreview,
              icon: const Icon(Icons.visibility_outlined, size: 17),
              label: const Text('Preview About Us'),
              style: OutlinedButton.styleFrom(
                backgroundColor: _sageSurface,
                foregroundColor: _forestGreen,
                side: const BorderSide(color: _sageBorder),
                padding: const EdgeInsets.symmetric(vertical: 9),
                textStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubTabBar() {
    return Container(
      height: 50,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: _sageBorder)),
      ),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        itemCount: _tabs.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final tab = _tabs[index];
          final selected = _activeTab == tab['id'];
          return ChoiceChip(
            label: Text(tab['label']!),
            selected: selected,
            onSelected: (_) => setState(() => _activeTab = tab['id']!),
            selectedColor: _forestGreen,
            backgroundColor: _warmOffWhite,
            side: BorderSide(color: selected ? _forestGreen : _sageBorder),
            labelStyle: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : _inkText,
            ),
            showCheckmark: false,
          );
        },
      ),
    );
  }

  Widget _buildActiveTabContent() {
    switch (_activeTab) {
      case 'basic':
        return _buildBasicTab();
      case 'description':
        return _buildDescriptionTab();
      case 'lists':
        return _buildStructuredListsTab();
      case 'gallery':
        return _buildGalleryTab();
      case 'settings':
        return _buildVisibilityTab();
      default:
        return _buildBasicTab();
    }
  }

  Widget _buildBasicTab() {
    final logoUrl = _fullMediaUrl(_profile['logoUrl']?.toString());
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _sageBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Clinic Branding & Hours',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: _inkText,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _warmOffWhite,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _sageBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        key: const Key('about_us_logo_picker'),
                        onTap: _uploadingLogo ? null : _pickAndUploadLogo,
                        borderRadius: BorderRadius.circular(14),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              width: 80,
                              height: 80,
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: _sageBorder),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: _uploadingLogo
                                  ? const Center(
                                      child: SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.2,
                                          color: _forestGreen,
                                        ),
                                      ),
                                    )
                                  : _localLogoBytes != null
                                  ? Image.memory(
                                      _localLogoBytes!,
                                      fit: BoxFit.contain,
                                    )
                                  : logoUrl.isEmpty
                                  ? const Icon(
                                      Icons.business_outlined,
                                      color: _forestGreen,
                                      size: 30,
                                    )
                                  : Image.network(
                                      logoUrl,
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, _, _) => const Icon(
                                        Icons.business_outlined,
                                        color: _forestGreen,
                                        size: 30,
                                      ),
                                    ),
                            ),
                            Positioned(
                              right: -4,
                              bottom: -4,
                              child: Container(
                                width: 26,
                                height: 26,
                                decoration: BoxDecoration(
                                  color: _forestGreen,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 2,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.camera_alt_rounded,
                                  size: 13,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _uploadingLogo
                                ? null
                                : _pickAndUploadLogo,
                            icon: const Icon(
                              Icons.file_upload_outlined,
                              size: 17,
                            ),
                            label: Text(
                              _uploadingLogo ? 'Uploading...' : 'Change Logo',
                            ),
                            style: OutlinedButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: _inkText,
                              side: const BorderSide(color: _sageBorder),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              textStyle: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: (_uploadingLogo || _syncing)
                                ? null
                                : _syncBranding,
                            icon: _syncing
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: _forestGreen,
                                    ),
                                  )
                                : const Icon(Icons.sync_rounded, size: 16),
                            label: const Text('Sync from Org Settings'),
                            style: OutlinedButton.styleFrom(
                              backgroundColor: _sageSurface,
                              foregroundColor: _forestGreen,
                              side: const BorderSide(color: _sageBorder),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 9,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              textStyle: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Tap the logo or "Change Logo" to upload a new clinic logo.',
                  style: TextStyle(fontSize: 11.5, color: _mutedText),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _labeledField('Company Name', _companyCtrl, hint: Brand.appName),
          _labeledField(
            'Tagline',
            _taglineCtrl,
            hint: 'We make you feel healthy',
          ),
          _labeledField(
            'Website URL',
            _websiteCtrl,
            hint: 'https://example.com',
            keyboardType: TextInputType.url,
          ),
          Row(
            children: [
              Expanded(
                child: _labeledField(
                  'Opening Time',
                  _openingCtrl,
                  hint: '09:00 AM',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _labeledField(
                  'Closing Time',
                  _closingCtrl,
                  hint: '08:00 PM',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDescriptionTab() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _sageBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'About Us Narrative',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: _inkText,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Visible to members in the clinic About Us page once published.',
            style: TextStyle(fontSize: 12, color: _mutedText),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _descriptionCtrl,
            maxLines: 8,
            decoration: InputDecoration(
              hintText: 'Describe your clinic, mission, and specialties...',
              filled: true,
              fillColor: _warmOffWhite,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: _sageBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: _sageBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: _forestGreen, width: 1.5),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStructuredListsTab() {
    return Column(
      children: [
        _buildListSectionCard(
          listKey: 'services',
          title: 'Services',
          primaryField: 'title',
          secondaryField: 'description',
          primaryLabel: 'Service Title',
          secondaryLabel: 'Description',
        ),
        _buildListSectionCard(
          listKey: 'coreValues',
          title: 'Core Values',
          primaryField: 'title',
          secondaryField: 'description',
          primaryLabel: 'Value Title',
          secondaryLabel: 'Description',
        ),
        _buildListSectionCard(
          listKey: 'statistics',
          title: 'Statistics',
          primaryField: 'label',
          secondaryField: 'value',
          primaryLabel: 'Stat Label',
          secondaryLabel: 'Value',
        ),
        _buildListSectionCard(
          listKey: 'faqs',
          title: 'FAQs',
          primaryField: 'question',
          secondaryField: 'answer',
          primaryLabel: 'Question',
          secondaryLabel: 'Answer',
        ),
        _buildListSectionCard(
          listKey: 'testimonials',
          title: 'Testimonials',
          primaryField: 'author',
          secondaryField: 'quote',
          primaryLabel: 'Author Name',
          secondaryLabel: 'Quote',
        ),
        _buildListSectionCard(
          listKey: 'leadershipTeam',
          title: 'Leadership Team',
          primaryField: 'name',
          secondaryField: 'role',
          primaryLabel: 'Full Name',
          secondaryLabel: 'Designation / Role',
        ),
        _buildListSectionCard(
          listKey: 'certifications',
          title: 'Certifications',
          primaryField: 'title',
          secondaryField: 'issuer',
          primaryLabel: 'Certification Title',
          secondaryLabel: 'Issuing Organization',
        ),
      ],
    );
  }

  Widget _buildListSectionCard({
    required String listKey,
    required String title,
    required String primaryField,
    required String secondaryField,
    required String primaryLabel,
    required String secondaryLabel,
  }) {
    final items = (_profile[listKey] is List)
        ? List<dynamic>.from(_profile[listKey] as List)
        : <dynamic>[];

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _sageBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '$title (${items.length})',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: _inkText,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () => _addListItem(
                  listKey: listKey,
                  title: title,
                  primaryField: primaryField,
                  secondaryField: secondaryField,
                  primaryLabel: primaryLabel,
                  secondaryLabel: secondaryLabel,
                ),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Add'),
                style: TextButton.styleFrom(foregroundColor: _forestGreen),
              ),
            ],
          ),
          if (items.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'No items added yet.',
                style: TextStyle(fontSize: 12, color: _mutedText),
              ),
            )
          else
            ...items.asMap().entries.map((entry) {
              final idx = entry.key;
              final item = entry.value is Map
                  ? Map<String, dynamic>.from(entry.value as Map)
                  : const <String, dynamic>{};
              final primary = (item[primaryField] ?? item['title'] ?? '')
                  .toString();
              final secondary =
                  (item[secondaryField] ?? item['description'] ?? '')
                      .toString();
              return Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _warmOffWhite,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _sageBorder),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            primary.isEmpty ? 'Untitled' : primary,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              color: _inkText,
                            ),
                          ),
                          if (secondary.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              secondary,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: _mutedText,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        size: 18,
                        color: Color(0xFFB91C1C),
                      ),
                      onPressed: () {
                        setState(() {
                          items.removeAt(idx);
                          _profile[listKey] = items;
                        });
                      },
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Future<void> _addListItem({
    required String listKey,
    required String title,
    required String primaryField,
    required String secondaryField,
    required String primaryLabel,
    required String secondaryLabel,
  }) async {
    final primaryCtrl = TextEditingController();
    final secondaryCtrl = TextEditingController();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Add $title Item'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: primaryCtrl,
                decoration: InputDecoration(labelText: primaryLabel),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: secondaryCtrl,
                maxLines: 3,
                decoration: InputDecoration(labelText: secondaryLabel),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _forestGreen,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              if (primaryCtrl.text.trim().isEmpty) return;
              Navigator.pop(ctx, true);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );

    if (saved == true && mounted) {
      setState(() {
        final list = (_profile[listKey] is List)
            ? List<dynamic>.from(_profile[listKey] as List)
            : <dynamic>[];
        list.add({
          primaryField: primaryCtrl.text.trim(),
          secondaryField: secondaryCtrl.text.trim(),
          'isActive': true,
        });
        _profile[listKey] = list;
      });
    }
    primaryCtrl.dispose();
    secondaryCtrl.dispose();
  }

  Widget _buildGalleryTab() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _sageBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Clinic Media Gallery',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: _inkText,
            ),
          ),
          const SizedBox(height: 8),
          if (_gallery.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 28),
              decoration: BoxDecoration(
                color: _warmOffWhite,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _sageBorder),
              ),
              child: const Column(
                children: [
                  Icon(
                    Icons.photo_library_outlined,
                    size: 36,
                    color: _mutedText,
                  ),
                  SizedBox(height: 8),
                  Text(
                    'No gallery media items uploaded.',
                    style: TextStyle(fontSize: 13, color: _mutedText),
                  ),
                ],
              ),
            )
          else
            ..._gallery.map((media) {
              final url = _fullMediaUrl(media['filePath']?.toString());
              final caption =
                  (media['caption'] ?? media['originalName'] ?? 'Media')
                      .toString();
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _warmOffWhite,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _sageBorder),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: _sageSurface,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: url.isEmpty
                          ? const Icon(
                              Icons.image_outlined,
                              color: _forestGreen,
                            )
                          : ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.network(
                                url,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => const Icon(
                                  Icons.image_outlined,
                                  color: _forestGreen,
                                ),
                              ),
                            ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        caption,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: _inkText,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildVisibilityTab() {
    final settings = (_profile['sectionSettings'] is Map)
        ? Map<String, dynamic>.from(_profile['sectionSettings'] as Map)
        : <String, dynamic>{};

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _sageBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Section Visibility',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: _inkText,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Choose which About Us sections appear to members.',
            style: TextStyle(fontSize: 12, color: _mutedText),
          ),
          const SizedBox(height: 8),
          ..._visibilityKeys.map((entry) {
            final key = entry['key']!;
            final label = entry['label']!;
            final value = settings[key] != false;
            return SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              activeThumbColor: _forestGreen,
              title: Text(
                label,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: _inkText,
                ),
              ),
              value: value,
              onChanged: (next) {
                setState(() {
                  settings[key] = next;
                  _profile['sectionSettings'] = settings;
                });
              },
            );
          }),
        ],
      ),
    );
  }

  Widget _labeledField(
    String label,
    TextEditingController controller, {
    String? hint,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: _inkText,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: controller,
            keyboardType: keyboardType,
            decoration: InputDecoration(
              hintText: hint,
              filled: true,
              fillColor: _warmOffWhite,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: _sageBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: _sageBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: _forestGreen, width: 1.5),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AboutUsPreviewScreen extends StatefulWidget {
  final Map<String, dynamic> profile;
  final List<Map<String, dynamic>> gallery;
  final Uint8List? localLogoBytes;
  final bool isPublished;
  final String Function(String?) resolveMediaUrl;

  const _AboutUsPreviewScreen({
    required this.profile,
    required this.gallery,
    required this.localLogoBytes,
    required this.isPublished,
    required this.resolveMediaUrl,
  });

  @override
  State<_AboutUsPreviewScreen> createState() => _AboutUsPreviewScreenState();
}

class _AboutUsPreviewScreenState extends State<_AboutUsPreviewScreen> {
  static const Color _forestGreen = Color(BrandHex.primary);
  static const Color _warmOffWhite = Color(0xFFF7F7F2);
  static const Color _sageBorder = Color(BrandHex.tint3);
  static const Color _paleSage = Color(BrandHex.tint1);
  static const Color _paleSageBorder = Color(BrandHex.tint2);
  static const Color _inkText = Color(BrandHex.ink);
  static const Color _bodyInk = Color(0xFF33473C);
  static const Color _mutedInk = Color(BrandHex.inkSubtle);

  int? _expandedFaqIndex = 0;

  List<Map<String, dynamic>> _activeList(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .where((e) => e['isActive'] != false)
        .toList();
  }

  String _stripHtml(String raw) {
    return raw
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</p>|</div>|</li>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.profile;
    final settings = data['sectionSettings'] is Map
        ? Map<String, dynamic>.from(data['sectionSettings'] as Map)
        : const <String, dynamic>{};

    final rawName = (data['companyName'] ?? '').toString().trim();
    final companyName = rawName.isNotEmpty ? rawName : 'Our Organization';
    final tagline = (data['tagline'] ?? '').toString().trim();
    final websiteUrl = (data['websiteUrl'] ?? '').toString().trim();
    final openingTime = (data['openingTime'] ?? '').toString().trim();
    final closingTime = (data['closingTime'] ?? '').toString().trim();
    final hoursText = openingTime.isNotEmpty && closingTime.isNotEmpty
        ? '$openingTime – $closingTime'
        : (openingTime.isNotEmpty ? openingTime : closingTime);
    final description = _stripHtml((data['description'] ?? '').toString());
    final logoUrl = widget.resolveMediaUrl(data['logoUrl']?.toString());

    final stats = _activeList(data['statistics']);
    final services = _activeList(data['services']);
    final coreValues = _activeList(data['coreValues']);
    final leadership = _activeList(data['leadershipTeam']);
    final certifications = _activeList(data['certifications']);
    final testimonials = _activeList(data['testimonials']);
    final faqs = _activeList(data['faqs']);

    final showDescription =
        settings['description'] != false && description.isNotEmpty;
    final showStats = settings['statistics'] != false && stats.isNotEmpty;
    final showServices = settings['services'] != false && services.isNotEmpty;
    final showValues = settings['coreValues'] != false && coreValues.isNotEmpty;
    final showLeadership =
        settings['leadershipTeam'] != false && leadership.isNotEmpty;
    final showCerts =
        settings['certifications'] != false && certifications.isNotEmpty;
    final showTestimonials =
        settings['testimonials'] != false && testimonials.isNotEmpty;
    final showFaqs = settings['faqs'] != false && faqs.isNotEmpty;
    final showGallery =
        settings['gallery'] != false && widget.gallery.isNotEmpty;

    final hasAnySection =
        showDescription ||
        showStats ||
        showServices ||
        showValues ||
        showLeadership ||
        showCerts ||
        showTestimonials ||
        showFaqs ||
        showGallery;

    return Scaffold(
      backgroundColor: _warmOffWhite,
      appBar: AppBar(
        backgroundColor: _forestGreen,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
        title: const Text(
          'About Us Preview',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 18,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  widget.isPublished ? 'Live View' : 'Draft',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: _paleSage,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _paleSageBorder),
            ),
            child: const Row(
              children: [
                Icon(Icons.visibility_outlined, size: 17, color: _forestGreen),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Preview Mode — How members will see your About Us page.',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: _forestGreen,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // Hero clinic branding card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _paleSage,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _paleSageBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 78,
                      height: 78,
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _paleSageBorder),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: widget.localLogoBytes != null
                          ? Image.memory(
                              widget.localLogoBytes!,
                              fit: BoxFit.contain,
                            )
                          : logoUrl.isNotEmpty
                          ? Image.network(
                              logoUrl,
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) => const Icon(
                                Icons.spa_outlined,
                                color: _forestGreen,
                                size: 32,
                              ),
                            )
                          : const Icon(
                              Icons.spa_outlined,
                              color: _forestGreen,
                              size: 32,
                            ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            companyName,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: _inkText,
                              height: 1.2,
                            ),
                          ),
                          if (tagline.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              tagline,
                              style: const TextStyle(
                                fontSize: 13.5,
                                color: _bodyInk,
                                height: 1.35,
                              ),
                            ),
                          ],
                          if (websiteUrl.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                const Icon(
                                  Icons.language_rounded,
                                  size: 14,
                                  color: _forestGreen,
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    websiteUrl,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: _forestGreen,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                if (hoursText.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  const Divider(height: 1, color: Color(BrandHex.tint8)),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 12,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.access_time_rounded,
                            size: 17,
                            color: _inkText,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Clinic hours',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: _bodyInk,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        hoursText,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: _inkText,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          if (showDescription) ...[
            const SizedBox(height: 18),
            _previewSectionTitle('About Our Clinic'),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: _previewCardDecoration(),
              child: Text(
                description,
                style: const TextStyle(
                  fontSize: 14,
                  color: _bodyInk,
                  height: 1.5,
                ),
              ),
            ),
          ],

          if (showStats) ...[
            const SizedBox(height: 18),
            _previewSectionTitle('Key Highlights'),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, constraints) {
                final cardWidth = constraints.maxWidth >= 260
                    ? (constraints.maxWidth - 10) / 2
                    : constraints.maxWidth;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: stats.map((stat) {
                    final val = (stat['value'] ?? '').toString().trim();
                    final label = (stat['label'] ?? '').toString().trim();
                    return Container(
                      width: cardWidth,
                      padding: const EdgeInsets.all(14),
                      decoration: _previewCardDecoration(),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            val.isEmpty ? '—' : val,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: _forestGreen,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            label,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: _mutedInk,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ],

          if (showServices) ...[
            const SizedBox(height: 18),
            _previewSectionTitle('How We Help'),
            const SizedBox(height: 8),
            _buildPairListCard(
              items: services,
              primaryKey: 'title',
              secondaryKey: 'description',
              icon: Icons.eco_outlined,
            ),
          ],

          if (showValues) ...[
            const SizedBox(height: 18),
            _previewSectionTitle('Core Values'),
            const SizedBox(height: 8),
            _buildPairListCard(
              items: coreValues,
              primaryKey: 'title',
              secondaryKey: 'description',
              icon: Icons.favorite_border_rounded,
              tinted: true,
            ),
          ],

          if (showLeadership) ...[
            const SizedBox(height: 18),
            _previewSectionTitle('Leadership Team'),
            const SizedBox(height: 8),
            _buildPairListCard(
              items: leadership,
              primaryKey: 'name',
              secondaryKey: 'role',
              icon: Icons.person_outline_rounded,
            ),
          ],

          if (showCerts) ...[
            const SizedBox(height: 18),
            _previewSectionTitle('Certifications'),
            const SizedBox(height: 8),
            _buildPairListCard(
              items: certifications,
              primaryKey: 'title',
              secondaryKey: 'issuer',
              icon: Icons.verified_outlined,
            ),
          ],

          if (showTestimonials) ...[
            const SizedBox(height: 18),
            _previewSectionTitle('Member Testimonials'),
            const SizedBox(height: 8),
            _buildPairListCard(
              items: testimonials,
              primaryKey: 'author',
              secondaryKey: 'quote',
              icon: Icons.format_quote_rounded,
              tinted: true,
            ),
          ],

          if (showFaqs) ...[
            const SizedBox(height: 18),
            _previewSectionTitle('Common Questions'),
            const SizedBox(height: 8),
            ...faqs.asMap().entries.map((entry) {
              final idx = entry.key;
              final faq = entry.value;
              final q = (faq['question'] ?? '').toString().trim();
              final a = (faq['answer'] ?? '').toString().trim();
              final expanded = _expandedFaqIndex == idx;
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: _previewCardDecoration(),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    InkWell(
                      onTap: () => setState(() {
                        _expandedFaqIndex = expanded ? null : idx;
                      }),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                q.isEmpty ? 'Question' : q,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: _inkText,
                                ),
                              ),
                            ),
                            Icon(
                              expanded
                                  ? Icons.keyboard_arrow_up_rounded
                                  : Icons.keyboard_arrow_down_rounded,
                              color: _forestGreen,
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (expanded && a.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                        child: Text(
                          a,
                          style: const TextStyle(
                            fontSize: 13,
                            color: _mutedInk,
                            height: 1.45,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            }),
          ],

          if (showGallery) ...[
            const SizedBox(height: 18),
            _previewSectionTitle('Media Gallery'),
            const SizedBox(height: 8),
            SizedBox(
              height: 120,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: widget.gallery.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (_, idx) {
                  final media = widget.gallery[idx];
                  final url = widget.resolveMediaUrl(
                    media['filePath']?.toString(),
                  );
                  final caption =
                      (media['caption'] ?? media['originalName'] ?? '')
                          .toString();
                  return Container(
                    width: 136,
                    decoration: _previewCardDecoration(),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: url.isEmpty
                              ? Container(
                                  color: _paleSage,
                                  child: const Icon(
                                    Icons.image_outlined,
                                    color: _forestGreen,
                                  ),
                                )
                              : Image.network(
                                  url,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => Container(
                                    color: _paleSage,
                                    child: const Icon(
                                      Icons.image_outlined,
                                      color: _forestGreen,
                                    ),
                                  ),
                                ),
                        ),
                        if (caption.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.all(6),
                            child: Text(
                              caption,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: _inkText,
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],

          if (!hasAnySection) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: _previewCardDecoration(),
              child: const Column(
                children: [
                  Icon(Icons.article_outlined, size: 32, color: _mutedInk),
                  SizedBox(height: 8),
                  Text(
                    'No About Us sections added yet',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: _inkText,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Add description, services, FAQs, or gallery items in the editor tabs to preview them here.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, color: _mutedInk),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _previewSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w800,
        color: _inkText,
      ),
    );
  }

  BoxDecoration _previewCardDecoration({bool tinted = false}) {
    return BoxDecoration(
      color: tinted ? _paleSage : Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: tinted ? _paleSageBorder : _sageBorder),
    );
  }

  Widget _buildPairListCard({
    required List<Map<String, dynamic>> items,
    required String primaryKey,
    required String secondaryKey,
    required IconData icon,
    bool tinted = false,
  }) {
    return Column(
      children: items.map((item) {
        final primary = (item[primaryKey] ?? item['title'] ?? '')
            .toString()
            .trim();
        final secondary = (item[secondaryKey] ?? item['description'] ?? '')
            .toString()
            .trim();
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: _previewCardDecoration(tinted: tinted),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tinted ? Colors.white : _paleSage,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: _forestGreen, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      primary.isEmpty ? 'Item' : primary,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: _inkText,
                      ),
                    ),
                    if (secondary.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        secondary,
                        style: const TextStyle(
                          fontSize: 13,
                          color: _bodyInk,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}
