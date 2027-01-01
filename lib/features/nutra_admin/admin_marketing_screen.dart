import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/constants/api_constants.dart';
import '../../core/services/api_service.dart';
import 'admin_navigation.dart';
import 'ui/admin_ui.dart';

class AdminMarketingScreen extends StatefulWidget {
  const AdminMarketingScreen({super.key});

  @override
  State<AdminMarketingScreen> createState() => _AdminMarketingScreenState();
}

class _AdminMarketingScreenState extends State<AdminMarketingScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  bool _isLoading = true;
  List<dynamic> _items = [];

  final List<String> _tabs = const [
    'Banners',
    'Transformations',
    'Social Links',
    'Testimonials',
    'Offers',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        _fetchData();
      } else if (mounted) {
        setState(() {});
      }
    });
    _fetchData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  String get _currentEndpoint {
    switch (_tabController.index) {
      case 0:
        return ApiConstants.nutraMarketingBanners;
      case 1:
        return ApiConstants.nutraMarketingTransformations;
      case 2:
        return ApiConstants.nutraMarketingSocial;
      case 3:
        return ApiConstants.nutraMarketingTestimonials;
      case 4:
        return ApiConstants.nutraMarketingOffers;
      default:
        return ApiConstants.nutraMarketingBanners;
    }
  }

  String get _fabLabel {
    switch (_tabController.index) {
      case 0:
        return 'Add Banner';
      case 1:
        return 'Add Transformation';
      case 2:
        return 'Add Social Link';
      case 3:
        return 'Add Testimonial';
      case 4:
        return 'Add Offer';
      default:
        return 'Add New';
    }
  }

  Future<void> _fetchData() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService.get(_currentEndpoint);
      if (res.data != null && res.data['success'] == true) {
        setState(() {
          _items = res.data['data'] ?? [];
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error loading data: $e'),
            backgroundColor: AdminTokens.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _deleteItem(String id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AdminTokens.border),
        ),
        title: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AdminTokens.errorSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.warning_amber_rounded,
                color: AdminTokens.error,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Confirm Delete',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AdminTokens.text,
                ),
              ),
            ),
          ],
        ),
        content: const Text(
          'Are you sure you want to delete this item? This action cannot be undone.',
          style: TextStyle(fontSize: 14, color: AdminTokens.sub, height: 1.4),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(c, false),
            style: adminSecondaryButtonStyle(foreground: AdminTokens.sub),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AdminTokens.error,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, AdminTokens.buttonHeight),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AdminTokens.fieldRadius),
              ),
            ),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() => _isLoading = true);
    try {
      await ApiService.delete('$_currentEndpoint/$id');
      await _fetchData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Deleted successfully'),
            backgroundColor: AdminTokens.olive,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error deleting: $e'),
            backgroundColor: AdminTokens.error,
          ),
        );
      }
      setState(() => _isLoading = false);
    }
  }

  void _showAddEditSheet({Map<String, dynamic>? item}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _MarketingFormSheet(
        tabIndex: _tabController.index,
        endpoint: _currentEndpoint,
        item: item,
        onSaved: _fetchData,
      ),
    );
  }

  void _showDetailSheet(Map<String, dynamic> item) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) =>
          _MarketingDetailSheet(tabIndex: _tabController.index, item: item),
    );
  }

  String _buildImageUrl(String? url) {
    if (url == null || url.isEmpty) return '';
    if (url.startsWith('http')) return url;
    return '${ApiConstants.imageBaseUrl}$url';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AdminTokens.background,
      drawer: const NutraAdminDrawer(currentRoute: 'Marketing & Promotions'),
      appBar: AdminHeader(
        title: 'Marketing & Promotion',
        onRefresh: _fetchData,
        tabs: adminTabBar(
          controller: _tabController,
          scrollable: true,
          tabs: _tabs.map((t) => Tab(text: t)).toList(),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AdminTokens.olive,
        foregroundColor: Colors.white,
        shape: const StadiumBorder(),
        onPressed: () => _showAddEditSheet(),
        icon: const Icon(Icons.add_rounded, size: 20),
        label: Text(
          _fabLabel,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AdminTokens.olive),
            )
          : _items.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 48,
                  ),
                  decoration: AdminTokens.cardDecoration(),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: AdminTokens.oliveSoft,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Icon(
                          Icons.campaign_outlined,
                          size: 28,
                          color: AdminTokens.olive,
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'No items found',
                        style: TextStyle(
                          color: AdminTokens.text,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Tap "$_fabLabel" to create your first item.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AdminTokens.sub,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          : RefreshIndicator(
              color: AdminTokens.olive,
              onRefresh: _fetchData,
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                itemCount: _items.length,
                itemBuilder: (context, index) {
                  final item = _items[index];
                  final title =
                      (item['title'] ??
                              item['memberName'] ??
                              item['platform'] ??
                              'Untitled')
                          .toString();
                  final desc =
                      (item['description'] ?? item['text'] ?? item['url'] ?? '')
                          .toString();
                  final isActive =
                      item['isActive'] ?? item['isVisible'] ?? true;
                  final imgUrl = _buildImageUrl(
                    (item['imageUrl'] ?? item['afterImageUrl'])?.toString(),
                  );

                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: AdminTokens.cardDecoration(),
                    clipBehavior: Clip.antiAlias,
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () => _showDetailSheet(
                          Map<String, dynamic>.from(item as Map),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 14, 6, 14),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (imgUrl.isNotEmpty) ...[
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    width: 58,
                                    height: 58,
                                    color: AdminTokens.background,
                                    child: Image.network(
                                      imgUrl,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => const Icon(
                                        Icons.broken_image_outlined,
                                        color: AdminTokens.muted,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                              ],
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            title,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 15.5,
                                              color: AdminTokens.text,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 9,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: isActive == true
                                                ? AdminTokens.successSoft
                                                : AdminTokens.errorSoft,
                                            borderRadius: BorderRadius.circular(
                                              20,
                                            ),
                                          ),
                                          child: Text(
                                            isActive == true
                                                ? 'Active'
                                                : 'Inactive',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: isActive == true
                                                  ? AdminTokens.success
                                                  : AdminTokens.error,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (desc.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        desc,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          color: AdminTokens.sub,
                                          height: 1.35,
                                        ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                    if (item['rating'] != null ||
                                        (_tabController.index == 4 &&
                                            item['discountValue'] != null) ||
                                        (_tabController.index == 1 &&
                                            (item['weightLoss'] != null ||
                                                item['duration'] != null))) ...[
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 10,
                                        runSpacing: 6,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          if (item['rating'] != null)
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(
                                                  Icons.star_rounded,
                                                  size: 14,
                                                  color: AdminTokens.warning,
                                                ),
                                                const SizedBox(width: 3),
                                                Text(
                                                  '${item['rating']}/5',
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w700,
                                                    color: AdminTokens.text,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          if (_tabController.index == 4 &&
                                              item['discountValue'] != null)
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 2,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: AdminTokens.warningSoft,
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                '${item['discountValue']}${item['discountType'] == 'Percentage' ? '%' : '₹'} OFF',
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  color: AdminTokens.warning,
                                                ),
                                              ),
                                            ),
                                          if (_tabController.index == 1 &&
                                              (item['weightLoss'] ?? '')
                                                  .toString()
                                                  .isNotEmpty)
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(
                                                  Icons.auto_awesome_outlined,
                                                  size: 14,
                                                  color: AdminTokens.olive,
                                                ),
                                                const SizedBox(width: 4),
                                                Text(
                                                  item['weightLoss'].toString(),
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                    color: AdminTokens.olive,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          if (_tabController.index == 1 &&
                                              (item['duration'] ?? '')
                                                  .toString()
                                                  .isNotEmpty)
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(
                                                  Icons.timer_outlined,
                                                  size: 14,
                                                  color: AdminTokens.sub,
                                                ),
                                                const SizedBox(width: 4),
                                                Text(
                                                  item['duration'].toString(),
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                    color: AdminTokens.sub,
                                                  ),
                                                ),
                                              ],
                                            ),
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              PopupMenuButton<String>(
                                tooltip: 'Actions',
                                icon: const Icon(
                                  Icons.more_vert_rounded,
                                  size: 20,
                                  color: AdminTokens.sub,
                                ),
                                color: Colors.white,
                                surfaceTintColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: const BorderSide(
                                    color: AdminTokens.border,
                                  ),
                                ),
                                onSelected: (action) {
                                  if (action == 'edit') {
                                    _showAddEditSheet(
                                      item: Map<String, dynamic>.from(
                                        item as Map,
                                      ),
                                    );
                                  } else if (action == 'delete') {
                                    _deleteItem((item['_id'] ?? '').toString());
                                  }
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                    value: 'edit',
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.edit_outlined,
                                          size: 18,
                                          color: AdminTokens.olive,
                                        ),
                                        SizedBox(width: 10),
                                        Text('Edit'),
                                      ],
                                    ),
                                  ),
                                  PopupMenuItem(
                                    value: 'delete',
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.delete_outline_rounded,
                                          size: 18,
                                          color: AdminTokens.error,
                                        ),
                                        SizedBox(width: 10),
                                        Text(
                                          'Delete',
                                          style: TextStyle(
                                            color: AdminTokens.error,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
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
    );
  }
}

class _MarketingFormSheet extends StatefulWidget {
  final int tabIndex;
  final String endpoint;
  final Map<String, dynamic>? item;
  final VoidCallback onSaved;

  const _MarketingFormSheet({
    required this.tabIndex,
    required this.endpoint,
    this.item,
    required this.onSaved,
  });

  @override
  State<_MarketingFormSheet> createState() => _MarketingFormSheetState();
}

class _MarketingFormSheetState extends State<_MarketingFormSheet> {
  static const List<String> _socialPlatforms = [
    'Instagram',
    'Facebook',
    'Twitter',
    'LinkedIn',
    'YouTube',
    'WhatsApp',
    'Website',
  ];

  bool _isSaving = false;
  final _formKey = GlobalKey<FormState>();
  late Map<String, dynamic> _formData;

  final ImagePicker _picker = ImagePicker();
  XFile? _image;
  XFile? _beforeImage;
  XFile? _afterImage;

  @override
  void initState() {
    super.initState();
    _formData = widget.item != null
        ? Map<String, dynamic>.from(widget.item!)
        : _getDefaultFormData();
  }

  Map<String, dynamic> _getDefaultFormData() {
    switch (widget.tabIndex) {
      case 0:
        return {'title': '', 'description': '', 'isActive': true};
      case 1:
        return {
          'memberName': '',
          'description': '',
          'weightLoss': '',
          'duration': '',
          'isVisible': true,
        };
      case 2:
        return {'platform': 'Instagram', 'url': '', 'isActive': true};
      case 3:
        return {
          'memberName': '',
          'memberTitle': '',
          'text': '',
          'rating': 5,
          'isActive': true,
        };
      case 4:
        return {
          'title': '',
          'description': '',
          'code': '',
          'discountValue': '',
          'discountType': 'Percentage',
          'isActive': true,
        };
      default:
        return {};
    }
  }

  Future<void> _pickImage(String type) async {
    final XFile? img = await _picker.pickImage(source: ImageSource.gallery);
    if (img != null) {
      setState(() {
        if (type == 'before') {
          _beforeImage = img;
        } else if (type == 'after') {
          _afterImage = img;
        } else {
          _image = img;
        }
      });
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    _formKey.currentState!.save();

    setState(() => _isSaving = true);
    try {
      final fd = FormData.fromMap({});
      _formData.forEach((key, value) {
        if (value != null) fd.fields.add(MapEntry(key, value.toString()));
      });

      if (_image != null) {
        fd.files.add(
          MapEntry(
            'image',
            await MultipartFile.fromFile(_image!.path, filename: _image!.name),
          ),
        );
      }
      if (_beforeImage != null) {
        fd.files.add(
          MapEntry(
            'beforeImage',
            await MultipartFile.fromFile(
              _beforeImage!.path,
              filename: _beforeImage!.name,
            ),
          ),
        );
      }
      if (_afterImage != null) {
        fd.files.add(
          MapEntry(
            'afterImage',
            await MultipartFile.fromFile(
              _afterImage!.path,
              filename: _afterImage!.name,
            ),
          ),
        );
      }

      Response res;
      if (widget.item != null) {
        res = await ApiService.put(
          '${widget.endpoint}/${widget.item!['_id']}',
          data: fd,
        );
      } else {
        res = await ApiService.postFormData(widget.endpoint, formData: fd);
      }

      if (res.data != null && res.data['success'] == true) {
        widget.onSaved();
        if (mounted) Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Save failed: $e'),
            backgroundColor: AdminTokens.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Widget _buildTextField(
    String label,
    String key, {
    bool required = true,
    int maxLines = 1,
    TextInputType type = TextInputType.text,
    String? hint,
    IconData? icon,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdminFieldLabel(label, required: required),
          TextFormField(
            initialValue: _formData[key]?.toString() ?? '',
            maxLines: maxLines,
            keyboardType: type,
            decoration: adminInput(
              hint: hint ?? 'Enter ${label.toLowerCase()}',
              icon: icon,
            ),
            validator: required
                ? (v) => v == null || v.isEmpty ? 'Required field' : null
                : null,
            onSaved: (v) => _formData[key] = v,
          ),
        ],
      ),
    );
  }

  Widget _buildSwitch(String label, String key) {
    final bool val = (_formData[key] ?? true) == true;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
              color: AdminTokens.text,
            ),
          ),
          Switch(
            value: val,
            activeThumbColor: Colors.white,
            activeTrackColor: AdminTokens.olive,
            inactiveThumbColor: AdminTokens.sub,
            inactiveTrackColor: AdminTokens.border,
            onChanged: (v) => setState(() => _formData[key] = v),
          ),
        ],
      ),
    );
  }

  Widget _buildImagePicker(String label, String type, {bool required = false}) {
    final XFile? currentFile = type == 'before'
        ? _beforeImage
        : (type == 'after' ? _afterImage : _image);
    final String existingKey = type == 'before'
        ? 'beforeImageUrl'
        : (type == 'after' ? 'afterImageUrl' : 'imageUrl');
    final String existingUrl = (widget.item?[existingKey] ?? '').toString();

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdminFieldLabel(label, required: required),
          InkWell(
            onTap: () => _pickImage(type),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              height: 124,
              width: double.infinity,
              decoration: BoxDecoration(
                color: AdminTokens.background,
                border: Border.all(color: AdminTokens.border),
                borderRadius: BorderRadius.circular(12),
              ),
              child: currentFile != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(11),
                      child: Image.file(
                        File(currentFile.path),
                        fit: BoxFit.cover,
                      ),
                    )
                  : existingUrl.isNotEmpty
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(11),
                      child: Image.network(
                        existingUrl.startsWith('http')
                            ? existingUrl
                            : '${ApiConstants.imageBaseUrl}$existingUrl',
                        fit: BoxFit.cover,
                      ),
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.add_photo_alternate_outlined,
                          color: AdminTokens.olive,
                          size: 32,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Upload $label',
                          style: const TextStyle(
                            color: AdminTokens.olive,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rawPlatform = (_formData['platform'] ?? 'Instagram').toString();
    final safePlatform = _socialPlatforms.contains(rawPlatform)
        ? rawPlatform
        : 'Instagram';
    final rawDiscountType = (_formData['discountType'] ?? 'Percentage')
        .toString();
    final safeDiscountType =
        (rawDiscountType == 'Fixed' || rawDiscountType == 'Percentage')
        ? rawDiscountType
        : 'Percentage';

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AdminTokens.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AdminTokens.oliveSoft,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        widget.item == null
                            ? Icons.add_rounded
                            : Icons.edit_outlined,
                        color: AdminTokens.olive,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        widget.item == null ? 'Add New Item' : 'Edit Item',
                        style: const TextStyle(
                          fontSize: 17.5,
                          fontWeight: FontWeight.w800,
                          color: AdminTokens.text,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: AdminTokens.text,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Divider(height: 1, color: AdminTokens.border),
                const SizedBox(height: 16),

                if (widget.tabIndex == 0) ...[
                  _buildTextField(
                    'Banner Title',
                    'title',
                    required: false,
                    hint: 'Enter banner title',
                    icon: Icons.search_rounded,
                  ),
                  _buildTextField(
                    'Description',
                    'description',
                    maxLines: 3,
                    required: false,
                    hint: 'Enter description',
                    icon: Icons.search_rounded,
                  ),
                  _buildSwitch('Active Status', 'isActive'),
                  _buildImagePicker('Banner Image', 'main', required: true),
                ],
                if (widget.tabIndex == 1) ...[
                  _buildTextField(
                    'Member Name',
                    'memberName',
                    icon: Icons.person_outline_rounded,
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: _buildTextField(
                          'Weight Loss/Gain',
                          'weightLoss',
                          icon: Icons.monitor_weight_outlined,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildTextField(
                          'Duration',
                          'duration',
                          icon: Icons.timer_outlined,
                        ),
                      ),
                    ],
                  ),
                  _buildTextField(
                    'Description',
                    'description',
                    maxLines: 3,
                    required: false,
                    icon: Icons.description_outlined,
                  ),
                  _buildSwitch('Visible to Everyone', 'isVisible'),
                  Row(
                    children: [
                      Expanded(
                        child: _buildImagePicker('Before Image', 'before'),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildImagePicker('After Image', 'after'),
                      ),
                    ],
                  ),
                ],
                if (widget.tabIndex == 2) ...[
                  const AdminFieldLabel('Platform', required: true),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: AdminSelectField<String>(
                      value: safePlatform,
                      icon: Icons.share_outlined,
                      options: [
                        for (final p in _socialPlatforms) AdminOption(p, p),
                      ],
                      onChanged: (v) =>
                          setState(() => _formData['platform'] = v),
                    ),
                  ),
                  _buildTextField(
                    'URL',
                    'url',
                    type: TextInputType.url,
                    hint: 'https://...',
                    icon: Icons.link_rounded,
                  ),
                  _buildSwitch('Active Status', 'isActive'),
                ],
                if (widget.tabIndex == 3) ...[
                  _buildTextField(
                    'Member Name',
                    'memberName',
                    icon: Icons.person_outline_rounded,
                  ),
                  _buildTextField(
                    'Member Title/Story',
                    'memberTitle',
                    required: false,
                    icon: Icons.badge_outlined,
                  ),
                  _buildTextField(
                    'Testimonial Text',
                    'text',
                    maxLines: 3,
                    icon: Icons.format_quote_rounded,
                  ),
                  _buildTextField(
                    'Rating (1-5)',
                    'rating',
                    type: TextInputType.number,
                    icon: Icons.star_outline_rounded,
                  ),
                  _buildSwitch('Active Status', 'isActive'),
                  _buildImagePicker('Member Photo', 'main'),
                ],
                if (widget.tabIndex == 4) ...[
                  _buildTextField(
                    'Offer Title',
                    'title',
                    icon: Icons.local_offer_outlined,
                  ),
                  _buildTextField(
                    'Promo Code',
                    'code',
                    required: false,
                    icon: Icons.confirmation_number_outlined,
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _buildTextField(
                          'Discount Value',
                          'discountValue',
                          type: TextInputType.number,
                          icon: Icons.percent_rounded,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const AdminFieldLabel('Type'),
                            AdminSelectField<String>(
                              value: safeDiscountType,
                              options: const [
                                AdminOption('Percentage', 'Percentage'),
                                AdminOption('Fixed', 'Fixed'),
                              ],
                              onChanged: (v) =>
                                  setState(() => _formData['discountType'] = v),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  _buildSwitch('Active Status', 'isActive'),
                  _buildImagePicker('Offer Banner', 'main'),
                ],

                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton(
                    style: adminPrimaryButtonStyle(),
                    onPressed: _isSaving ? null : _submit,
                    child: _isSaving
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Text(
                            'Save Details',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MarketingDetailSheet extends StatelessWidget {
  final int tabIndex;
  final Map<String, dynamic> item;

  const _MarketingDetailSheet({required this.tabIndex, required this.item});

  String _buildImageUrl(String? url) {
    if (url == null || url.isEmpty) return '';
    if (url.startsWith('http')) return url;
    return '${ApiConstants.imageBaseUrl}$url';
  }

  @override
  Widget build(BuildContext context) {
    final title =
        (item['title'] ?? item['memberName'] ?? item['platform'] ?? 'Untitled')
            .toString();
    final desc = (item['description'] ?? item['text'] ?? item['url'] ?? '')
        .toString();
    final isActive = (item['isActive'] ?? item['isVisible'] ?? true) == true;
    final mainImg = _buildImageUrl(item['imageUrl']?.toString());
    final beforeImg = _buildImageUrl(item['beforeImageUrl']?.toString());
    final afterImg = _buildImageUrl(item['afterImageUrl']?.toString());

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AdminTokens.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              if (tabIndex == 1 &&
                  beforeImg.isNotEmpty &&
                  afterImg.isNotEmpty) ...[
                Row(
                  children: [
                    Expanded(child: _buildImageCard('Before', beforeImg)),
                    const SizedBox(width: 12),
                    Expanded(child: _buildImageCard('After', afterImg)),
                  ],
                ),
                const SizedBox(height: 16),
              ] else if (mainImg.isNotEmpty) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.network(
                    mainImg,
                    width: double.infinity,
                    height: 190,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const Icon(
                      Icons.broken_image_outlined,
                      size: 64,
                      color: AdminTokens.muted,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ] else if (afterImg.isNotEmpty) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.network(
                    afterImg,
                    width: double.infinity,
                    height: 190,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const Icon(
                      Icons.broken_image_outlined,
                      size: 64,
                      color: AdminTokens.muted,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],

              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AdminTokens.text,
                      ),
                    ),
                  ),
                  Container(
                    margin: const EdgeInsets.only(left: 12),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: isActive
                          ? AdminTokens.successSoft
                          : AdminTokens.errorSoft,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      isActive ? 'Active' : 'Inactive',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isActive
                            ? AdminTokens.success
                            : AdminTokens.error,
                      ),
                    ),
                  ),
                ],
              ),

              if (desc.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text(
                  'DESCRIPTION',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: AdminTokens.sub,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  desc,
                  style: const TextStyle(
                    fontSize: 14,
                    color: AdminTokens.text,
                    height: 1.5,
                  ),
                ),
              ],

              if (tabIndex == 1) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _buildInfoTile(
                        'Achievement',
                        (item['weightLoss'] ?? '-').toString(),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildInfoTile(
                        'Duration',
                        (item['duration'] ?? '-').toString(),
                      ),
                    ),
                  ],
                ),
              ],

              if (tabIndex == 3) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _buildInfoTile(
                        'Member Title',
                        (item['memberTitle'] ?? '-').toString(),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildInfoTile(
                        'Rating',
                        '${item['rating'] ?? '-'} / 5',
                      ),
                    ),
                  ],
                ),
              ],

              if (tabIndex == 4) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _buildInfoTile(
                        'Promo Code',
                        (item['code'] ?? '-').toString(),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildInfoTile(
                        'Discount',
                        '${item['discountValue'] ?? '-'}${item['discountType'] == 'Percentage' ? '%' : '₹'}',
                      ),
                    ),
                  ],
                ),
              ],

              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  style: adminSecondaryButtonStyle(),
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImageCard(String label, String url) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: AdminTokens.sub,
          ),
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.network(
            url,
            width: double.infinity,
            height: 150,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Container(
              height: 150,
              color: AdminTokens.background,
              child: const Icon(
                Icons.broken_image_outlined,
                color: AdminTokens.muted,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildInfoTile(String label, String value) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AdminTokens.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AdminTokens.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: AdminTokens.sub,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: AdminTokens.text,
            ),
          ),
        ],
      ),
    );
  }
}
