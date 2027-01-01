import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

typedef SessionsListFetcher = Future<List<dynamic>> Function();
typedef AppointmentsListFetcher = Future<List<dynamic>> Function();
typedef AppointmentProvidersFetcher = Future<List<dynamic>> Function();
typedef SessionBookingSubmitter =
    Future<Map<String, dynamic>?> Function(Map<String, dynamic> payload);
typedef MemberTrainerFetcher = Future<Map<String, dynamic>?> Function();
typedef SessionJoinUrlFetcher = Future<String?> Function(String sessionId);
typedef AppointmentCanceller = Future<void> Function(String appointmentId);

/// Shared clinic palette, status helpers, date/time pickers, and illustrations
/// for the Nutricare Clinic member My Sessions & Appointments module.
class SessionsTheme {
  static const Color forestGreen = Color(BrandHex.primary);
  static const Color warmIvory = Color(0xFFF7F7F2);
  static const Color warmWhite = Color(0xFFFCFDF9);
  static const Color darkGreenText = Color(BrandHex.ink);
  static const Color mutedText = Color(BrandHex.inkMuted);
  static const Color heroMintBg = Color(BrandHex.tint9);
  static const Color paleSage = Color(BrandHex.tint1);
  static const Color sageBorder = Color(BrandHex.tint8);
  static const Color cardBorder = Color(BrandHex.tint6);
  static const Color mintSelectedFill = Color(BrandHex.tintFresh);
  static const Color limeAccent = Color(0xFF84CC16);
  static const Color purposeFieldBg = Color(BrandHex.tint9);
  static const Color disabledButtonBg = Color(0xFF9AB49F);
  static const Color errorBg = Color(0xFFFEE2E2);
  static const Color errorBorder = Color(0xFFFCA5A5);
  static const Color errorText = Color(0xFFB91C1C);

  static ThemeData pickerTheme(BuildContext context) {
    return ThemeData(
      useMaterial3: false,
      colorScheme: const ColorScheme.light(
        primary: forestGreen,
        onPrimary: Colors.white,
        surface: warmWhite,
        onSurface: darkGreenText,
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: forestGreen,
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      dialogTheme: const DialogThemeData(backgroundColor: warmWhite),
    );
  }

  /// Wraps Material date/time pickers with the clinic theme and caps extreme
  /// text scaling inside the fixed-width dialog so small (360px) screens do not overflow.
  static Widget pickerBuilder(BuildContext context, Widget? child) {
    final currentScale = MediaQuery.textScalerOf(context).scale(1.0);
    final safeScale = currentScale.clamp(0.85, 1.0).toDouble();
    return MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(safeScale)),
      child: Theme(
        data: pickerTheme(context),
        child: child ?? const SizedBox.shrink(),
      ),
    );
  }

  static String initialsForName(String name) {
    final cleaned = name
        .replaceAll(RegExp(r'^(dr|mr|ms|mrs)\.?\s+', caseSensitive: false), '')
        .trim();
    if (cleaned.isEmpty) return 'SP';
    final parts = cleaned
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
  }

  /// Normalizes server booking/appointment statuses for UI badges while preserving
  /// the clinic rule that pending requests display "Request sent".
  static String formatBookingStatus(String raw) {
    final upper = raw.trim().toUpperCase();
    switch (upper) {
      case 'REQUESTED':
      case 'PENDING':
      case 'REQUEST_SENT':
        return 'Request sent';
      case 'ACTIVE':
        return 'Live now';
      case 'ACCEPTED':
      case 'CONFIRMED':
        return 'Confirmed';
      case 'SCHEDULED':
        return 'Scheduled';
      case 'COMPLETED':
        return 'Completed';
      case 'CANCELLED':
        return 'Cancelled';
      case 'REJECTED':
        return 'Rejected';
      case 'EXPIRED':
        return 'Expired';
      default:
        if (upper.isEmpty) return 'Request sent';
        final lower = raw.trim().replaceAll('_', ' ').toLowerCase();
        return lower[0].toUpperCase() + lower.substring(1);
    }
  }

  static Color statusBg(String raw) {
    final upper = raw.trim().toUpperCase();
    switch (upper) {
      case 'ACTIVE':
      case 'ACCEPTED':
      case 'CONFIRMED':
      case 'SCHEDULED':
      case 'COMPLETED':
        return mintSelectedFill;
      case 'REQUESTED':
      case 'PENDING':
      case 'REQUEST_SENT':
        return const Color(0xFFFEF3C7);
      case 'REJECTED':
      case 'CANCELLED':
      case 'EXPIRED':
      case 'NO_SHOW':
        return errorBg;
      default:
        return paleSage;
    }
  }

  static Color statusFg(String raw) {
    final upper = raw.trim().toUpperCase();
    switch (upper) {
      case 'ACTIVE':
      case 'ACCEPTED':
      case 'CONFIRMED':
      case 'SCHEDULED':
      case 'COMPLETED':
        return forestGreen;
      case 'REQUESTED':
      case 'PENDING':
      case 'REQUEST_SENT':
        return const Color(0xFF92400E);
      case 'REJECTED':
      case 'CANCELLED':
      case 'EXPIRED':
      case 'NO_SHOW':
        return errorText;
      default:
        return darkGreenText;
    }
  }

  static DateTime? parseLocalDateTime(String isoOrRaw) {
    final trimmed = isoOrRaw.trim();
    if (trimmed.isEmpty) return null;
    final parsed = DateTime.tryParse(trimmed);
    if (parsed == null) return null;
    return parsed.isUtc ? parsed.toLocal() : parsed;
  }

  static String formatDateOnly(String isoOrRaw) {
    final local = parseLocalDateTime(isoOrRaw);
    if (local == null) return isoOrRaw.trim();
    return DateFormat('d MMM yyyy').format(local);
  }

  static String formatTimeOnly(String isoOrRaw) {
    final local = parseLocalDateTime(isoOrRaw);
    if (local == null) return '';
    return DateFormat('h:mm a').format(local);
  }

  static String formatDateTime(String isoOrRaw) {
    final local = parseLocalDateTime(isoOrRaw);
    if (local == null) return isoOrRaw.trim();
    return DateFormat('d MMM yyyy · h:mm a').format(local);
  }

  /// Resolves the meeting destination URL identically to web's
  /// `/nutra/video-coaching/:id?isAppointment=true` join flow.
  /// Origin of the web app that hosts the video-coaching call room.
  static const String webOrigin = 'https://acczite.in';

  static String buildAppointmentJoinUrl(
    String appointmentId, {
    dynamic responseData,
  }) {
    final defaultUrl =
        '$webOrigin/nutra/video-coaching/$appointmentId?isAppointment=true';
    String candidate = '';
    if (responseData is Map) {
      final data = responseData['data'] is Map
          ? responseData['data'] as Map
          : responseData;
      final session = data['session'] is Map ? data['session'] as Map : null;
      candidate =
          (data['url'] ??
                  data['meetingUrl'] ??
                  data['videoUrl'] ??
                  data['roomUrl'] ??
                  session?['meetingUrl'] ??
                  '')
              .toString()
              .trim();
    }
    if (candidate.isNotEmpty) {
      if (candidate.startsWith('/')) {
        return '$webOrigin$candidate';
      }
      final uri = Uri.tryParse(candidate);
      if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
        final host = uri.host.toLowerCase();
        if (host == 'localhost' || host == '127.0.0.1' || host == '0.0.0.0') {
          if (uri.path.contains('/nutra/video-coaching/')) {
            return defaultUrl;
          }
          return Uri.parse(
            '$webOrigin${uri.path}',
          ).replace(query: uri.query.isEmpty ? null : uri.query).toString();
        }
        // Backend `/nutra/session/join` persists `/nutra/video-coaching/:id`
        // without `?isAppointment=true`; align to the exact web call route.
        if (uri.path == '/nutra/video-coaching/$appointmentId' &&
            uri.queryParameters['isAppointment'] != 'true') {
          final nextParams = Map<String, String>.from(uri.queryParameters)
            ..['isAppointment'] = 'true';
          return uri.replace(queryParameters: nextParams).toString();
        }
        return candidate;
      }
      return '$webOrigin/$candidate';
    }
    return defaultUrl;
  }

  static String extractErrorMessage(
    Object error, {
    String fallback = 'Request failed. Please try again.',
  }) {
    try {
      final dyn = error as dynamic;
      final data = dyn?.response?.data;
      if (data is Map) {
        final msg = data['message'] ?? data['error'] ?? data['msg'];
        if (msg != null && msg.toString().trim().isNotEmpty) {
          return msg.toString().trim();
        }
      }
      final status = dyn?.response?.statusCode;
      if (status != null) {
        return 'Server error ($status). Please try again.';
      }
    } catch (_) {}

    final s = error.toString().replaceFirst('Exception: ', '').trim();
    if (s.isNotEmpty && !s.startsWith('Instance of ')) {
      return s;
    }
    return fallback;
  }
}

/// Empty-state video calendar illustration matching My Sessions Panel 1.
class SessionsEmptyVideoIllustration extends StatelessWidget {
  final double size;
  const SessionsEmptyVideoIllustration({super.key, this.size = 78});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _VideoCalendarPainter()),
    );
  }
}

class _VideoCalendarPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    canvas.drawCircle(
      Offset(w * 0.48, h * 0.48),
      w * 0.42,
      Paint()..color = SessionsTheme.paleSage.withValues(alpha: 0.7),
    );

    final cardRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.20, h * 0.24, w * 0.56, h * 0.52),
      const Radius.circular(10),
    );
    canvas.drawRRect(cardRect, Paint()..color = SessionsTheme.warmWhite);
    canvas.drawRRect(
      cardRect,
      Paint()
        ..color = const Color(BrandHex.primaryMuted)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );

    // Calendar rings
    final ringPaint = Paint()
      ..color = const Color(BrandHex.primaryMuted)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(w * 0.34, h * 0.19),
      Offset(w * 0.34, h * 0.29),
      ringPaint,
    );
    canvas.drawLine(
      Offset(w * 0.62, h * 0.19),
      Offset(w * 0.62, h * 0.29),
      ringPaint,
    );

    // Play triangle inside
    final play = Path()
      ..moveTo(w * 0.43, h * 0.43)
      ..lineTo(w * 0.56, h * 0.51)
      ..lineTo(w * 0.43, h * 0.59)
      ..close();
    canvas.drawPath(play, Paint()..color = const Color(0xFF5D9665));

    // Small green leaf at bottom right
    final leaf = Path()
      ..moveTo(w * 0.62, h * 0.78)
      ..quadraticBezierTo(w * 0.73, h * 0.59, w * 0.86, h * 0.64)
      ..quadraticBezierTo(w * 0.79, h * 0.82, w * 0.62, h * 0.78)
      ..close();
    canvas.drawPath(leaf, Paint()..color = const Color(0xFF4C9A57));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Empty-state calendar + leaf illustration matching My Appointments Panel 3.
class SessionsEmptyCalendarIllustration extends StatelessWidget {
  final double size;
  const SessionsEmptyCalendarIllustration({super.key, this.size = 88});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _CalendarGridPainter()),
    );
  }
}

class _CalendarGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    canvas.drawCircle(
      Offset(w * 0.48, h * 0.48),
      w * 0.42,
      Paint()..color = SessionsTheme.paleSage.withValues(alpha: 0.7),
    );

    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.20, h * 0.24, w * 0.56, h * 0.52),
      const Radius.circular(10),
    );
    canvas.drawRRect(body, Paint()..color = SessionsTheme.warmWhite);
    canvas.drawRRect(
      body,
      Paint()
        ..color = const Color(BrandHex.primaryMuted)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );

    final ringPaint = Paint()
      ..color = const Color(BrandHex.primaryMuted)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(w * 0.34, h * 0.19),
      Offset(w * 0.34, h * 0.29),
      ringPaint,
    );
    canvas.drawLine(
      Offset(w * 0.62, h * 0.19),
      Offset(w * 0.62, h * 0.29),
      ringPaint,
    );

    final dotPaint = Paint()..color = SessionsTheme.sageBorder;
    for (int r = 0; r < 2; r++) {
      for (int c = 0; c < 3; c++) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              w * (0.28 + c * 0.15),
              h * (0.43 + r * 0.13),
              w * 0.10,
              h * 0.08,
            ),
            const Radius.circular(3),
          ),
          dotPaint,
        );
      }
    }

    final leaf = Path()
      ..moveTo(w * 0.62, h * 0.78)
      ..quadraticBezierTo(w * 0.74, h * 0.58, w * 0.87, h * 0.63)
      ..quadraticBezierTo(w * 0.80, h * 0.82, w * 0.62, h * 0.78)
      ..close();
    canvas.drawPath(leaf, Paint()..color = const Color(0xFF4C9A57));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
