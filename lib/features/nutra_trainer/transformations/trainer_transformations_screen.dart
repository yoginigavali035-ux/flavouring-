import 'package:nutraite/core/brand/brand.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:dio/dio.dart';
import 'package:nutraite/core/services/api_service.dart';
import 'package:nutraite/core/constants/api_constants.dart';
import 'package:nutraite/features/nutra_trainer/trainer_navigation.dart';
import 'package:nutraite/features/nutra_member/updates/models/transformation_model.dart';
import 'package:nutraite/core/extensions/string_extension.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:provider/provider.dart';

class TrainerTransformationsScreen extends StatefulWidget {
  const TrainerTransformationsScreen({super.key});

  @override
  State<TrainerTransformationsScreen> createState() => _TrainerTransformationsScreenState();
}

class _TrainerTransformationsScreenState extends State<TrainerTransformationsScreen> {
  static const Color _teal = Color(BrandHex.staff);
  static const Color _tealLight = Color(BrandHex.staffTint);
  static const Color _slateDark = Color(0xFF0f172a);
  static const Color _slateGrey = Color(0xFF64748b);
  static const Color _borderCol = Color(0xFFe2e8f0);

  bool _isLoading = true;
  bool _isSaving = false;
  List<TransformationModel> _transformations = [];

  final _formKey = GlobalKey<FormState>();
  final _memberNameCtrl = TextEditingController();
  final _weightLossCtrl = TextEditingController();
  final _durationCtrl = TextEditingController();
  final _descriptionCtrl = TextEditingController();
  bool _isVisible = true;
  XFile? _beforeImage;
  XFile? _afterImage;

  @override
  void initState() {
    super.initState();
    _fetchTransformations();
  }

  @override
  void dispose() {
    _memberNameCtrl.dispose();
    _weightLossCtrl.dispose();
    _durationCtrl.dispose();
    _descriptionCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchTransformations() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService.get(ApiConstants.nutraTrainerMarketingTransformations);
      if (res.data['success'] == true) {
        final raw = res.data['data'];
        if (raw is List) {
          if (mounted) setState(() => _transformations = raw.map((t) => TransformationModel.fromJson(t)).toList());
        }
      }
    } catch (e) {
      _snack('Failed to load transformations', isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _submitTransformation() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_beforeImage == null || _afterImage == null) {
      _snack('Please select both before and after images', isError: true);
      return;
    }
    setState(() => _isSaving = true);
    try {
      final formData = FormData.fromMap({
        'memberName': _memberNameCtrl.text.trim(),
        'weightLoss': _weightLossCtrl.text.trim(),
        'duration': _durationCtrl.text.trim(),
        'description': _descriptionCtrl.text.trim(),
        'isVisible': _isVisible.toString(),
        'beforeImage': await MultipartFile.fromFile(_beforeImage!.path, filename: 'before.jpg'),
        'afterImage': await MultipartFile.fromFile(_afterImage!.path, filename: 'after.jpg'),
      });
      final res = await ApiService.postFormData(ApiConstants.nutraTrainerMarketingTransformations, formData: formData);
      if (res.data['success'] == true) {
        _snack('Transformation uploaded successfully');
        if (mounted) Navigator.pop(context);
        _resetForm();
        await _fetchTransformations();
      } else {
        _snack(res.data['message'] ?? 'Upload failed', isError: true);
      }
    } catch (e) {
      _snack('Upload failed', isError: true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _deleteTransformation(String id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Delete Transformation?', style: TextStyle(fontWeight: FontWeight.bold)),
        content: const Text('This action cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: Color(0xFFe11d48), fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await ApiService.delete(ApiConstants.nutraDeleteTransformation(id));
      _snack('Deleted successfully');
      await _fetchTransformations();
    } catch (e) {
      _snack('Failed to delete', isError: true);
    }
  }

  void _resetForm() {
    _memberNameCtrl.clear();
    _weightLossCtrl.clear();
    _durationCtrl.clear();
    _descriptionCtrl.clear();
    setState(() {
      _isVisible = true;
      _beforeImage = null;
      _afterImage = null;
    });
  }

  void _showAddModal() {
    _resetForm();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddTransformationSheet(parent: this),
    );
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

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    return Scaffold(
      backgroundColor: const Color(0xFFf8fcfb),
      drawer: const NutraTrainerDrawer(currentRoute: 'Transformations'),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: _slateDark),
        title: const Text('Transformation Stories', style: TextStyle(color: _slateDark, fontWeight: FontWeight.bold, fontSize: 18)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton.icon(
              onPressed: _showAddModal,
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('Add', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              style: TextButton.styleFrom(
                backgroundColor: _teal,
                foregroundColor: Colors.white,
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
              onRefresh: _fetchTransformations,
              color: _teal,
              child: _transformations.isEmpty ? _buildEmpty() : _buildList(),
            ),
    );
  }

  Widget _buildList() {
    return ListView.separated(
      padding: const EdgeInsets.all(20),
      itemCount: _transformations.length,
      separatorBuilder: (context, index) => const SizedBox(height: 16),
      itemBuilder: (_, i) => _buildCard(_transformations[i]),
    );
  }

  Widget _buildEmpty() {
    return ListView(children: [
      SizedBox(height: MediaQuery.of(context).size.height * 0.26),
      Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(color: _tealLight, borderRadius: BorderRadius.circular(32), border: Border.all(color: _teal.withValues(alpha: 0.15))),
          child: const Icon(Icons.auto_awesome_rounded, size: 56, color: _teal),
        ),
        const SizedBox(height: 20),
        const Text('No Transformation Stories Yet', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: _slateDark)),
        const SizedBox(height: 8),
        const Text('Upload your members\' fitness journeys\nto inspire others.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: _slateGrey, height: 1.5)),
        const SizedBox(height: 24),
        ElevatedButton.icon(
          onPressed: _showAddModal,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Add Transformation', style: TextStyle(fontWeight: FontWeight.bold)),
          style: ElevatedButton.styleFrom(
            backgroundColor: _teal, foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), elevation: 0,
          ),
        ),
      ]),
    ]);
  }

  Widget _buildCard(TransformationModel t) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white, borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _borderCol),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 3))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          child: Row(children: [
            Expanded(child: _imageTile(t.beforeImageUrl, 'BEFORE')),
            Container(width: 2, color: Colors.white),
            Expanded(child: _imageTile(t.afterImageUrl, 'AFTER')),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Expanded(
                child: Text(t.memberName,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: _slateDark),
                    maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              InkWell(
                onTap: () => _deleteTransformation(t.id),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: const Color(0xFFfef2f2), borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFfecaca)),
                  ),
                  child: const Icon(Icons.delete_outline_rounded, size: 16, color: Color(0xFFe11d48)),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 6, children: [
              if (t.weightLoss.isNotEmpty) _chip(Icons.emoji_events_rounded, t.weightLoss, const Color(0xFFf59e0b), const Color(0xFFfffbeb)),
              if (t.duration.isNotEmpty) _chip(Icons.schedule_rounded, t.duration, _teal, _tealLight),
            ]),
            if (t.description.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(t.description, style: const TextStyle(fontSize: 12, color: _slateGrey, height: 1.5), maxLines: 3, overflow: TextOverflow.ellipsis),
            ],
          ]),
        ),
      ]),
    );
  }

  Widget _imageTile(String url, String label) {
    return Stack(children: [
      AspectRatio(
        aspectRatio: 1,
        child: url.isNotEmpty
            ? Image.network(url, fit: BoxFit.cover, errorBuilder: (ctx, err, trace) => _imgPlaceholder())
            : _imgPlaceholder(),
      ),
      Positioned(
        bottom: 8, left: 8,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(6)),
          child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 0.5)),
        ),
      ),
    ]);
  }

  Widget _imgPlaceholder() => Container(
    color: const Color(0xFFf1f5f9),
    child: const Center(child: Icon(Icons.image_rounded, color: Color(0xFFcbd5e1), size: 32)),
  );

  Widget _chip(IconData icon, String label, Color color, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 12, color: color),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color)),
      ]),
    );
  }
}

class _AddTransformationSheet extends StatefulWidget {
  final _TrainerTransformationsScreenState parent;
  const _AddTransformationSheet({required this.parent});

  @override
  State<_AddTransformationSheet> createState() => _AddTransformationSheetState();
}

class _AddTransformationSheetState extends State<_AddTransformationSheet> {
  static const Color _teal = Color(BrandHex.staff);
  static const Color _tealLight = Color(BrandHex.staffTint);
  static const Color _slateDark = Color(0xFF0f172a);
  static const Color _slateGrey = Color(0xFF64748b);
  static const Color _borderCol = Color(0xFFe2e8f0);

  late bool _isVisible;
  late XFile? _beforeImage;
  late XFile? _afterImage;

  @override
  void initState() {
    super.initState();
    _isVisible = widget.parent._isVisible;
    _beforeImage = widget.parent._beforeImage;
    _afterImage = widget.parent._afterImage;
  }

  Future<void> _pickImage({required bool isBefore}) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (picked != null) {
      setState(() => isBefore ? _beforeImage = picked : _afterImage = picked);
      isBefore ? widget.parent._beforeImage = picked : widget.parent._afterImage = picked;
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    return DraggableScrollableSheet(
      initialChildSize: 0.92,
      maxChildSize: 0.96,
      minChildSize: 0.5,
      builder: (_, scrollCtrl) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(children: [
          const SizedBox(height: 12),
          Container(width: 40, height: 4, decoration: BoxDecoration(color: _borderCol, borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              const Text('Upload Transformation', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: _slateDark)),
              IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, color: _slateGrey)),
            ]),
          ),
          const Divider(height: 1),
          Expanded(
            child: SingleChildScrollView(
              controller: scrollCtrl,
              padding: const EdgeInsets.all(20),
              child: Form(
                key: widget.parent._formKey,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _field('Member Name', widget.parent._memberNameCtrl, required: true, hint: "Member's full name"),
                  const SizedBox(height: 14),
                  Row(children: [
                    Expanded(child: _field('Achievement / Result', widget.parent._weightLossCtrl, hint: '10kg Loss, Muscle Definition...')),
                    const SizedBox(width: 12),
                    Expanded(child: _field('Duration', widget.parent._durationCtrl, hint: '3 Months, 12 Weeks...')),
                  ]),
                  const SizedBox(height: 14),
                  _field('Short Description', widget.parent._descriptionCtrl, hint: 'Share a brief note about their journey...', maxLines: 3),
                  const SizedBox(height: 18),

                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: _tealLight, borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: _teal.withValues(alpha: 0.15)),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('BEFORE & AFTER PHOTOS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: _teal, letterSpacing: 0.8)),
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(child: _imgPickerTile(label: 'BEFORE IMAGE *', file: _beforeImage, onTap: () => _pickImage(isBefore: true))),
                        const SizedBox(width: 12),
                        Expanded(child: _imgPickerTile(label: 'AFTER IMAGE *', file: _afterImage, onTap: () => _pickImage(isBefore: false))),
                      ]),
                    ]),
                  ),
                  const SizedBox(height: 16),

                  Row(children: [
                    Switch(
                      value: _isVisible,
                      onChanged: (v) {
                        setState(() => _isVisible = v);
                        widget.parent._isVisible = v;
                      },
                      activeThumbColor: _teal,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('Visible to organization members'.t, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _slateDark)),
                    ),
                  ]),
                  const SizedBox(height: 24),

                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: widget.parent._isSaving ? null : () => widget.parent._submitTransformation(),
                      icon: widget.parent._isSaving
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.cloud_upload_rounded, size: 18),
                      label: Text(widget.parent._isSaving ? 'Uploading...' : 'Upload Transformation',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _teal, foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), elevation: 0,
                      ),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _field(String label, TextEditingController ctrl, {bool required = false, String hint = '', int maxLines = 1}) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: _slateGrey, letterSpacing: 0.8)),
      const SizedBox(height: 6),
      TextFormField(
        controller: ctrl,
        maxLines: maxLines,
        validator: required ? (v) => (v == null || v.trim().isEmpty) ? 'Required' : null : null,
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

  Widget _imgPickerTile({required String label, required XFile? file, required VoidCallback onTap}) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: _slateGrey, letterSpacing: 0.8)),
      const SizedBox(height: 6),
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 90,
          decoration: BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.circular(12),
            border: Border.all(color: file != null ? _teal.withValues(alpha: 0.4) : const Color(0xFF86efac), width: 1.5),
          ),
          child: file != null
              ? ClipRRect(borderRadius: BorderRadius.circular(11), child: Image.file(File(file.path), fit: BoxFit.cover, width: double.infinity))
              : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Icon(Icons.image_outlined, color: _teal, size: 24),
                  const SizedBox(height: 4),
                  Text('Choose Image', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: _teal.withValues(alpha: 0.8))),
                ]),
        ),
      ),
    ]);
  }
}
