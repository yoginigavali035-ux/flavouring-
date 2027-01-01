import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/feedback_model.dart';

typedef FeedbackHistoryFetcher = Future<List<FeedbackModel>> Function();

class FeedbackHistoryTab extends StatelessWidget {
  final List<FeedbackModel> items;
  final bool isLoading;
  final String? errorDetail;
  final Future<void> Function() onRefresh;

  const FeedbackHistoryTab({
    super.key,
    required this.items,
    required this.isLoading,
    required this.errorDetail,
    required this.onRefresh,
  });

  static const Color _forestGreen = Color(BrandHex.primary);
  static const Color _deepTeal = Color(0xFF0A6C56);
  static const Color _cardBg = Colors.white;
  static const Color _borderColor = Color(BrandHex.tint7);
  static const Color _headingInk = Color(BrandHex.ink);
  static const Color _mutedInk = Color(0xFF5D6C63);
  static const Color _mintTint = Color(BrandHex.tint9);

  Color _statusBg(String status) {
    switch (status.trim().toLowerCase()) {
      case 'resolved':
        return const Color(BrandHex.tintFresh);
      case 'reviewed':
        return const Color(0xFFE0F2FE);
      default:
        return const Color(0xFFFFEDD5);
    }
  }

  Color _statusFg(String status) {
    switch (status.trim().toLowerCase()) {
      case 'resolved':
        return _forestGreen;
      case 'reviewed':
        return const Color(0xFF0369A1);
      default:
        return const Color(0xFFB45309);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: _forestGreen,
      backgroundColor: _cardBg,
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        children: [
          _buildHeaderRow(),
          const SizedBox(height: 14),
          if (isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 64),
              child: Center(
                child: CircularProgressIndicator(color: _forestGreen),
              ),
            )
          else if (errorDetail != null)
            _buildErrorCard(errorDetail!)
          else if (items.isEmpty)
            _buildEmptyCard()
          else
            ...List.generate(items.length, (index) {
              return Padding(
                padding: EdgeInsets.only(
                  bottom: index == items.length - 1 ? 0 : 12,
                ),
                child: _buildHistoryCard(items[index]),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildHeaderRow() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Support history',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: _headingInk,
                  letterSpacing: -0.2,
                ),
              ),
              SizedBox(height: 2),
              Text(
                'Track the status of your submissions.',
                style: TextStyle(
                  fontSize: 13.5,
                  color: _mutedInk,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        TextButton.icon(
          onPressed: isLoading ? null : onRefresh,
          style: TextButton.styleFrom(
            foregroundColor: _deepTeal,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: const Icon(Icons.refresh_rounded, size: 17),
          label: const Text(
            'Refresh',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      decoration: BoxDecoration(
        color: _cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _borderColor),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 108,
            height: 82,
            child: CustomPaint(painter: _EmptyEnvelopePainter()),
          ),
          const SizedBox(height: 20),
          const Text(
            'No submissions yet',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: _headingInk,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Your feedback and complaints will appear here after you submit them.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13.5,
              color: _mutedInk,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorCard(String detail) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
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
            size: 40,
          ),
          const SizedBox(height: 10),
          const Text(
            'Couldn’t load support history',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17.5,
              fontWeight: FontWeight.w800,
              color: _headingInk,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            detail,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13.5,
              color: _mutedInk,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          ElevatedButton(
            onPressed: onRefresh,
            style: ElevatedButton.styleFrom(
              backgroundColor: _deepTeal,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 11),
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
    );
  }

  Widget _buildHistoryCard(FeedbackModel item) {
    String formattedDate = '';
    if (item.createdAt.isNotEmpty) {
      final parsed = DateTime.tryParse(item.createdAt);
      if (parsed != null) {
        formattedDate =
            DateFormat('MMM d, yyyy • h:mm a').format(parsed.toLocal());
      }
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: _statusBg(item.status),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  item.status,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: _statusFg(item.status),
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF3F6F4),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: _borderColor),
                ),
                child: Text(
                  item.type,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: _headingInk,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _mintTint,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  item.category,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: _forestGreen,
                  ),
                ),
              ),
            ],
          ),
          if (formattedDate.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              formattedDate,
              style: const TextStyle(
                fontSize: 12,
                color: _mutedInk,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            item.subject,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: _headingInk,
            ),
          ),
          if (item.description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              item.description,
              style: const TextStyle(
                fontSize: 13.5,
                color: _mutedInk,
                height: 1.45,
              ),
            ),
          ],
          if (item.trainerName != null || item.adminNotes != null) ...[
            const SizedBox(height: 12),
            const Divider(height: 1, color: Color(BrandHex.tint5)),
            const SizedBox(height: 10),
            if (item.trainerName != null)
              Row(
                children: [
                  const Icon(
                    Icons.person_outline_rounded,
                    size: 16,
                    color: _mutedInk,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Trainer: ${item.trainerName}',
                      style: const TextStyle(
                        fontSize: 13,
                        color: _headingInk,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            if (item.adminNotes != null) ...[
              if (item.trainerName != null) const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _mintTint,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(BrandHex.tint8)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Admin Response',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: _forestGreen,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.adminNotes!,
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: _headingInk,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _EmptyEnvelopePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const forest = Color(BrandHex.primary);
    const mintBody = Color(BrandHex.tint2);
    const mintFlap = Color(BrandHex.tintFresh);
    const bubbleFill = Color(BrandHex.tintPale);

    final envelopeRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(size.width * 0.14, size.height * 0.28, 66, 46),
      const Radius.circular(8),
    );
    canvas.drawRRect(envelopeRect, Paint()..color = mintBody);

    final flapPath = Path()
      ..moveTo(size.width * 0.14 + 3, size.height * 0.28 + 3)
      ..lineTo(size.width * 0.14 + 33, size.height * 0.28 + 24)
      ..lineTo(size.width * 0.14 + 63, size.height * 0.28 + 3)
      ..close();
    canvas.drawPath(flapPath, Paint()..color = mintFlap);

    final stroke = Paint()
      ..color = forest
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeJoin = StrokeJoin.round;

    canvas.drawRRect(envelopeRect, stroke);
    final innerV = Path()
      ..moveTo(size.width * 0.14 + 2, size.height * 0.28 + 4)
      ..lineTo(size.width * 0.14 + 33, size.height * 0.28 + 25)
      ..lineTo(size.width * 0.14 + 64, size.height * 0.28 + 4);
    canvas.drawPath(innerV, stroke);

    final bubbleRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(size.width * 0.48, size.height * 0.08, 42, 26),
      const Radius.circular(13),
    );
    canvas.drawRRect(bubbleRect, Paint()..color = bubbleFill);
    canvas.drawRRect(bubbleRect, stroke);

    final tailPath = Path()
      ..moveTo(size.width * 0.56, size.height * 0.08 + 25)
      ..lineTo(size.width * 0.52, size.height * 0.08 + 33)
      ..lineTo(size.width * 0.63, size.height * 0.08 + 25);
    canvas.drawPath(tailPath, Paint()..color = bubbleFill);
    canvas.drawPath(tailPath, stroke);

    final dotPaint = Paint()..color = forest;
    const dotY = 19.5;
    canvas.drawCircle(Offset(size.width * 0.48 + 12, dotY), 2.1, dotPaint);
    canvas.drawCircle(Offset(size.width * 0.48 + 21, dotY), 2.1, dotPaint);
    canvas.drawCircle(Offset(size.width * 0.48 + 30, dotY), 2.1, dotPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
