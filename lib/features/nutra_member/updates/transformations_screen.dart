import 'package:nutraite/core/brand/brand.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'models/transformation_model.dart';
import 'updates_service.dart';

enum UpdatesCategory {
  transformations('Transformations'),
  news('News'),
  offers('Offers'),
  testimonials('Testimonials'),
  social('Social');

  final String label;
  const UpdatesCategory(this.label);
}

typedef UpdatesFetcher = Future<MemberUpdatesData> Function();
typedef ExternalUrlLauncher = Future<bool> Function(Uri uri);

class TransformationsScreen extends StatefulWidget {
  final UpdatesFetcher? onFetchUpdates;
  final ExternalUrlLauncher? onLaunchExternalUrl;

  const TransformationsScreen({
    super.key,
    this.onFetchUpdates,
    this.onLaunchExternalUrl,
  });

  @override
  State<TransformationsScreen> createState() => _TransformationsScreenState();
}

class _TransformationsScreenState extends State<TransformationsScreen> {
  static const Color _forestGreen = Color(BrandHex.primary);
  static const Color _ivoryBg = Color(0xFFF7F7F2);
  static const Color _cardBg = Colors.white;
  static const Color _sageBorder = Color(BrandHex.tint7);
  static const Color _dashedBorder = Color(0xFFC5D0C7);
  static const Color _sageTint = Color(BrandHex.tint5);
  static const Color _sageIllustFill = Color(BrandHex.tint2);
  static const Color _headingInk = Color(BrandHex.ink);
  static const Color _mutedInk = Color(0xFF5A6960);

  UpdatesCategory _selectedCategory = UpdatesCategory.transformations;
  bool _isLoading = true;
  String? _errorDetail;
  MemberUpdatesData _updates = const MemberUpdatesData();

  @override
  void initState() {
    super.initState();
    _loadUpdates();
  }

  Future<void> _loadUpdates() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _errorDetail = null;
      });
    }

    try {
      final result =
          await (widget.onFetchUpdates?.call() ?? UpdatesService.fetchUpdates());
      if (!mounted) return;
      setState(() {
        _updates = result;
        _isLoading = false;
      });
    } catch (e) {
      final described = UpdatesService.describeError(e);
      debugPrint('[RecentUpdates] Load failed: ${described.message}');
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorDetail = described.message;
      });
    }
  }

  Future<void> _openExternalUrl(String rawUrl) async {
    final uri = UpdatesService.normalizeExternalUri(rawUrl);
    if (uri == null) {
      _showFeedback('Link is unavailable right now.');
      return;
    }

    try {
      final launched = await (widget.onLaunchExternalUrl?.call(uri) ??
          launchUrl(uri, mode: LaunchMode.externalApplication));
      if (!launched && mounted) {
        _showFeedback('Unable to open this link.');
      }
    } catch (_) {
      if (mounted) {
        _showFeedback('Unable to open this link.');
      }
    }
  }

  void _showFeedback(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: _forestGreen,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _ivoryBg,
      appBar: AppBar(
        backgroundColor: _forestGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text(
          'Recent Updates',
          style: TextStyle(
            color: Colors.white,
            fontSize: 19,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
          ),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
            child: _buildCategorySelector(),
          ),
          Expanded(
            child: RefreshIndicator(
              color: _forestGreen,
              backgroundColor: _cardBg,
              onRefresh: _loadUpdates,
              child: _buildBodyContent(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategorySelector() {
    return Wrap(
      spacing: 8,
      runSpacing: 10,
      children: UpdatesCategory.values.map((category) {
        final isSelected = _selectedCategory == category;
        return Semantics(
          button: true,
          selected: isSelected,
          label: category.label,
          child: Material(
            color: isSelected ? _forestGreen : _cardBg,
            shape: StadiumBorder(
              side: BorderSide(
                color: isSelected ? _forestGreen : _sageBorder,
                width: 1,
              ),
            ),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: () {
                if (_selectedCategory != category) {
                  setState(() => _selectedCategory = category);
                }
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 9,
                ),
                child: Text(
                  category.label,
                  style: TextStyle(
                    color: isSelected ? Colors.white : _headingInk,
                    fontSize: 13.5,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildBodyContent() {
    if (_isLoading) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 120),
          Center(
            child: CircularProgressIndicator(color: _forestGreen),
          ),
        ],
      );
    }

    if (_errorDetail != null) {
      return _buildErrorState(_errorDetail!);
    }

    final categoryError = _updates.categoryErrors[_selectedCategory.name];

    switch (_selectedCategory) {
      case UpdatesCategory.transformations:
        if (_updates.transformations.isEmpty) {
          if (categoryError != null) {
            return _buildErrorState(categoryError);
          }
          return _buildEmptyCard(
            category: UpdatesCategory.transformations,
            heading: 'No transformations yet',
            subtitle:
                'Member stories will appear here when your clinic shares them.',
          );
        }
        return _buildTransformationsList(_updates.transformations);

      case UpdatesCategory.news:
        if (_updates.news.isEmpty) {
          if (categoryError != null) {
            return _buildErrorState(categoryError);
          }
          return _buildEmptyCard(
            category: UpdatesCategory.news,
            heading: 'No news yet',
            subtitle: 'Clinic announcements and updates will appear here.',
          );
        }
        return _buildNewsList(_updates.news);

      case UpdatesCategory.offers:
        if (_updates.offers.isEmpty) {
          if (categoryError != null) {
            return _buildErrorState(categoryError);
          }
          return _buildEmptyCard(
            category: UpdatesCategory.offers,
            heading: 'No offers yet',
            subtitle:
                'Special clinic offers and member codes will appear here.',
          );
        }
        return _buildOffersList(_updates.offers);

      case UpdatesCategory.testimonials:
        if (_updates.testimonials.isEmpty) {
          if (categoryError != null) {
            return _buildErrorState(categoryError);
          }
          return _buildEmptyCard(
            category: UpdatesCategory.testimonials,
            heading: 'No testimonials yet',
            subtitle: 'Member feedback and reviews will appear here.',
          );
        }
        return _buildTestimonialsList(_updates.testimonials);

      case UpdatesCategory.social:
        if (_updates.socialLinks.isEmpty) {
          if (categoryError != null) {
            return _buildErrorState(categoryError);
          }
          return _buildEmptyCard(
            category: UpdatesCategory.social,
            heading: 'No social links yet',
            subtitle: 'Links to your clinic’s social channels will appear here.',
          );
        }
        return _buildSocialLinks(_updates.socialLinks);
    }
  }

  Widget _buildErrorState(String detail) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 34),
          decoration: BoxDecoration(
            color: _cardBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFE7CACA)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                color: Color(0xFFB42318),
                size: 44,
              ),
              const SizedBox(height: 14),
              const Text(
                'Couldn’t load updates',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: _headingInk,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                detail,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14,
                  color: _mutedInk,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 18),
              ElevatedButton(
                onPressed: _loadUpdates,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _forestGreen,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'Retry',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyCard({
    required UpdatesCategory category,
    required String heading,
    required String subtitle,
  }) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
      children: [
        CustomPaint(
          painter: _DashedRoundedRectPainter(
            color: _dashedBorder,
            radius: 20,
            strokeWidth: 1.3,
          ),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 44),
            decoration: BoxDecoration(
              color: _cardBg,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildEmptyIllustration(category),
                const SizedBox(height: 22),
                Text(
                  heading,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: _headingInk,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14,
                    color: _mutedInk,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyIllustration(UpdatesCategory category) {
    switch (category) {
      case UpdatesCategory.transformations:
        return SizedBox(
          width: 112,
          height: 84,
          child: CustomPaint(painter: _TransformationsEmptyPainter()),
        );
      case UpdatesCategory.social:
        return SizedBox(
          width: 112,
          height: 84,
          child: CustomPaint(painter: _SocialEmptyPainter()),
        );
      case UpdatesCategory.news:
        return _buildBadgeIllustration(Icons.campaign_rounded);
      case UpdatesCategory.offers:
        return _buildBadgeIllustration(Icons.local_offer_rounded);
      case UpdatesCategory.testimonials:
        return _buildBadgeIllustration(Icons.format_quote_rounded);
    }
  }

  Widget _buildBadgeIllustration(IconData icon) {
    return Container(
      width: 76,
      height: 76,
      decoration: BoxDecoration(
        color: _sageTint,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _sageIllustFill, width: 1.5),
      ),
      child: Icon(icon, size: 38, color: _forestGreen),
    );
  }

  Widget _buildTransformationsList(List<TransformationModel> items) {
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 16),
      itemBuilder: (context, index) {
        final t = items[index];
        return Container(
          decoration: BoxDecoration(
            color: _cardBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _sageBorder),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 172,
                child: Row(
                  children: [
                    Expanded(
                      child: _BeforeAfterPhoto(
                        imageUrl: t.beforeImageUrl,
                        label: 'BEFORE',
                        badgeColor: Colors.black.withValues(alpha: 0.65),
                      ),
                    ),
                    const SizedBox(width: 2),
                    Expanded(
                      child: _BeforeAfterPhoto(
                        imageUrl: t.afterImageUrl,
                        label: 'AFTER',
                        badgeColor: _forestGreen,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        Text(
                          t.memberName,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: _headingInk,
                          ),
                        ),
                        if (t.weightLoss.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: _sageTint,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              t.weightLoss,
                              style: const TextStyle(
                                color: _forestGreen,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (t.description.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        '"${t.description}"',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: _mutedInk,
                          height: 1.45,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    const Divider(height: 1, color: Color(BrandHex.tint5)),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Icon(
                          Icons.groups_outlined,
                          size: 16,
                          color: _mutedInk,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${t.duration} Journey',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: _mutedInk,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => _showStoryModal(t),
                          style: TextButton.styleFrom(
                            foregroundColor: _forestGreen,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: const Text(
                            'View Story',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          label: const Icon(
                            Icons.arrow_forward_rounded,
                            size: 15,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showStoryModal(TransformationModel item) {
    final uploaded = UpdatesService.formatShortDate(item.createdAt);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _cardBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: _sageBorder,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Transformation Journey',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: _headingInk,
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: _ivoryBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: _sageBorder),
                  ),
                  child: SizedBox(
                    height: 184,
                    child: Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: _BeforeAfterPhoto(
                              imageUrl: item.beforeImageUrl,
                              label: 'BEFORE',
                              badgeColor: Colors.black.withValues(alpha: 0.65),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: _BeforeAfterPhoto(
                              imageUrl: item.afterImageUrl,
                              label: 'AFTER',
                              badgeColor: _forestGreen,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (uploaded.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Uploaded on $uploaded',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _mutedInk,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Text(
                  item.memberName,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: _headingInk,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (item.weightLoss.isNotEmpty)
                      _DetailChip(
                        icon: Icons.auto_awesome_rounded,
                        label: item.weightLoss,
                        tint: _sageTint,
                        textColor: _forestGreen,
                      ),
                    _DetailChip(
                      icon: Icons.timer_outlined,
                      label: item.duration,
                      tint: _ivoryBg,
                      textColor: _mutedInk,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _ivoryBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _sageBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'STORY',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: _mutedInk,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        item.description.isNotEmpty
                            ? item.description
                            : 'No story details provided.',
                        style: const TextStyle(
                          fontSize: 14,
                          color: _headingInk,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(sheetCtx).pop(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _forestGreen,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Close Story',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildNewsList(List<BannerModel> items) {
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 16),
      itemBuilder: (context, index) {
        final b = items[index];
        return Container(
          decoration: BoxDecoration(
            color: _cardBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _sageBorder),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: b.imageUrl.isEmpty
                    ? _MediaPlaceholder(icon: Icons.campaign_rounded)
                    : Image.network(
                        b.imageUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) =>
                            _MediaPlaceholder(icon: Icons.campaign_rounded),
                      ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      b.title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: _headingInk,
                      ),
                    ),
                    if (b.description.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        b.description,
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: _mutedInk,
                          height: 1.45,
                        ),
                      ),
                    ],
                    if (b.linkUrl.trim().isNotEmpty) ...[
                      const SizedBox(height: 10),
                      TextButton.icon(
                        onPressed: () => _openExternalUrl(b.linkUrl),
                        style: TextButton.styleFrom(
                          foregroundColor: _forestGreen,
                          padding: EdgeInsets.zero,
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        icon: const Icon(Icons.open_in_new_rounded, size: 15),
                        label: const Text(
                          'Read more',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildOffersList(List<OfferModel> items) {
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 14),
      itemBuilder: (context, index) {
        final o = items[index];
        final isPercent = o.discountType.toLowerCase() == 'percentage';
        final discountBadge = o.discountValue.trim().isEmpty
            ? ''
            : isPercent
                ? '${o.discountValue}% OFF'
                : '₹${o.discountValue} OFF';

        return Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: _cardBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _sageBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _sageTint,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.local_offer_rounded,
                      color: _forestGreen,
                      size: 20,
                    ),
                  ),
                  const Spacer(),
                  if (discountBadge.isNotEmpty)
                    Text(
                      discountBadge,
                      style: const TextStyle(
                        color: _forestGreen,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                o.title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: _headingInk,
                ),
              ),
              if (o.description.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  o.description,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: _mutedInk,
                    height: 1.4,
                  ),
                ),
              ],
              if (o.code.trim().isNotEmpty) ...[
                const SizedBox(height: 14),
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: o.code.trim()));
                    _showFeedback('Coupon code copied');
                  },
                  child: CustomPaint(
                    painter: _DashedRoundedRectPainter(
                      color: _dashedBorder,
                      radius: 12,
                      strokeWidth: 1.1,
                    ),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: _ivoryBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          const Text(
                            'COUPON CODE',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: _mutedInk,
                              letterSpacing: 0.9,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  o.code.trim(),
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: _headingInk,
                                    letterSpacing: 1.4,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Icon(
                                Icons.copy_rounded,
                                size: 16,
                                color: _forestGreen,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildTestimonialsList(List<TestimonialModel> items) {
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 14),
      itemBuilder: (context, index) {
        final t = items[index];
        final initial = t.memberName.trim().isNotEmpty
            ? t.memberName.trim()[0].toUpperCase()
            : 'M';
        final clampedRating = t.rating.clamp(0, 5);

        return Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: _cardBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _sageBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _TestimonialAvatar(
                    imageUrl: t.imageUrl,
                    initial: initial,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.memberName,
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: _headingInk,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: List.generate(
                            5,
                            (i) => Icon(
                              Icons.star_rounded,
                              size: 16,
                              color: i < clampedRating
                                  ? const Color(0xFFF59E0B)
                                  : const Color(0xFFDDE3DE),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.format_quote_rounded,
                    color: _sageIllustFill,
                    size: 32,
                  ),
                ],
              ),
              if (t.text.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  '"${t.text}"',
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: _mutedInk,
                    fontStyle: FontStyle.italic,
                    height: 1.45,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildSocialLinks(List<SocialLinkModel> items) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            const spacing = 12.0;
            final cardWidth = (constraints.maxWidth - spacing) / 2;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: items.map((s) {
                return SizedBox(
                  width: cardWidth,
                  child: Material(
                    color: _cardBg,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: const BorderSide(color: _sageBorder),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => _openExternalUrl(s.url),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 20,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: _sageTint,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Icon(
                                _socialIconFor(s.platform),
                                color: _forestGreen,
                                size: 24,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              s.platform,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: _headingInk,
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Wrap(
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 4,
                              runSpacing: 2,
                              children: [
                                Text(
                                  'Connect',
                                  style: TextStyle(
                                    color: _forestGreen,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Icon(
                                  Icons.open_in_new_rounded,
                                  size: 13,
                                  color: _forestGreen,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }

  IconData _socialIconFor(String platform) {
    final lower = platform.toLowerCase();
    if (lower.contains('youtube') || lower.contains('video')) {
      return Icons.play_circle_outline_rounded;
    }
    if (lower.contains('facebook')) {
      return Icons.public_rounded;
    }
    if (lower.contains('whatsapp') || lower.contains('chat')) {
      return Icons.chat_bubble_outline_rounded;
    }
    if (lower.contains('instagram') || lower.contains('photo')) {
      return Icons.camera_alt_outlined;
    }
    return Icons.share_rounded;
  }
}

class _BeforeAfterPhoto extends StatelessWidget {
  final String imageUrl;
  final String label;
  final Color badgeColor;

  const _BeforeAfterPhoto({
    required this.imageUrl,
    required this.label,
    required this.badgeColor,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (imageUrl.isEmpty)
          const _MediaPlaceholder(icon: Icons.image_outlined)
        else
          Image.network(
            imageUrl,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) =>
                const _MediaPlaceholder(icon: Icons.image_outlined),
          ),
        Positioned(
          top: 8,
          left: 8,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: badgeColor,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MediaPlaceholder extends StatelessWidget {
  final IconData icon;
  const _MediaPlaceholder({required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(BrandHex.tint9),
      alignment: Alignment.center,
      child: Icon(
        icon,
        color: const Color(0xFF7B9882),
        size: 30,
      ),
    );
  }
}

class _TestimonialAvatar extends StatelessWidget {
  final String imageUrl;
  final String initial;

  const _TestimonialAvatar({
    required this.imageUrl,
    required this.initial,
  });

  @override
  Widget build(BuildContext context) {
    if (imageUrl.isEmpty) {
      return _fallbackAvatar();
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 44,
        height: 44,
        child: Image.network(
          imageUrl,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _fallbackAvatar(),
        ),
      ),
    );
  }

  Widget _fallbackAvatar() {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: const Color(BrandHex.tint5),
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: const TextStyle(
          color: Color(BrandHex.primary),
          fontSize: 17,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _DetailChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color tint;
  final Color textColor;

  const _DetailChip({
    required this.icon,
    required this.label,
    required this.tint,
    required this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(BrandHex.tint7)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: textColor),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _DashedRoundedRectPainter extends CustomPainter {
  final Color color;
  final double radius;
  final double strokeWidth;

  _DashedRoundedRectPainter({
    required this.color,
    required this.radius,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        strokeWidth / 2,
        strokeWidth / 2,
        size.width - strokeWidth,
        size.height - strokeWidth,
      ),
      Radius.circular(radius),
    );

    final path = Path()..addRRect(rrect);
    const dashLength = 5.0;
    const gapLength = 4.0;

    for (final metric in path.computeMetrics()) {
      double distance = 0;
      while (distance < metric.length) {
        final next = math.min(distance + dashLength, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dashLength + gapLength;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRoundedRectPainter oldDelegate) {
    return color != oldDelegate.color ||
        radius != oldDelegate.radius ||
        strokeWidth != oldDelegate.strokeWidth;
  }
}

class _TransformationsEmptyPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const forest = Color(BrandHex.primary);
    const softSage = Color(BrandHex.tint8);
    const paleSage = Color(BrandHex.tint9);
    const midSage = Color(0xFF9AC5A4);

    // Back tilted photo frame (soft sage)
    canvas.save();
    canvas.translate(size.width * 0.61, size.height * 0.44);
    canvas.rotate(0.22);
    final backRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-27, -23, 54, 46),
      const Radius.circular(8),
    );
    canvas.drawRRect(backRect, Paint()..color = paleSage);
    canvas.drawRRect(
      backRect,
      Paint()
        ..color = softSage
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-20, -16, 40, 32),
        const Radius.circular(5),
      ),
      Paint()..color = softSage.withValues(alpha: 0.7),
    );
    canvas.restore();

    // Front tilted photo frame (crisp white + forest green border)
    canvas.save();
    canvas.translate(size.width * 0.36, size.height * 0.52);
    canvas.rotate(-0.12);
    final frontRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-29, -24, 58, 48),
      const Radius.circular(8),
    );
    canvas.drawRRect(frontRect, Paint()..color = Colors.white);
    canvas.drawRRect(
      frontRect,
      Paint()
        ..color = forest
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6,
    );
    final innerRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-22, -17, 44, 34),
      const Radius.circular(5),
    );
    canvas.drawRRect(innerRect, Paint()..color = paleSage);

    // Hill silhouette inside front frame
    final hills = Path()
      ..moveTo(-22, 17)
      ..lineTo(-10, 2)
      ..lineTo(-1, 9)
      ..lineTo(10, -2)
      ..lineTo(22, 17)
      ..close();
    canvas.drawPath(hills, Paint()..color = softSage);
    canvas.drawCircle(const Offset(11, -8), 4.5, Paint()..color = midSage);
    canvas.restore();

    // Small sage leaf accent near bottom right of front card
    canvas.save();
    canvas.translate(size.width * 0.62, size.height * 0.80);
    final leafPaint = Paint()..color = const Color(0xFF4F9460);
    final leaf1 = Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(-8, -10, 1, -15)
      ..quadraticBezierTo(7, -8, 0, 0);
    canvas.drawPath(leaf1, leafPaint);
    final leaf2 = Path()
      ..moveTo(0, -1)
      ..quadraticBezierTo(10, -8, 15, 0)
      ..quadraticBezierTo(8, 5, 0, -1);
    canvas.drawPath(leaf2, Paint()..color = const Color(0xFF2B6F3E));
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _SocialEmptyPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const forest = Color(BrandHex.primary);
    const softSage = Color(BrandHex.tintStrong);

    // Left link in soft sage
    canvas.save();
    canvas.translate(size.width * 0.37, size.height * 0.48);
    canvas.rotate(-0.48);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-24, -14, 48, 28),
        const Radius.circular(14),
      ),
      Paint()
        ..color = softSage
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8.5,
    );
    canvas.restore();

    // Right link in forest green
    canvas.save();
    canvas.translate(size.width * 0.60, size.height * 0.60);
    canvas.rotate(-0.48);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-22, -13, 44, 26),
        const Radius.circular(13),
      ),
      Paint()
        ..color = forest
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8.5,
    );
    canvas.restore();

    // Accent spark ticks at top-right
    final tickPaint = Paint()
      ..color = const Color(0xFF3E8E55)
      ..strokeWidth = 2.8
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(size.width * 0.67, size.height * 0.16),
      Offset(size.width * 0.67, size.height * 0.25),
      tickPaint,
    );
    canvas.drawLine(
      Offset(size.width * 0.77, size.height * 0.22),
      Offset(size.width * 0.72, size.height * 0.28),
      tickPaint,
    );
    canvas.drawLine(
      Offset(size.width * 0.80, size.height * 0.33),
      Offset(size.width * 0.72, size.height * 0.34),
      tickPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
