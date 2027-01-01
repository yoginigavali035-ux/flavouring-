import 'dart:io' show File;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../ui/admin_panels.dart';
import '../ui/admin_ui.dart';
import 'ads_api.dart';
import 'ads_logic.dart';
import 'ads_widgets.dart';

/// Opens Add (no [existing]) or Edit. Resolves to the success message, or
/// null when closed without saving.
Future<String?> showAdForm(
  BuildContext context, {
  required AdsApi api,
  Map<String, dynamic>? existing,
}) => showAdminPanel<String>(
  context,
  label: 'Close advertisement form',
  builder: (wide) => AdForm(api: api, existing: existing, wide: wide),
);

class AdForm extends StatefulWidget {
  const AdForm({
    super.key,
    required this.api,
    this.existing,
    this.wide = false,
  });
  final AdsApi api;
  final Map<String, dynamic>? existing;
  final bool wide;

  @override
  State<AdForm> createState() => _AdFormState();
}

class _AdFormState extends State<AdForm> {
  final _title = TextEditingController();
  final _desc = TextEditingController();
  String _type = 'image';
  bool _active = true;
  PickedAdMedia? _media;
  String? _titleError, _mediaError, _serverError;
  bool _submitting = false;
  bool _picking = false;
  double? _progress;

  bool get _editing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final ad = widget.existing;
    if (ad != null) {
      _title.text = (ad['title'] ?? '').toString();
      _desc.text = adDescription(ad);
      _type = adType(ad);
      _active = adActive(ad);
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    super.dispose();
  }

  void _setType(String t) {
    if (_editing || _submitting || t == _type) return;
    setState(() {
      _type = t;
      _media = null;
      _mediaError = null;
    });
  }

  Future<void> _pick() async {
    if (_picking || _submitting) return;
    setState(() => _picking = true);
    try {
      final m = await widget.api.pickMedia(_type);
      if (!mounted || m == null) return;
      final err = mediaError(_type, m.name, m.size);
      setState(() {
        _mediaError = err;
        _media = err == null ? m : null;
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _mediaError = 'Could not open the file picker. Please retry.',
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final title = _title.text.trim();
    setState(() {
      _titleError = title.isEmpty ? 'Advertisement title is required' : null;
      if (!_editing && _media == null) {
        _mediaError ??=
            'Select ${_type == 'image' ? 'an image' : 'a video'} to upload';
      }
      _serverError = null;
    });
    if (_titleError != null || (!_editing && _media == null)) return;

    setState(() {
      _submitting = true;
      _progress = _editing ? null : 0;
    });
    try {
      if (_editing) {
        await widget.api.updateAd(adId(widget.existing!), {
          'title': title,
          'description': _desc.text.trim(),
          'isActive': _active,
        });
      } else {
        await widget.api.createAd(
          title: title,
          description: _desc.text.trim(),
          type: _type,
          media: _media!,
          onProgress: (p) {
            if (mounted) setState(() => _progress = p);
          },
        );
      }
      if (mounted) {
        Navigator.of(context).pop(
          _editing
              ? 'Advertisement updated successfully'
              : 'Advertisement uploaded successfully',
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _progress = null;
        _serverError = adErrorMessage(
          e,
          fallback:
              'Failed to ${_editing ? 'update' : 'upload'} advertisement. Please retry.',
        );
      });
    }
  }

  // ── UI ────────────────────────────────────────────────────────────────

  Widget _typeCard(String value, IconData icon, String label) {
    final selected = _type == value;
    final locked = _editing && !selected;
    return Expanded(
      child: AdminPressScale(
        child: Semantics(
          selected: selected,
          button: true,
          label: '$label content type',
          excludeSemantics: true,
          child: AnimatedContainer(
            key: ValueKey('ad_type_$value'),
            duration: adminDuration(context, 220),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              color: selected
                  ? AdminTokens.olive
                  : (locked ? AdminTokens.background : Colors.white),
              borderRadius: BorderRadius.circular(AdminTokens.radius),
              border: Border.all(
                color: selected ? AdminTokens.olive : AdminTokens.border,
                width: 1.5,
              ),
              boxShadow: selected ? AdminTokens.shadow : null,
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(AdminTokens.radius),
                onTap: _editing ? null : () => _setType(value),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Column(
                    children: [
                      Icon(
                        icon,
                        size: 28,
                        color: selected
                            ? Colors.white
                            : (locked ? AdminTokens.muted : AdminTokens.sub),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: selected
                              ? Colors.white
                              : (locked ? AdminTokens.muted : AdminTokens.text),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _uploadArea() {
    final m = _media;
    final hasError = _mediaError != null;
    final Widget inner;
    if (m == null) {
      inner = Column(
        key: const ValueKey('empty'),
        children: [
          _picking
              ? const SizedBox(
                  width: 30,
                  height: 30,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: AdminTokens.olive,
                  ),
                )
              : Icon(
                  _type == 'image'
                      ? Icons.add_photo_alternate_outlined
                      : Icons.video_call_outlined,
                  size: 38,
                  color: hasError ? AdminTokens.error : AdminTokens.sub,
                ),
          const SizedBox(height: 10),
          Text(
            'Tap to select ${_type == 'image' ? 'an image' : 'a video'}',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AdminTokens.text,
            ),
          ),
        ],
      );
    } else {
      final Widget preview;
      if (_type == 'image') {
        preview = ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: m.bytes != null
              ? Image.memory(
                  m.bytes!,
                  height: 170,
                  width: double.infinity,
                  fit: BoxFit.cover,
                )
              : (!kIsWeb && m.path != null)
              ? Image.file(
                  File(m.path!),
                  height: 170,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox(
                    height: 60,
                    child: Icon(Icons.image_outlined, color: AdminTokens.olive),
                  ),
                )
              : const SizedBox(
                  height: 60,
                  child: Icon(Icons.image_outlined, color: AdminTokens.olive),
                ),
        );
      } else {
        preview = AdVideoPreview(
          filePath: m.path,
          fallback: Container(
            height: 110,
            width: double.infinity,
            decoration: BoxDecoration(
              color: AdminTokens.olive,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.movie_outlined,
              color: Colors.white,
              size: 40,
            ),
          ),
        );
      }
      inner = Column(
        key: ValueKey('picked_${m.name}'),
        children: [
          preview,
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(
                Icons.check_circle_rounded,
                color: AdminTokens.success,
                size: 18,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  m.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AdminTokens.text,
                  ),
                ),
              ),
              Text(
                formatBytes(m.size),
                style: const TextStyle(fontSize: 12, color: AdminTokens.sub),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const ValueKey('ad_change_file'),
                  style: adminSecondaryButtonStyle(
                    foreground: AdminTokens.olive,
                  ),
                  onPressed: _submitting ? null : _pick,
                  icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                  label: const Text('Change'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  key: const ValueKey('ad_remove_file'),
                  style: adminSecondaryButtonStyle(
                    foreground: AdminTokens.error,
                  ),
                  onPressed: _submitting
                      ? null
                      : () => setState(() => _media = null),
                  icon: const Icon(Icons.close_rounded, size: 18),
                  label: const Text('Remove'),
                ),
              ),
            ],
          ),
        ],
      );
    }

    return CustomPaint(
      painter: _DashedBorder(
        color: hasError
            ? AdminTokens.error
            : (m == null
                  ? AdminTokens.border
                  : AdminTokens.olive.withValues(alpha: 0.5)),
      ),
      child: Material(
        color: m == null ? AdminTokens.background : Colors.white,
        borderRadius: BorderRadius.circular(AdminTokens.radius),
        child: InkWell(
          key: const ValueKey('ad_upload_area'),
          borderRadius: BorderRadius.circular(AdminTokens.radius),
          onTap: m == null && !_submitting ? _pick : null,
          child: Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(
              horizontal: 14,
              vertical: m == null ? 30 : 12,
            ),
            child: AnimatedSwitcher(
              duration: adminDuration(context, 220),
              child: inner,
            ),
          ),
        ),
      ),
    );
  }

  Widget _progressBar() {
    final p = _progress ?? 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        key: const ValueKey('ad_upload_progress'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Uploading…',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AdminTokens.text,
                ),
              ),
              const Spacer(),
              Text(
                '${(p * 100).round()}%',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AdminTokens.olive,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          TweenAnimationBuilder<double>(
            tween: Tween(end: p),
            duration: adminDuration(context, 250),
            builder: (_, v, _) => ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: v,
                minHeight: 6,
                color: AdminTokens.olive,
                backgroundColor: AdminTokens.oliveSoft,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_serverError != null) ...[
          Container(
            key: const ValueKey('ad_form_error'),
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: AdminTokens.errorSoft,
              borderRadius: BorderRadius.circular(AdminTokens.fieldRadius),
              border: Border.all(
                color: AdminTokens.error.withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  color: AdminTokens.error,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _serverError!,
                    style: const TextStyle(
                      color: AdminTokens.error,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const AdminFieldLabel('Advertisement Title', required: true),
        TextField(
          key: const ValueKey('ad_title_input'),
          controller: _title,
          enabled: !_submitting,
          textInputAction: TextInputAction.next,
          onChanged: (_) {
            if (_titleError != null) setState(() => _titleError = null);
          },
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AdminTokens.text,
          ),
          decoration: adminInput(
            hint: 'e.g., Summer Membership Offer',
            icon: Icons.title_rounded,
            error: _titleError,
            fill: AdminTokens.background,
          ),
        ),
        const SizedBox(height: 14),
        const AdminFieldLabel('Description'),
        TextField(
          key: const ValueKey('ad_description_input'),
          controller: _desc,
          enabled: !_submitting,
          minLines: 3,
          maxLines: 5,
          style: const TextStyle(fontSize: 14, color: AdminTokens.text),
          decoration: adminInput(
            hint: 'Enter advertisement description (optional)',
            icon: Icons.description_outlined,
            fill: AdminTokens.background,
          ),
        ),
        const SizedBox(height: 14),
        const AdminFieldLabel('Content Type', required: true),
        Row(
          children: [
            _typeCard('image', Icons.image_outlined, 'Image'),
            const SizedBox(width: 12),
            _typeCard('video', Icons.videocam_outlined, 'Video'),
          ],
        ),
        const SizedBox(height: 14),
        if (!_editing) ...[
          const AdminFieldLabel('Upload File', required: true),
          _uploadArea(),
          const SizedBox(height: 6),
          if (_mediaError != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                _mediaError!,
                key: const ValueKey('ad_media_error'),
                style: const TextStyle(fontSize: 12, color: AdminTokens.error),
              ),
            ),
          Text(
            mediaHint(_type),
            style: const TextStyle(fontSize: 12, color: AdminTokens.sub),
          ),
        ] else ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AdminTokens.oliveSoft.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(AdminTokens.fieldRadius),
              border: Border.all(color: AdminTokens.border),
            ),
            child: const Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 18,
                  color: AdminTokens.olive,
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'To change the media file, delete this advertisement and upload a new one.',
                    style: TextStyle(fontSize: 12.5, color: AdminTokens.text),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const AdminFieldLabel('Status'),
          Material(
            color: AdminTokens.background,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AdminTokens.fieldRadius),
              side: const BorderSide(color: AdminTokens.border),
            ),
            child: SwitchListTile(
              key: const ValueKey('ad_status_switch'),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              title: Text(
                _active ? 'Active' : 'Inactive',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AdminTokens.text,
                ),
              ),
              subtitle: Text(
                _active ? 'Visible to members' : 'Hidden from members',
                style: const TextStyle(fontSize: 12, color: AdminTokens.sub),
              ),
              value: _active,
              activeThumbColor: Colors.white,
              activeTrackColor: AdminTokens.olive,
              onChanged: _submitting
                  ? null
                  : (v) => setState(() => _active = v),
            ),
          ),
        ],
      ],
    );

    final footer = Container(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AdminTokens.border)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AdminAnimatedSize(
              child: _submitting && !_editing
                  ? _progressBar()
                  : const SizedBox(width: double.infinity),
            ),
            SizedBox(
              width: double.infinity,
              child: AdminPressScale(
                child: FilledButton(
                  key: const ValueKey('ad_form_submit'),
                  style: adminPrimaryButtonStyle().copyWith(
                    minimumSize: const WidgetStatePropertyAll(Size(0, 50)),
                  ),
                  onPressed: _submitting ? null : _submit,
                  child: _submitting
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          _editing
                              ? 'Update Advertisement'
                              : 'Upload Advertisement',
                          style: const TextStyle(fontSize: 15),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return PopScope(
      canPop: !_submitting,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: widget.wide ? 0 : MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: AdminPanelSurface(
          wide: widget.wide,
          child: Column(
            key: const ValueKey('ad_form'),
            mainAxisSize: MainAxisSize.min,
            children: [
              AdminPanelHeader(
                icon: _editing ? Icons.edit_outlined : Icons.add_rounded,
                title: _editing
                    ? 'Edit Advertisement'
                    : 'Add New Advertisement',
                handle: !widget.wide,
                onClose: _submitting ? null : () => Navigator.of(context).pop(),
              ),
              const Divider(height: 1, color: AdminTokens.border),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
                  child: body,
                ),
              ),
              footer,
            ],
          ),
        ),
      ),
    );
  }
}

/// Rounded dashed outline for the upload drop area.
class _DashedBorder extends CustomPainter {
  _DashedBorder({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(AdminTokens.radius),
        ),
      );
    for (final metric in path.computeMetrics()) {
      for (double d = 0; d < metric.length; d += 10) {
        canvas.drawPath(metric.extractPath(d, d + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => old.color != color;
}
