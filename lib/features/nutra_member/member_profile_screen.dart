import 'package:nutraite/core/brand/brand.dart';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/constants/api_constants.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/providers/text_scale_provider.dart';
import '../../core/services/api_service.dart';
import 'member_navigation.dart';

typedef ProfileFetcher = Future<Map<String, dynamic>?> Function();
typedef ProfileSaver = Future<bool> Function(Map<String, dynamic> payload);
typedef PhoneDialer = Future<void> Function(Uri uri);
typedef ImagePickerCallback = Future<XFile?> Function(ImageSource source);
typedef ProfilePhotoUploader = Future<String?> Function(XFile file);

class MemberProfileScreen extends StatefulWidget {
  final Map<String, dynamic>? initialProfile;
  final bool autoFetch;
  final ProfileFetcher? onFetchProfile;
  final ProfileSaver? onSaveProfile;
  final PhoneDialer? onCallNumber;
  final ImagePickerCallback? onPickImage;
  final ProfilePhotoUploader? onUploadPhoto;

  const MemberProfileScreen({
    super.key,
    this.initialProfile,
    this.autoFetch = true,
    this.onFetchProfile,
    this.onSaveProfile,
    this.onCallNumber,
    this.onPickImage,
    this.onUploadPhoto,
  });

  @override
  State<MemberProfileScreen> createState() => _MemberProfileScreenState();
}

class _MemberProfileScreenState extends State<MemberProfileScreen> {
  bool _isLoading = true;
  bool _isEditing = false;
  bool _isSaving = false;
  bool _isUploadingPhoto = false;
  Uint8List? _localPhotoBytes;
  XFile? _pendingPhotoFile;
  bool _pendingRemovePhoto = false;
  Map<String, dynamic>? _profile;
  String _error = '';
  double _textScaleChoice = 1.0;

  // Clinic Theme Palette
  static const Color _forestGreen = Color(BrandHex.primary);
  static const Color _warmIvory = Color(0xFFF7F8F1);
  static const Color _darkGreenText = Color(BrandHex.ink);
  static const Color _mutedText = Color(BrandHex.inkMuted);
  static const Color _paleSageCard = Color(BrandHex.tint1);
  static const Color _paleSageBorder = Color(BrandHex.tint8);
  static const Color _cardBorder = Color(BrandHex.tint10);
  static const Color _dividerColor = Color(BrandHex.tint9);
  static const Color _tileIconBg = Color(BrandHex.tint1);

  // Health overview accents
  static const Color _limeBg = Color(BrandHex.tintLeaf);
  static const Color _limeBorder = Color(BrandHex.tintStrong);
  static const Color _limeAccent = Color(0xFF65A30D);
  static const Color _limeIconBg = Color(BrandHex.tintFresh);

  static const Color _mintBg = Color(BrandHex.tint9);
  static const Color _mintBorder = Color(BrandHex.tint2);
  static const Color _mintAccent = Color(BrandHex.staffBright);
  static const Color _mintIconBg = Color(BrandHex.tint10);

  static const Color _peachBg = Color(0xFFFEEEE6);
  static const Color _peachBorder = Color(0xFFFAD1BE);
  static const Color _peachAccent = Color(0xFFF97316);
  static const Color _peachIconBg = Color(0xFFFDE0D2);

  static const Color _amberBg = Color(0xFFFEF6E4);
  static const Color _amberBorder = Color(0xFFF7DDA8);
  static const Color _amberAccent = Color(0xFFF59E0B);
  static const Color _amberIconBg = Color(0xFFFDEBC4);

  static const Color _coralBg = Color(0xFFFDECE9);
  static const Color _coralBorder = Color(0xFFF8C7BD);
  static const Color _coralAccent = Color(0xFFE8604C);
  static const Color _coralIconBg = Color(0xFFFAD6CE);
  static const Color _coralIconColor = Color(0xFFB91C1C);

  // Edit form controllers
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _weightCtrl = TextEditingController();
  final _heightCtrl = TextEditingController();
  final _ageCtrl = TextEditingController();
  final _fitnessGoalCtrl = TextEditingController();
  final _medicalCtrl = TextEditingController();
  final _emergencyNameCtrl = TextEditingController();
  final _emergencyPhoneCtrl = TextEditingController();
  String _selectedGender = 'Male';

  @override
  void initState() {
    super.initState();
    _loadTextScaleChoice();
    if (widget.initialProfile != null) {
      _profile = Map<String, dynamic>.from(widget.initialProfile!);
      _populateControllers(_profile!);
      _isLoading = false;
    }
    if (widget.autoFetch) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fetchProfile());
    }
  }

  Future<void> _loadTextScaleChoice() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final val = prefs.getDouble('nutra_member_text_scale') ?? 1.0;
      if (mounted) {
        setState(() => _textScaleChoice = val);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _weightCtrl.dispose();
    _heightCtrl.dispose();
    _ageCtrl.dispose();
    _fitnessGoalCtrl.dispose();
    _medicalCtrl.dispose();
    _emergencyNameCtrl.dispose();
    _emergencyPhoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchProfile() async {
    if (!mounted) return;
    setState(() {
      if (_profile == null) _isLoading = true;
      _error = '';
    });
    try {
      if (widget.onFetchProfile != null) {
        final data = await widget.onFetchProfile!();
        if (!mounted) return;
        if (data != null) {
          setState(() {
            _profile = data;
            if (MemberAvatarHelper.extractRawPhoto(data) != null) {
              _localPhotoBytes = null;
            }
          });
          _populateControllers(data);
          _syncAuthCache(data);
        } else {
          setState(() => _error = 'Failed to load profile.');
        }
        return;
      }

      final res = await ApiService.get(ApiConstants.nutraMemberProfile);
      if (!mounted) return;
      if (res.data['success'] == true && res.data['data'] is Map) {
        final data = Map<String, dynamic>.from(res.data['data'] as Map);
        setState(() {
          _profile = data;
          if (MemberAvatarHelper.extractRawPhoto(data) != null) {
            _localPhotoBytes = null;
          }
        });
        _populateControllers(data);
        _syncAuthCache(data);
      } else if (_profile == null) {
        setState(() => _error = 'Failed to load profile.');
      }
    } catch (_) {
      if (mounted && _profile == null) {
        setState(() => _error = 'Could not connect. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _populateControllers(Map<String, dynamic> d) {
    _nameCtrl.text = _cleanString(d['name'] ?? d['fullName']) ?? '';
    _emailCtrl.text = _cleanString(d['email']) ?? '';
    _phoneCtrl.text = _cleanString(d['phone'] ?? d['mobileNumber']) ?? '';
    _weightCtrl.text = _cleanString(d['weight']) ?? '';
    _heightCtrl.text = _cleanString(d['height']) ?? '';
    _ageCtrl.text = _cleanString(d['age']) ?? '';
    _fitnessGoalCtrl.text = _cleanString(d['fitnessGoal']) ?? '';
    _medicalCtrl.text =
        _cleanString(d['medicalConditions'] ?? d['healthNotes']) ?? '';
    _emergencyNameCtrl.text = _cleanString(d['emergencyContactPerson']) ?? '';
    _emergencyPhoneCtrl.text = _cleanString(d['emergencyContactNumber']) ?? '';
    final g = _cleanString(d['gender']);
    _selectedGender = (g == 'Male' || g == 'Female' || g == 'Other')
        ? g!
        : 'Male';
  }

  void _syncAuthCache(
    Map<String, dynamic> data, {
    bool bumpAvatarVersion = false,
  }) {
    try {
      context.read<AuthProvider>().updateMemberProfileCache(
        data,
        bumpAvatarVersion: bumpAvatarVersion,
      );
    } catch (_) {}
  }

  void _evictCachedPhoto(String? rawUrl) {
    final baseResolved = MemberAvatarHelper.resolvePhotoUrl(rawUrl);
    if (baseResolved != null) {
      PaintingBinding.instance.imageCache.evict(NetworkImage(baseResolved));
    }
    try {
      final ver = context.read<AuthProvider>().avatarVersion;
      final versioned = MemberAvatarHelper.resolvePhotoUrl(
        rawUrl,
        cacheVersion: ver,
      );
      if (versioned != null) {
        PaintingBinding.instance.imageCache.evict(NetworkImage(versioned));
      }
    } catch (_) {}
  }

  Future<void> _saveProfile() async {
    setState(() => _isSaving = true);
    try {
      final bool photoChanged =
          _pendingPhotoFile != null || _pendingRemovePhoto;
      final String? previousRawPhoto = MemberAvatarHelper.extractRawPhoto(
        _profile,
      );

      final payload = <String, dynamic>{
        'name': _nameCtrl.text.trim(),
        'phone': _phoneCtrl.text.trim(),
        'weight': _weightCtrl.text.trim(),
        'height': _heightCtrl.text.trim(),
        'age': _ageCtrl.text.trim(),
        'gender': _selectedGender,
        'fitnessGoal': _fitnessGoalCtrl.text.trim(),
        'medicalConditions': _medicalCtrl.text.trim(),
        'emergencyContactPerson': _emergencyNameCtrl.text.trim(),
        'emergencyContactNumber': _emergencyPhoneCtrl.text.trim(),
      };

      String? uploadedUrl;
      bool savedViaMultipartFallback = false;

      if (_pendingPhotoFile != null) {
        if (widget.onUploadPhoto != null) {
          uploadedUrl = await widget.onUploadPhoto!(_pendingPhotoFile!);
        } else {
          uploadedUrl = await _uploadPhotoFileOnly(_pendingPhotoFile!);
          if (uploadedUrl == null || uploadedUrl.isEmpty) {
            final multipartRes = await _putProfileMultipart(
              payload: payload,
              file: _pendingPhotoFile!,
            );
            if (multipartRes != null) {
              uploadedUrl = multipartRes;
              savedViaMultipartFallback = true;
            }
          }
        }
        if (uploadedUrl == null || uploadedUrl.isEmpty) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Failed to upload photo. Please try again.'),
              backgroundColor: Colors.red,
            ),
          );
          return;
        }
        payload['profilePicture'] = uploadedUrl;
      } else if (_pendingRemovePhoto) {
        payload['profilePicture'] = '';
      } else if (previousRawPhoto != null && previousRawPhoto.isNotEmpty) {
        payload['profilePicture'] = previousRawPhoto;
      }

      bool success = savedViaMultipartFallback;
      String? serverError;
      if (!savedViaMultipartFallback) {
        if (widget.onSaveProfile != null) {
          success = await widget.onSaveProfile!(payload);
        } else {
          final res = await ApiService.put(
            ApiConstants.nutraMemberProfile,
            data: payload,
          );
          success = res.data['success'] == true;
          serverError = res.data['message']?.toString();
        }
      }

      if (!mounted) return;
      if (success) {
        _evictCachedPhoto(previousRawPhoto);
        _evictCachedPhoto(uploadedUrl);
        setState(() {
          _pendingPhotoFile = null;
          _pendingRemovePhoto = false;
          _localPhotoBytes = null;
          if (_profile != null && payload.containsKey('profilePicture')) {
            final pic = payload['profilePicture']?.toString() ?? '';
            _profile!['profilePicture'] = pic.isEmpty ? null : pic;
            if (pic.isEmpty) {
              _profile!['profilePhoto'] = null;
              _profile!['avatar'] = null;
              _profile!['image'] = null;
            }
          }
        });
        _syncAuthCache(_profile ?? payload, bumpAvatarVersion: photoChanged);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Profile updated successfully!'),
              backgroundColor: _forestGreen,
            ),
          );
        if (widget.onFetchProfile != null || widget.onSaveProfile == null) {
          await _fetchProfile();
        }
        if (mounted) setState(() => _isEditing = false);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(serverError ?? 'Update failed. Please try again.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Error saving profile. Please try again.'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _cancelEditing() {
    if (_profile != null) {
      _populateControllers(_profile!);
    }
    setState(() {
      _pendingPhotoFile = null;
      _pendingRemovePhoto = false;
      _localPhotoBytes = null;
      _isEditing = false;
    });
  }

  Future<void> _launchPhoneDialer(String phone) async {
    final cleaned = phone.trim();
    if (cleaned.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: cleaned);
    try {
      if (widget.onCallNumber != null) {
        await widget.onCallNumber!(uri);
      } else {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open phone dialer.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // ── Profile Photo Actions & Upload ───────────────────────────────────────

  void _showPhotoOptions() {
    final hasCurrentPhoto =
        !_pendingRemovePhoto &&
        (_localPhotoBytes != null ||
            MemberAvatarHelper.extractRawPhoto(_profile) != null);

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetCtx) {
        return Container(
          decoration: const BoxDecoration(
            color: _warmIvory,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 44,
                    height: 4,
                    decoration: BoxDecoration(
                      color: _paleSageBorder,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: _paleSageCard,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.photo_camera_rounded,
                        color: _forestGreen,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Profile Photo',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: _darkGreenText,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Take a photo or upload from gallery',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: _mutedText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: _mutedText),
                      onPressed: () => Navigator.pop(sheetCtx),
                      tooltip: 'Close',
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                _photoActionTile(
                  icon: Icons.camera_alt_rounded,
                  iconBg: _mintBg,
                  iconColor: _forestGreen,
                  title: 'Take Photo',
                  subtitle: 'Use camera to click a new photo',
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    _pickAndUploadPhoto(ImageSource.camera);
                  },
                ),
                const SizedBox(height: 10),
                _photoActionTile(
                  icon: Icons.photo_library_rounded,
                  iconBg: _limeBg,
                  iconColor: _forestGreen,
                  title: 'Upload Photo',
                  subtitle: 'Choose an existing photo from gallery',
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    _pickAndUploadPhoto(ImageSource.gallery);
                  },
                ),
                if (hasCurrentPhoto) ...[
                  const SizedBox(height: 10),
                  _photoActionTile(
                    icon: Icons.delete_outline_rounded,
                    iconBg: _coralBg,
                    iconColor: _coralIconColor,
                    title: 'Remove Photo',
                    subtitle: 'Reset to default initial avatar',
                    isDestructive: true,
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      _removePhoto();
                    },
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _photoActionTile({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    bool isDestructive = false,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDestructive ? _coralBorder : _cardBorder,
              width: 1.1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(child: Icon(icon, color: iconColor, size: 22)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: isDestructive ? _coralIconColor : _darkGreenText,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(fontSize: 12.5, color: _mutedText),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: isDestructive ? _coralIconColor : _mutedText,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickAndUploadPhoto(ImageSource source) async {
    try {
      final XFile? picked = widget.onPickImage != null
          ? await widget.onPickImage!(source)
          : await ImagePicker().pickImage(
              source: source,
              imageQuality: 85,
              maxWidth: 1024,
              maxHeight: 1024,
            );
      if (picked == null) return;

      final bytes = await picked.readAsBytes();
      if (!mounted) return;

      // In Edit Profile mode, show local preview immediately and wait for Save.
      if (_isEditing) {
        setState(() {
          _localPhotoBytes = bytes;
          _pendingPhotoFile = picked;
          _pendingRemovePhoto = false;
        });
        return;
      }

      // In My Profile view mode, upload and assign immediately.
      setState(() {
        _localPhotoBytes = bytes;
        _isUploadingPhoto = true;
      });

      final String? previousRawPhoto = MemberAvatarHelper.extractRawPhoto(
        _profile,
      );
      String? uploadedUrl;
      if (widget.onUploadPhoto != null) {
        uploadedUrl = await widget.onUploadPhoto!(picked);
      } else {
        uploadedUrl = await _uploadPhoto(picked);
      }

      if (!mounted) return;
      if (uploadedUrl != null && uploadedUrl.isNotEmpty) {
        _evictCachedPhoto(previousRawPhoto);
        _evictCachedPhoto(uploadedUrl);
        setState(() {
          if (_profile != null) {
            _profile!['profilePicture'] = uploadedUrl;
          }
        });
        _syncAuthCache(
          _profile ?? {'profilePicture': uploadedUrl},
          bumpAvatarVersion: true,
        );
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profile photo updated successfully!'),
            backgroundColor: _forestGreen,
          ),
        );
        await _fetchProfile();
      } else {
        setState(() => _localPhotoBytes = null);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to upload photo. Please try again.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        if (!_isEditing) {
          setState(() => _localPhotoBytes = null);
        }
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to update photo. Please try again.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploadingPhoto = false);
    }
  }

  Future<String?> _uploadPhotoFileOnly(XFile picked) async {
    try {
      final multipart = picked.path.isNotEmpty
          ? await MultipartFile.fromFile(
              picked.path,
              filename: picked.name.isNotEmpty ? picked.name : 'profile.jpg',
            )
          : MultipartFile.fromBytes(
              await picked.readAsBytes(),
              filename: picked.name.isNotEmpty ? picked.name : 'profile.jpg',
            );
      final uploadData = FormData.fromMap({'files': multipart});
      final uploadRes = await ApiService.post(
        ApiConstants.fileUpload,
        data: uploadData,
      );
      if (uploadRes.data is Map && uploadRes.data['success'] == true) {
        final data = uploadRes.data;
        if (data['files'] is List && (data['files'] as List).isNotEmpty) {
          final first = data['files'][0];
          if (first is Map) {
            return (first['url'] ?? first['path'])?.toString();
          }
        }
        if (data['url'] != null) return data['url']?.toString();
        if (data['data'] is Map) {
          return (data['data']['url'] ?? data['data']['path'])?.toString();
        }
      }
    } catch (_) {}
    return null;
  }

  Future<String?> _putProfileMultipart({
    required Map<String, dynamic> payload,
    required XFile file,
  }) async {
    try {
      final multipart = file.path.isNotEmpty
          ? await MultipartFile.fromFile(
              file.path,
              filename: file.name.isNotEmpty ? file.name : 'profile.jpg',
            )
          : MultipartFile.fromBytes(
              await file.readAsBytes(),
              filename: file.name.isNotEmpty ? file.name : 'profile.jpg',
            );
      final formData = FormData.fromMap({
        ...payload,
        'profilePicture': multipart,
      });
      final res = await ApiService.put(
        ApiConstants.nutraMemberProfile,
        data: formData,
      );
      if (res.data is Map && res.data['success'] == true) {
        final data = res.data['data'];
        if (data is Map) {
          return MemberAvatarHelper.extractRawPhoto(
            Map<String, dynamic>.from(data),
          );
        }
      }
    } catch (_) {}
    return null;
  }

  Future<String?> _uploadPhoto(XFile picked) async {
    // 1. Try separate file upload + profile assignment (web contract)
    final fileUrl = await _uploadPhotoFileOnly(picked);
    if (fileUrl != null && fileUrl.isNotEmpty) {
      final assignRes = await ApiService.put(
        ApiConstants.nutraMemberProfile,
        data: {'profilePicture': fileUrl},
      );
      if (assignRes.data is Map && assignRes.data['success'] == true) {
        return fileUrl;
      }
      return null;
    }

    // 2. Fallback: multipart PUT directly to nutraMemberProfile
    return _putProfileMultipart(payload: const {}, file: picked);
  }

  Future<void> _removePhoto() async {
    if (_isEditing) {
      setState(() {
        _pendingRemovePhoto = true;
        _pendingPhotoFile = null;
        _localPhotoBytes = null;
      });
      return;
    }

    final previousRaw = MemberAvatarHelper.extractRawPhoto(_profile);
    setState(() {
      _localPhotoBytes = null;
      _isUploadingPhoto = true;
    });
    try {
      bool ok = true;
      if (widget.onSaveProfile != null) {
        ok = await widget.onSaveProfile!({'profilePicture': ''});
      } else {
        final res = await ApiService.put(
          ApiConstants.nutraMemberProfile,
          data: {'profilePicture': ''},
        );
        ok = res.data is Map ? res.data['success'] == true : true;
      }
      if (!ok) throw Exception('Remove failed');
      _evictCachedPhoto(previousRaw);
      if (_profile != null) {
        _profile!['profilePicture'] = null;
        _profile!['profilePhoto'] = null;
        _profile!['avatar'] = null;
        _profile!['image'] = null;
      }
      _syncAuthCache(
        _profile ?? {'profilePicture': null},
        bumpAvatarVersion: true,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profile photo removed'),
            backgroundColor: _forestGreen,
          ),
        );
      }
      await _fetchProfile();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to remove photo'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploadingPhoto = false);
    }
  }

  Widget _avatarWidget({
    required String? pictureUrl,
    required String initial,
    double size = 74,
  }) {
    return Semantics(
      button: true,
      label: 'Change profile photo',
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _isUploadingPhoto ? null : _showPhotoOptions,
              customBorder: const CircleBorder(),
              child: Container(
                width: size,
                height: size,
                decoration: const BoxDecoration(
                  color: _forestGreen,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _buildAvatarImage(pictureUrl, initial, size),
                    if (_isUploadingPhoto)
                      Container(
                        color: Colors.black45,
                        alignment: Alignment.center,
                        child: const SizedBox(
                          width: 26,
                          height: 26,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -2,
            right: -2,
            child: GestureDetector(
              onTap: _isUploadingPhoto ? null : _showPhotoOptions,
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: _forestGreen,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.18),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const Center(
                  child: Icon(
                    Icons.camera_alt_rounded,
                    size: 14,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAvatarImage(String? pictureUrl, String initial, double size) {
    if (_localPhotoBytes != null) {
      return Image.memory(
        _localPhotoBytes!,
        fit: BoxFit.cover,
        width: size,
        height: size,
        errorBuilder: (_, _, _) => _initialText(initial),
      );
    }
    if (pictureUrl != null && pictureUrl.isNotEmpty) {
      return Image.network(
        pictureUrl,
        fit: BoxFit.cover,
        width: size,
        height: size,
        errorBuilder: (_, _, _) => _initialText(initial),
      );
    }
    return _initialText(initial);
  }

  // ── Formatting Helpers ──────────────────────────────────────────────────

  String? _cleanString(dynamic raw) {
    if (raw == null) return null;
    final str = raw.toString().trim();
    if (str.isEmpty || str.toLowerCase() == 'null') return null;
    return str;
  }

  String _formatDate(dynamic raw) {
    final str = _cleanString(raw);
    if (str == null) return 'Not available';
    try {
      final d = DateTime.parse(str).toLocal();
      return DateFormat('d MMM yyyy').format(d);
    } catch (_) {
      return str;
    }
  }

  String _formatMetricNumber(dynamic raw) {
    final str = _cleanString(raw);
    if (str == null) return '';
    final numVal = double.tryParse(str);
    if (numVal == null || numVal <= 0) return '';
    return numVal.truncateToDouble() == numVal
        ? numVal.toInt().toString()
        : numVal.toStringAsFixed(1);
  }

  String _formatWeight(Map<String, dynamic> p) {
    final numStr = _formatMetricNumber(p['weight']);
    return numStr.isNotEmpty ? '$numStr kg' : 'Not set';
  }

  String _formatHeight(Map<String, dynamic> p) {
    final numStr = _formatMetricNumber(p['height']);
    return numStr.isNotEmpty ? '$numStr cm' : 'Not set';
  }

  String _formatBmi(Map<String, dynamic> p) {
    final explicitStr = _cleanString(p['bmi']);
    if (explicitStr != null) {
      final val = double.tryParse(explicitStr);
      if (val != null && val > 0) {
        return val.toStringAsFixed(1);
      }
    }
    final weight = double.tryParse(_cleanString(p['weight']) ?? '');
    final heightCm = double.tryParse(_cleanString(p['height']) ?? '');
    if (weight != null && weight > 0 && heightCm != null && heightCm > 0) {
      final heightM = heightCm / 100.0;
      final bmi = weight / (heightM * heightM);
      return bmi.toStringAsFixed(1);
    }
    return 'Not set';
  }

  String _formatAge(Map<String, dynamic> p) {
    final raw = p['age'];
    if (raw == null) return 'Not set';
    final str = raw.toString().trim();
    if (str.isEmpty || str.toLowerCase() == 'null') return 'Not set';
    final parsedNum = num.tryParse(str);
    if (parsedNum != null) {
      if (parsedNum < 0) return 'Not set';
      // Preserve a verified age of 0 explicitly
      return parsedNum.truncateToDouble() == parsedNum
          ? parsedNum.toInt().toString()
          : parsedNum.toString();
    }
    return str;
  }

  String _extractPlanName(dynamic raw) {
    if (raw is Map) {
      return _cleanString(raw['name'] ?? raw['planName'] ?? raw['title']) ??
          'Not assigned';
    }
    return _cleanString(raw) ?? 'Not assigned';
  }

  String _extractCoachName(dynamic raw) {
    if (raw is Map) {
      return _cleanString(raw['name'] ?? raw['fullName']) ?? 'Unassigned';
    }
    return _cleanString(raw) ?? 'Unassigned';
  }

  String _formatStatus(dynamic raw) {
    final str = _cleanString(raw);
    if (str == null) return 'Active';
    return str[0].toUpperCase() + str.substring(1);
  }

  bool _isStatusActive(String status) {
    final lower = status.toLowerCase();
    return lower == 'active' || lower == 'verified';
  }

  // ── Build ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final bool globalActive = GlobalTextScaleScope.isActive(context);
    final phoneScale = MediaQuery.textScalerOf(context).scale(1.0);
    final effectiveScale = globalActive
        ? phoneScale
        : phoneScale * _textScaleChoice;

    final Widget scaffold = Scaffold(
      backgroundColor: _warmIvory,
      drawer: const NutraMemberDrawer(currentRoute: 'Profile'),
      body: _buildBody(effectiveScale),
    );
    if (globalActive) return scaffold;

    return MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(effectiveScale)),
      child: scaffold,
    );
  }

  Widget _buildBody(double effectiveScale) {
    if (_isLoading) {
      return CustomScrollView(
        slivers: [
          _buildPinnedAppBar(),
          const SliverFillRemaining(
            child: Center(
              child: CircularProgressIndicator(color: _forestGreen),
            ),
          ),
        ],
      );
    }

    if (_error.isNotEmpty) {
      return CustomScrollView(
        slivers: [
          _buildPinnedAppBar(),
          SliverFillRemaining(child: _buildError()),
        ],
      );
    }

    if (_isEditing) {
      return CustomScrollView(
        slivers: [
          _buildPinnedAppBar(),
          SliverToBoxAdapter(child: _buildEditForm(effectiveScale)),
        ],
      );
    }

    return RefreshIndicator(
      color: _forestGreen,
      backgroundColor: Colors.white,
      onRefresh: _fetchProfile,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          _buildPinnedAppBar(),
          SliverToBoxAdapter(
            child: _profile == null
                ? _buildError()
                : _buildProfileContent(_profile!, effectiveScale),
          ),
        ],
      ),
    );
  }

  Widget _buildPinnedAppBar() {
    return SliverAppBar(
      backgroundColor: _forestGreen,
      foregroundColor: Colors.white,
      pinned: true,
      elevation: 0,
      toolbarHeight: 64,
      automaticallyImplyLeading: false,
      titleSpacing: 0,
      title: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            if (_isEditing)
              _appBarIconButton(
                icon: Icons.arrow_back_rounded,
                tooltip: 'Cancel',
                onTap: _cancelEditing,
              )
            else
              Builder(
                builder: (ctx) => _appBarIconButton(
                  icon: Icons.menu_rounded,
                  tooltip: 'Menu',
                  onTap: () => Scaffold.of(ctx).openDrawer(),
                ),
              ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                _isEditing ? 'Edit Profile' : 'My Profile',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (!_isEditing && _profile != null)
              _appBarEditButton(onTap: () => setState(() => _isEditing = true)),
            if (_isEditing) ...[
              _appBarTextAction(
                label: 'Cancel',
                onTap: _isSaving ? null : _cancelEditing,
              ),
              const SizedBox(width: 4),
              _appBarSaveButton(),
            ],
          ],
        ),
      ),
    );
  }

  Widget _appBarIconButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Center(child: Icon(icon, color: Colors.white, size: 25)),
          ),
        ),
      ),
    );
  }

  Widget _appBarEditButton({required VoidCallback onTap}) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.78),
                  width: 1.3,
                ),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.edit_rounded, size: 17, color: Colors.white),
                  SizedBox(width: 6),
                  Text(
                    'Edit',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _appBarTextAction({
    required String label,
    required VoidCallback? onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                label,
                style: TextStyle(
                  color: Colors.white.withValues(
                    alpha: onTap == null ? 0.5 : 0.92,
                  ),
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _appBarSaveButton() {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _isSaving ? null : _saveProfile,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
              ),
              child: _isSaving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: _forestGreen,
                      ),
                    )
                  : const Text(
                      'Save',
                      style: TextStyle(
                        color: _forestGreen,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildError() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: _coralIconColor,
              size: 48,
            ),
            const SizedBox(height: 12),
            Text(
              _error.isNotEmpty ? _error : 'Profile unavailable.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: _mutedText, fontSize: 15),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 48,
              child: ElevatedButton(
                onPressed: _fetchProfile,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _forestGreen,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text(
                  'Retry',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────── PROFILE VIEW ───────────────────────────

  Widget _buildProfileContent(Map<String, dynamic> p, double effectiveScale) {
    final fullName = _cleanString(p['name'] ?? p['fullName']) ?? 'Member';
    final statusStr = _formatStatus(p['status']);
    final email = _cleanString(p['email']) ?? 'Not added';
    final phone = _cleanString(p['phone'] ?? p['mobileNumber']);

    final emergencyName =
        _cleanString(p['emergencyContactPerson']) ?? 'Not added';
    final emergencyPhone = _cleanString(p['emergencyContactNumber']);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Compact Pale-Sage Profile Header Card
          _profileHeaderCard(
            profile: p,
            fullName: fullName,
            status: statusStr,
            email: email,
            phone: phone,
          ),
          const SizedBox(height: 22),

          // 2. Health Overview (2-col Grid)
          const Text(
            'Health Overview',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: _darkGreenText,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 12),
          _healthOverviewGrid(p, effectiveScale),
          const SizedBox(height: 22),

          // 3. Nutrition Focus
          const Text(
            'Nutrition Focus',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: _darkGreenText,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 12),
          _accentDetailCard(
            rows: [
              _DetailRowData(
                icon: Icons.track_changes_rounded,
                label: 'Current goal',
                value: _cleanString(p['fitnessGoal']) ?? 'Not set',
              ),
              _DetailRowData(
                icon: Icons.assignment_outlined,
                label: 'Assigned plan',
                value: _extractPlanName(p['membershipPlan'] ?? p['planName']),
              ),
              _DetailRowData(
                icon: Icons.description_outlined,
                label: 'Health notes',
                value:
                    _cleanString(p['medicalConditions'] ?? p['healthNotes']) ??
                    'None recorded',
              ),
            ],
          ),
          const SizedBox(height: 22),

          // 4. Account Details
          const Text(
            'Account Details',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: _darkGreenText,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 12),
          _accentDetailCard(
            rows: [
              _DetailRowData(
                icon: Icons.calendar_today_outlined,
                label: 'Join date',
                value: _formatDate(p['joinDate']),
              ),
              _DetailRowData(
                icon: Icons.shield_outlined,
                label: 'Status',
                value: _cleanString(p['status']) != null
                    ? statusStr
                    : 'Not available',
                statusDotColor: _cleanString(p['status']) != null
                    ? (_isStatusActive(statusStr)
                          ? const Color(0xFF16A34A)
                          : const Color(0xFFD97706))
                    : null,
              ),
              _DetailRowData(
                icon: Icons.event_outlined,
                label: 'Expiry date',
                value: _formatDate(p['expiryDate']),
              ),
              _DetailRowData(
                icon: Icons.credit_card_outlined,
                label: 'Next due',
                value: _formatDate(p['nextPaymentDate']),
              ),
            ],
          ),
          const SizedBox(height: 22),

          // 5. Your Coaches
          const Text(
            'Your Coaches',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: _darkGreenText,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 12),
          _accentDetailCard(
            rows: [
              _DetailRowData(
                icon: Icons.person_outline_rounded,
                label: 'Primary coach',
                value: _extractCoachName(p['assignTrainer']),
              ),
              _DetailRowData(
                icon: Icons.group_outlined,
                label: 'Secondary coach',
                value: _extractCoachName(p['assignTrainer2']),
              ),
            ],
          ),
          const SizedBox(height: 22),

          // 6. Emergency Contact
          const Text(
            'Emergency Contact',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: _darkGreenText,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 12),
          _emergencyContactCard(
            contactName: emergencyName,
            contactPhone: emergencyPhone,
            effectiveScale: effectiveScale,
          ),
        ],
      ),
    );
  }

  Widget _profileHeaderCard({
    required Map<String, dynamic> profile,
    required String fullName,
    required String status,
    required String email,
    required String? phone,
  }) {
    final initial = fullName.substring(0, 1).toUpperCase();
    int avatarVersion = 0;
    try {
      avatarVersion = context.watch<AuthProvider>().avatarVersion;
    } catch (_) {}
    final pictureUrl = MemberAvatarHelper.resolvePhotoUrl(
      MemberAvatarHelper.extractRawPhoto(profile),
      cacheVersion: avatarVersion,
    );
    final bool isActive = _isStatusActive(status);

    return Container(
      decoration: BoxDecoration(
        color: _paleSageCard,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _paleSageBorder, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: _forestGreen.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _avatarWidget(pictureUrl: pictureUrl, initial: initial, size: 74),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fullName,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: _darkGreenText,
                        letterSpacing: -0.4,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(BrandHex.tintFresh),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: const Color(0xFFAADCA0),
                          width: 1.0,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: isActive
                                  ? const Color(0xFF16A34A)
                                  : const Color(0xFFD97706),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              status,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: _forestGreen,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _headerContactRow(
            icon: Icons.mail_outline_rounded,
            text: email,
            isMuted: false,
          ),
          const SizedBox(height: 8),
          _headerContactRow(
            icon: Icons.phone_outlined,
            text: phone ?? 'Phone not added',
            isMuted: phone == null,
          ),
        ],
      ),
    );
  }

  Widget _initialText(String initial) {
    return Center(
      child: Text(
        initial,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 32,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
      ),
    );
  }

  Widget _headerContactRow({
    required IconData icon,
    required String text,
    required bool isMuted,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 18, color: _forestGreen),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: isMuted ? _mutedText : _darkGreenText,
            ),
          ),
        ),
      ],
    );
  }

  Widget _healthOverviewGrid(Map<String, dynamic> p, double effectiveScale) {
    final bool singleCol = effectiveScale >= 1.45;
    final weightCard = _healthMetricCard(
      label: 'Weight',
      value: _formatWeight(p),
      icon: Icons.monitor_weight_outlined,
      bgColor: _limeBg,
      borderColor: _limeBorder,
      accentColor: _limeAccent,
      iconBgColor: _limeIconBg,
      iconColor: const Color(0xFF2F6B1E),
    );
    final heightCard = _healthMetricCard(
      label: 'Height',
      value: _formatHeight(p),
      icon: Icons.straighten_rounded,
      bgColor: _mintBg,
      borderColor: _mintBorder,
      accentColor: _mintAccent,
      iconBgColor: _mintIconBg,
      iconColor: const Color(BrandHex.staffDeep),
    );
    final bmiCard = _healthMetricCard(
      label: 'BMI',
      value: _formatBmi(p),
      icon: Icons.speed_rounded,
      bgColor: _peachBg,
      borderColor: _peachBorder,
      accentColor: _peachAccent,
      iconBgColor: _peachIconBg,
      iconColor: const Color(0xFFC2410C),
    );
    final ageCard = _healthMetricCard(
      label: 'Age',
      value: _formatAge(p),
      icon: Icons.calendar_today_outlined,
      bgColor: _amberBg,
      borderColor: _amberBorder,
      accentColor: _amberAccent,
      iconBgColor: _amberIconBg,
      iconColor: const Color(0xFFB45309),
    );

    if (singleCol) {
      return Column(
        children: [
          weightCard,
          const SizedBox(height: 10),
          heightCard,
          const SizedBox(height: 10),
          bmiCard,
          const SizedBox(height: 10),
          ageCard,
        ],
      );
    }

    return Column(
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: weightCard),
              const SizedBox(width: 12),
              Expanded(child: heightCard),
            ],
          ),
        ),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: bmiCard),
              const SizedBox(width: 12),
              Expanded(child: ageCard),
            ],
          ),
        ),
      ],
    );
  }

  Widget _healthMetricCard({
    required String label,
    required String value,
    required IconData icon,
    required Color bgColor,
    required Color borderColor,
    required Color accentColor,
    required Color iconBgColor,
    required Color iconColor,
  }) {
    return Container(
      constraints: const BoxConstraints(minHeight: 78),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1.2),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: Container(width: 4.5, color: accentColor),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: iconBgColor,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, size: 19, color: iconColor),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          label,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: _darkGreenText,
                            letterSpacing: -0.1,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          value,
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                            color: _darkGreenText,
                            letterSpacing: -0.4,
                            height: 1.15,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _accentDetailCard({required List<_DetailRowData> rows}) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _cardBorder, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: Container(width: 4.5, color: const Color(0xFF4ADE80)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Column(
                children: [
                  for (int i = 0; i < rows.length; i++) ...[
                    _detailRow(rows[i]),
                    if (i < rows.length - 1)
                      const Divider(
                        height: 1,
                        thickness: 1,
                        color: _dividerColor,
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(_DetailRowData row) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: _tileIconBg,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(row.icon, size: 18, color: _forestGreen),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 4,
            child: Text(
              row.label,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: _darkGreenText,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 5,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (row.statusDotColor != null) ...[
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: row.statusDotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    row.value,
                    textAlign: TextAlign.end,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: _darkGreenText,
                      height: 1.25,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _emergencyContactCard({
    required String contactName,
    required String? contactPhone,
    required double effectiveScale,
  }) {
    final bool hasPhone = contactPhone != null && contactPhone.isNotEmpty;
    final bool stackCallButton = hasPhone && effectiveScale >= 1.25;

    final infoColumn = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: _coralIconBg,
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(
            Icons.person_outline_rounded,
            size: 20,
            color: _coralIconColor,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                contactName,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: _darkGreenText,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Icon(
                      Icons.phone_outlined,
                      size: 16,
                      color: _darkGreenText,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      hasPhone ? contactPhone : 'No phone added',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: hasPhone ? _darkGreenText : _mutedText,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );

    final callButton = hasPhone
        ? Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => _launchPhoneDialer(contactPhone),
              borderRadius: BorderRadius.circular(12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: _forestGreen,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.call_rounded, color: Colors.white, size: 18),
                      SizedBox(width: 6),
                      Text(
                        'Call',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          )
        : null;

    return Container(
      decoration: BoxDecoration(
        color: _coralBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _coralBorder, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: _coralAccent.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: Container(width: 4.5, color: _coralAccent),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 14, 16),
              child: stackCallButton
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        infoColumn,
                        const SizedBox(height: 12),
                        Align(
                          alignment: Alignment.centerRight,
                          child: callButton!,
                        ),
                      ],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(child: infoColumn),
                        if (callButton != null) ...[
                          const SizedBox(width: 12),
                          callButton,
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────── EDIT FORM ───────────────────────────

  Widget _buildEditForm(double effectiveScale) {
    final bool stackMetrics = effectiveScale >= 1.25;
    final fullName =
        _cleanString(_profile?['name'] ?? _profile?['fullName']) ?? 'Member';
    final initial = fullName.isNotEmpty
        ? fullName.substring(0, 1).toUpperCase()
        : 'M';
    int avatarVersion = 0;
    try {
      avatarVersion = context.watch<AuthProvider>().avatarVersion;
    } catch (_) {}
    final pictureUrl = _pendingRemovePhoto
        ? null
        : MemberAvatarHelper.resolvePhotoUrl(
            MemberAvatarHelper.extractRawPhoto(_profile),
            cacheVersion: avatarVersion,
          );

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Column(
              children: [
                _avatarWidget(
                  pictureUrl: pictureUrl,
                  initial: initial,
                  size: 80,
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: _isUploadingPhoto ? null : _showPhotoOptions,
                  icon: const Icon(
                    Icons.camera_alt_rounded,
                    size: 16,
                    color: _forestGreen,
                  ),
                  label: const Text(
                    'Change photo',
                    style: TextStyle(
                      color: _forestGreen,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
          _formSection('Personal Information', [
            _formField('Full Name', _nameCtrl, Icons.person_outline),
            _formField(
              'Email',
              _emailCtrl,
              Icons.email_outlined,
              readOnly: true,
              hint: 'Email cannot be changed',
            ),
            _formField(
              'Phone / Mobile',
              _phoneCtrl,
              Icons.phone_outlined,
              keyboardType: TextInputType.phone,
            ),
            _formField(
              'Age',
              _ageCtrl,
              Icons.cake_outlined,
              keyboardType: TextInputType.number,
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Gender',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _darkGreenText,
                  ),
                ),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  initialValue: _selectedGender,
                  isExpanded: true,
                  decoration: _inputDeco('Select Gender'),
                  items: ['Male', 'Female', 'Other']
                      .map((g) => DropdownMenuItem(value: g, child: Text(g)))
                      .toList(),
                  onChanged: (v) =>
                      setState(() => _selectedGender = v ?? 'Male'),
                ),
              ],
            ),
          ]),
          _formSection(
            'Body Metrics',
            stackMetrics
                ? [
                    _formField(
                      'Weight (kg)',
                      _weightCtrl,
                      Icons.monitor_weight_outlined,
                      keyboardType: TextInputType.number,
                    ),
                    _formField(
                      'Height (cm)',
                      _heightCtrl,
                      Icons.height_rounded,
                      keyboardType: TextInputType.number,
                    ),
                  ]
                : [
                    Row(
                      children: [
                        Expanded(
                          child: _formField(
                            'Weight (kg)',
                            _weightCtrl,
                            Icons.monitor_weight_outlined,
                            keyboardType: TextInputType.number,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _formField(
                            'Height (cm)',
                            _heightCtrl,
                            Icons.height_rounded,
                            keyboardType: TextInputType.number,
                          ),
                        ),
                      ],
                    ),
                  ],
          ),
          _formSection('Fitness & Health', [
            _formField(
              'Fitness Goal',
              _fitnessGoalCtrl,
              Icons.track_changes_rounded,
            ),
            _formField(
              'Medical Conditions',
              _medicalCtrl,
              Icons.medical_information_outlined,
              maxLines: 3,
              hint: 'e.g. Diabetes, Hypertension...',
            ),
          ]),
          _formSection('Emergency Contact', [
            _formField(
              'Contact Person Name',
              _emergencyNameCtrl,
              Icons.emergency_outlined,
            ),
            _formField(
              'Contact Phone Number',
              _emergencyPhoneCtrl,
              Icons.phone_callback_outlined,
              keyboardType: TextInputType.phone,
            ),
          ]),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 50,
                  child: OutlinedButton(
                    onPressed: _isSaving ? null : _cancelEditing,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _forestGreen,
                      side: const BorderSide(color: _forestGreen, width: 1.3),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 50,
                  child: ElevatedButton(
                    onPressed: _isSaving ? null : _saveProfile,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _forestGreen,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      elevation: 0,
                    ),
                    child: _isSaving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Save Changes',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _formSection(String title, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10, top: 4),
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: _forestGreen,
              letterSpacing: -0.1,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _cardBorder, width: 1.2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: _addSpacing(children, 14),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _formField(
    String label,
    TextEditingController ctrl,
    IconData icon, {
    TextInputType keyboardType = TextInputType.text,
    int maxLines = 1,
    bool readOnly = false,
    String? hint,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: _darkGreenText,
          ),
        ),
        const SizedBox(height: 6),
        TextFormField(
          controller: ctrl,
          keyboardType: keyboardType,
          maxLines: maxLines,
          readOnly: readOnly,
          decoration: _inputDeco(
            hint ?? label,
          ).copyWith(prefixIcon: Icon(icon, size: 19, color: _forestGreen)),
          style: const TextStyle(fontSize: 14, color: _darkGreenText),
        ),
      ],
    );
  }

  InputDecoration _inputDeco(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
    filled: true,
    fillColor: _warmIvory,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _cardBorder),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _cardBorder),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _forestGreen, width: 1.5),
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
  );

  List<Widget> _addSpacing(List<Widget> widgets, double spacing) {
    final result = <Widget>[];
    for (int i = 0; i < widgets.length; i++) {
      result.add(widgets[i]);
      if (i < widgets.length - 1) result.add(SizedBox(height: spacing));
    }
    return result;
  }
}

class _DetailRowData {
  final IconData icon;
  final String label;
  final String value;
  final Color? statusDotColor;

  const _DetailRowData({
    required this.icon,
    required this.label,
    required this.value,
    this.statusDotColor,
  });
}
