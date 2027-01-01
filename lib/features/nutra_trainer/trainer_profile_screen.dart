import 'package:nutraite/core/brand/brand.dart';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:dio/dio.dart';
import 'package:nutraite/core/services/api_service.dart';
import 'package:nutraite/core/constants/api_constants.dart';
import 'package:nutraite/features/nutra_trainer/trainer_navigation.dart';

class TrainerProfileScreen extends StatefulWidget {
  const TrainerProfileScreen({super.key});

  @override
  State<TrainerProfileScreen> createState() => _TrainerProfileScreenState();
}

class _TrainerProfileScreenState extends State<TrainerProfileScreen> {
  static const Color _teal = Color(BrandHex.staff);
  static const Color _tealLight = Color(BrandHex.staffTint);
  static const Color _slateDark = Color(0xFF0f172a);
  static const Color _slateGrey = Color(0xFF64748b);
  static const Color _borderCol = Color(0xFFe2e8f0);

  bool _isLoading = true;
  bool _isSaving = false;

  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _ageCtrl = TextEditingController();
  final _experienceCtrl = TextEditingController();
  final _descriptionCtrl = TextEditingController();
  String _gender = '';
  String _existingProfileImage = '';
  XFile? _profileImageFile;

  List<String> _specializations = [];
  final _newSpecCtrl = TextEditingController();

  List<Map<String, dynamic>> _certifications = [];
  final _newCertCtrl = TextEditingController();
  final Map<int, XFile> _certPhotoFiles = {};

  @override
  void initState() {
    super.initState();
    _fetchProfile();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _ageCtrl.dispose();
    _experienceCtrl.dispose();
    _descriptionCtrl.dispose();
    _newSpecCtrl.dispose();
    _newCertCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchProfile() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService.get(ApiConstants.nutraTrainerMyProfile);
      if (res.data['success'] == true) {
        final d = res.data['data'];
        final rawCerts = d['certifications'];
        final certs = <Map<String, dynamic>>[];
        if (rawCerts is List) {
          for (final c in rawCerts) {
            if (c is String) {
              certs.add({'name': c, 'photo': ''});
            } else if (c is Map) {
              certs.add({'name': c['name']?.toString() ?? '', 'photo': c['photo']?.toString() ?? ''});
            }
          }
        }
        if (mounted) {
          setState(() {
            _nameCtrl.text = d['user']?['fullName'] ?? d['user']?['name'] ?? d['name'] ?? '';
            _emailCtrl.text = d['user']?['email'] ?? d['email'] ?? '';
            _phoneCtrl.text = d['user']?['phoneNumber'] ?? d['phone'] ?? '';
            _ageCtrl.text = d['age']?.toString() ?? '';
            _gender = d['gender']?.toString() ?? '';
            _experienceCtrl.text = d['experience']?.toString() ?? '';
            _descriptionCtrl.text = d['description']?.toString() ?? '';
            _specializations = List<String>.from(d['specialization'] ?? []);
            _certifications = certs;
            _existingProfileImage = d['profileImage']?.toString() ?? '';
          });
        }
      }
    } catch (e) {
      _snack('Failed to load profile', isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _pickProfileImage() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (picked != null) setState(() => _profileImageFile = picked);
  }

  Future<void> _pickCertPhoto(int index) async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (picked != null) setState(() => _certPhotoFiles[index] = picked);
  }

  void _addSpecialization() {
    final s = _newSpecCtrl.text.trim();
    if (s.isNotEmpty && !_specializations.contains(s)) {
      setState(() => _specializations.add(s));
      _newSpecCtrl.clear();
    }
  }

  void _removeSpecialization(int index) => setState(() => _specializations.removeAt(index));

  void _addCertification() {
    final s = _newCertCtrl.text.trim();
    if (s.isEmpty) return;
    if (_certifications.any((c) => c['name'] == s)) {
      _snack('Certification already exists', isError: true);
      return;
    }
    setState(() => _certifications.add({'name': s, 'photo': ''}));
    _newCertCtrl.clear();
  }

  void _removeCertification(int index) {
    setState(() {
      _certifications.removeAt(index);
      _certPhotoFiles.remove(index);
    });
  }

  Future<void> _saveProfile() async {
    setState(() => _isSaving = true);
    try {
      final certList = _certifications.map((c) => {'name': c['name'], 'photo': c['photo'] ?? ''}).toList();

      final fields = <MapEntry<String, String>>[
        MapEntry('name', _nameCtrl.text.trim()),
        MapEntry('email', _emailCtrl.text.trim()),
        MapEntry('phone', _phoneCtrl.text.trim()),
        MapEntry('age', _ageCtrl.text.trim()),
        MapEntry('gender', _gender),
        MapEntry('experience', _experienceCtrl.text.trim()),
        MapEntry('description', _descriptionCtrl.text.trim()),
        MapEntry('specialization', jsonEncode(_specializations)),
        MapEntry('certifications', jsonEncode(certList)),
      ];

      final files = <MapEntry<String, MultipartFile>>[];
      if (_profileImageFile != null) {
        files.add(MapEntry('profileImage', await MultipartFile.fromFile(_profileImageFile!.path, filename: 'profile.jpg')));
      }
      for (final entry in _certPhotoFiles.entries) {
        files.add(MapEntry('certificationPhotos', await MultipartFile.fromFile(entry.value.path, filename: 'cert_${entry.key}.jpg')));
      }

      final formData = FormData()
        ..fields.addAll(fields)
        ..files.addAll(files);

      final res = await ApiService.put(ApiConstants.nutraTrainerMyProfile, data: formData);
      if (res.data['success'] == true) {
        _snack('Profile updated successfully');
        _certPhotoFiles.clear();
        _profileImageFile = null;
        await _fetchProfile();
      } else {
        _snack(res.data['message'] ?? 'Update failed', isError: true);
      }
    } catch (e) {
      _snack('Update failed', isError: true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.white, fontSize: 13)),
      backgroundColor: isError ? const Color(0xFFd62828) : _teal,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      duration: const Duration(seconds: 2),
    ));
  }

  String _fullImageUrl(String path) {
    if (path.isEmpty) return '';
    if (path.startsWith('http')) return path;
    return '${ApiConstants.imageBaseUrl}$path';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFf8fafc),
      drawer: const NutraTrainerDrawer(currentRoute: 'Profile'),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: _slateDark),
        title: const Text('My Profile', style: TextStyle(color: _slateDark, fontWeight: FontWeight.bold, fontSize: 18)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton.icon(
              onPressed: (_isSaving || _isLoading) ? null : _saveProfile,
              icon: _isSaving
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.check_rounded, size: 16),
              label: Text(_isSaving ? 'Saving…' : 'Save', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              style: TextButton.styleFrom(
                backgroundColor: _teal, foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _teal))
          : RefreshIndicator(
              onRefresh: _fetchProfile,
              color: _teal,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _buildAvatarSection(),
                  const SizedBox(height: 20),
                  _buildBasicInfoCard(),
                  const SizedBox(height: 16),
                  _buildCredentialsCard(),
                  const SizedBox(height: 16),
                  _buildAboutCard(),
                  const SizedBox(height: 32),
                ]),
              ),
            ),
    );
  }

  // ── Avatar ──
  Widget _buildAvatarSection() {
    Widget avatar;
    if (_profileImageFile != null) {
      avatar = Image.file(File(_profileImageFile!.path), fit: BoxFit.cover);
    } else if (_existingProfileImage.isNotEmpty) {
      avatar = Image.network(_fullImageUrl(_existingProfileImage), fit: BoxFit.cover, errorBuilder: (ctx, err, trace) => _avatarPlaceholder());
    } else {
      avatar = _avatarPlaceholder();
    }

    return Center(
      child: Column(children: [
        Stack(children: [
          Container(
            width: 110, height: 110,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 4),
              boxShadow: [BoxShadow(color: _teal.withValues(alpha: 0.2), blurRadius: 16, offset: const Offset(0, 6))],
            ),
            child: ClipOval(child: avatar),
          ),
          Positioned(
            bottom: 0, right: 0,
            child: InkWell(
              onTap: _pickProfileImage,
              borderRadius: BorderRadius.circular(20),
              child: Container(
                width: 34, height: 34,
                decoration: BoxDecoration(color: _teal, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                child: const Icon(Icons.camera_alt_rounded, color: Colors.white, size: 16),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        Text(
          _nameCtrl.text.isNotEmpty ? _nameCtrl.text : 'Your Name',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: _slateDark),
        ),
        const SizedBox(height: 4),
        const Text('TRAINER PROFILE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: _teal, letterSpacing: 1.5)),
      ]),
    );
  }

  Widget _avatarPlaceholder() => Container(
    color: _tealLight,
    child: const Center(child: Icon(Icons.person_rounded, size: 52, color: _teal)),
  );

  // ── Basic Info Card ──
  Widget _buildBasicInfoCard() {
    return _card(
      icon: Icons.person_rounded,
      iconBg: _tealLight,
      iconColor: _teal,
      title: 'Basic Information',
      child: Column(children: [
        _inputField('Full Name', _nameCtrl, hint: 'Enter your name'),
        const SizedBox(height: 14),
        _inputField('Email Address', _emailCtrl, hint: 'email@example.com', keyboardType: TextInputType.emailAddress),
        const SizedBox(height: 14),
        _inputField('Phone Number', _phoneCtrl, hint: '+91 98765 43210', keyboardType: TextInputType.phone),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: _inputField('Age', _ageCtrl, hint: 'Age', keyboardType: TextInputType.number)),
          const SizedBox(width: 12),
          Expanded(child: _genderPicker()),
        ]),
      ]),
    );
  }

  // ── Credentials Card ──
  Widget _buildCredentialsCard() {
    return _card(
      icon: Icons.military_tech_rounded,
      iconBg: const Color(0xFFfff7ed),
      iconColor: const Color(0xFFf97316),
      title: 'Credentials',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _inputField('Experience (Years)', _experienceCtrl, hint: 'Years of experience', keyboardType: TextInputType.number),
        const SizedBox(height: 18),

        // Specializations
        const Text('SPECIALIZATIONS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: _slateGrey, letterSpacing: 0.8)),
        const SizedBox(height: 8),
        if (_specializations.isNotEmpty) ...[
          Wrap(
            spacing: 8, runSpacing: 6,
            children: List.generate(_specializations.length, (i) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(color: _tealLight, borderRadius: BorderRadius.circular(20), border: Border.all(color: _teal.withValues(alpha: 0.2))),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(_specializations[i], style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: _teal)),
                const SizedBox(width: 6),
                InkWell(
                  onTap: () => _removeSpecialization(i),
                  child: const Icon(Icons.close_rounded, size: 12, color: _teal),
                ),
              ]),
            )),
          ),
          const SizedBox(height: 8),
        ],
        Row(children: [
          Expanded(
            child: TextField(
              controller: _newSpecCtrl,
              style: const TextStyle(fontSize: 13, color: _slateDark),
              decoration: InputDecoration(
                hintText: 'Add specialization...',
                hintStyle: const TextStyle(fontSize: 12, color: Color(0xFFa3b3c7)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _borderCol)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _borderCol)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _teal)),
                filled: true, fillColor: const Color(0xFFf8fafc),
              ),
              onSubmitted: (_) => _addSpecialization(),
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            onTap: _addSpecialization,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 40, height: 40,
              decoration: BoxDecoration(color: const Color(0xFFf1f5f9), borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.add_rounded, color: _slateGrey, size: 20),
            ),
          ),
        ]),
        const SizedBox(height: 20),

        // Certifications
        const Text('CERTIFICATIONS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: _slateGrey, letterSpacing: 0.8)),
        const SizedBox(height: 8),
        ..._certifications.asMap().entries.map((entry) => _buildCertRow(entry.key, entry.value)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _newCertCtrl,
              style: const TextStyle(fontSize: 13, color: _slateDark),
              decoration: InputDecoration(
                hintText: 'Add certification...',
                hintStyle: const TextStyle(fontSize: 12, color: Color(0xFFa3b3c7)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _borderCol)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _borderCol)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _teal)),
                filled: true, fillColor: const Color(0xFFf8fafc),
              ),
              onSubmitted: (_) => _addCertification(),
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            onTap: _addCertification,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 40, height: 40,
              decoration: BoxDecoration(color: const Color(0xFFf1f5f9), borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.add_rounded, color: _slateGrey, size: 20),
            ),
          ),
        ]),
      ]),
    );
  }

  Widget _buildCertRow(int index, Map<String, dynamic> cert) {
    final photoFile = _certPhotoFiles[index];
    final existingPhoto = cert['photo']?.toString() ?? '';
    final hasPhoto = photoFile != null || existingPhoto.isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderCol),
      ),
      child: Row(children: [
        // Photo thumbnail
        InkWell(
          onTap: () => _pickCertPhoto(index),
          borderRadius: BorderRadius.circular(10),
          child: Container(
            width: 52, height: 52,
            decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _borderCol),
            ),
            child: hasPhoto
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: photoFile != null
                        ? Image.file(File(photoFile.path), fit: BoxFit.cover)
                        : Image.network(_fullImageUrl(existingPhoto), fit: BoxFit.cover, errorBuilder: (ctx, err, trace) => const Icon(Icons.image_rounded, color: Color(0xFFcbd5e1), size: 22)),
                  )
                : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    const Icon(Icons.camera_alt_rounded, size: 18, color: _teal),
                    Text('Upload', style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: _teal.withValues(alpha: 0.8))),
                  ]),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(cert['name']?.toString() ?? '', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: _slateDark)),
        ),
        InkWell(
          onTap: () => _removeCertification(index),
          borderRadius: BorderRadius.circular(8),
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(color: const Color(0xFFfef2f2), borderRadius: BorderRadius.circular(8)),
            child: const Icon(Icons.delete_outline_rounded, size: 16, color: Color(0xFFe11d48)),
          ),
        ),
      ]),
    );
  }

  // ── About Card ──
  Widget _buildAboutCard() {
    return _card(
      icon: Icons.description_rounded,
      iconBg: const Color(0xFFfaf5ff),
      iconColor: const Color(0xFF9333ea),
      title: 'About Me',
      child: TextField(
        controller: _descriptionCtrl,
        maxLines: 5,
        style: const TextStyle(fontSize: 13, color: _slateDark),
        decoration: InputDecoration(
          hintText: 'Tell us about your coaching philosophy...',
          hintStyle: const TextStyle(fontSize: 12, color: Color(0xFFa3b3c7)),
          contentPadding: const EdgeInsets.all(14),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _borderCol)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _borderCol)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _teal)),
          filled: true, fillColor: Colors.white,
        ),
      ),
    );
  }

  // ── Helpers ──
  Widget _card({required IconData icon, required Color iconBg, required Color iconColor, required String title, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white, borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _borderCol),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 8, offset: const Offset(0, 3))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 36, height: 36,
            decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, color: iconColor, size: 18),
          ),
          const SizedBox(width: 12),
          Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: _slateDark)),
        ]),
        const SizedBox(height: 16),
        child,
      ]),
    );
  }

  Widget _inputField(String label, TextEditingController ctrl, {String hint = '', TextInputType? keyboardType}) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: _slateGrey, letterSpacing: 0.8)),
      const SizedBox(height: 6),
      TextField(
        controller: ctrl,
        keyboardType: keyboardType,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _slateDark),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(fontSize: 12, color: Color(0xFFa3b3c7)),
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _borderCol)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _borderCol)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _teal)),
          filled: true, fillColor: Colors.white,
        ),
      ),
    ]);
  }

  Widget _genderPicker() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('GENDER', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: _slateGrey, letterSpacing: 0.8)),
      const SizedBox(height: 6),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _borderCol),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: _gender.isEmpty ? null : _gender,
            hint: const Text('Select', style: TextStyle(fontSize: 12, color: Color(0xFFa3b3c7))),
            isExpanded: true,
            icon: const Icon(Icons.arrow_drop_down_rounded, color: _teal),
            style: const TextStyle(color: _slateDark, fontSize: 13, fontWeight: FontWeight.w600),
            onChanged: (v) => setState(() => _gender = v ?? ''),
            items: ['Male', 'Female', 'Other'].map((g) => DropdownMenuItem(value: g, child: Text(g))).toList(),
          ),
        ),
      ),
    ]);
  }
}
