import 'dart:io';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';
import '../membership_theme.dart';
import '../models/nutra_membership_model.dart';
import 'member_receipt_models.dart';
import 'member_receipt_pdf.dart';

class PreparedMemberReceipt {
  final MemberReceiptData data;
  final ReceiptLoadedAssets assets;
  final Uint8List pdfBytes;

  const PreparedMemberReceipt({
    required this.data,
    required this.assets,
    required this.pdfBytes,
  });
}

/// Fetches the official payment receipt payload, fresh clinic branding from
/// `/api/hr/settings` (Brand Assets & Footer), downloads image/PDF assets,
/// and produces the single canonical PDF byte buffer shared identically across
/// preview, download, and print.
class MemberReceiptService {
  static Future<Map<String, dynamic>?> fetchOfficialReceipt({
    required String paymentId,
    required String memberId,
    ReceiptPayloadFetcher? onFetchReceipt,
  }) async {
    if (onFetchReceipt != null) {
      return onFetchReceipt(paymentId, memberId);
    }

    final List<String> endpoints = [
      if (paymentId.trim().isNotEmpty)
        ApiConstants.nutraPublicReceiptByPaymentId(paymentId.trim()),
      if (paymentId.trim().isNotEmpty)
        ApiConstants.nutraReceiptByPaymentHistory(paymentId.trim()),
      if (memberId.trim().isNotEmpty)
        ApiConstants.nutraPublicReceiptByMemberId(memberId.trim()),
      if (memberId.trim().isNotEmpty)
        ApiConstants.nutraReceiptByMember(memberId.trim()),
    ];

    for (final endpoint in endpoints) {
      try {
        final res = await ApiService.get(endpoint);
        if (res.data is Map) {
          final map = Map<String, dynamic>.from(res.data as Map);
          if (map['success'] != false) {
            final data = map['data'];
            if (data is Map) {
              return Map<String, dynamic>.from(data);
            }
            return map;
          }
        }
      } catch (_) {
        // Try next candidate endpoint
      }
    }
    return null;
  }

  /// Always reads fresh settings (no long-lived cache) so letterhead
  /// replacements or "Content only" updates take effect on the next open.
  static Future<Map<String, dynamic>?> fetchFreshBrandingSettings({
    ClinicBrandingFetcher? onFetchBrandingSettings,
  }) async {
    if (onFetchBrandingSettings != null) {
      return onFetchBrandingSettings();
    }

    Map<String, dynamic>? hrData;
    try {
      final res = await ApiService.get(ApiConstants.hrSettings);
      if (res.data is Map && res.data['data'] is Map) {
        hrData = Map<String, dynamic>.from(res.data['data'] as Map);
      }
    } catch (_) {}

    // Fill missing organization contact identity from org-profile if HR settings
    // did not return them, without overriding Branding & Theme logoUrl if present.
    final bool needsName = hrData == null ||
        ((hrData['companyName'] ?? '').toString().trim().isEmpty);
    if (needsName) {
      try {
        final orgRes = await ApiService.get(ApiConstants.nutraOrgProfile);
        if (orgRes.data is Map) {
          final rawBody = Map<String, dynamic>.from(orgRes.data as Map);
          final dynamic inner = rawBody['published'] ?? rawBody['data'];
          if (inner is Map) {
            final orgMap = Map<String, dynamic>.from(inner);
            if (hrData == null) {
              hrData = orgMap;
            } else {
              final merged = Map<String, dynamic>.from(hrData);
              if ((merged['companyName'] ?? '').toString().trim().isEmpty &&
                  (orgMap['companyName'] ?? '').toString().trim().isNotEmpty) {
                merged['companyName'] = orgMap['companyName'];
              }
              hrData = merged;
            }
          }
        }
      } catch (_) {}
    }

    return hrData;
  }

  static Future<Uint8List?> fetchBytes(
    String url, {
    ReceiptAssetFetcher? onFetchAssetBytes,
  }) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return null;
    if (onFetchAssetBytes != null) {
      return onFetchAssetBytes(trimmed);
    }

    try {
      if (trimmed.startsWith('data:')) {
        final uriData = Uri.parse(trimmed).data;
        return uriData?.contentAsBytes();
      }
      final res = await ApiService.download(
        trimmed,
        queryParams: {
          '_t': DateTime.now().millisecondsSinceEpoch,
        },
      );
      final bytes = res.data;
      if (bytes != null && bytes.isNotEmpty) {
        return Uint8List.fromList(bytes);
      }
    } catch (_) {
      try {
        final fallbackDio = Dio(
          BaseOptions(
            responseType: ResponseType.bytes,
            connectTimeout: const Duration(seconds: 15),
            receiveTimeout: const Duration(seconds: 20),
          ),
        );
        final r = await fallbackDio.get<List<int>>(trimmed);
        if (r.data != null && r.data!.isNotEmpty) {
          return Uint8List.fromList(r.data!);
        }
      } catch (_) {}
    }
    return null;
  }

  static bool _isValidPdfBytes(Uint8List? bytes) {
    if (bytes == null || bytes.length < 5) return false;
    // "%PDF-"
    return bytes[0] == 0x25 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x44 &&
        bytes[3] == 0x46 &&
        bytes[4] == 0x2D;
  }

  static Future<PreparedMemberReceipt> loadAndBuild({
    required PaymentHistoryItem payment,
    required NutraMemberProfileModel memberProfile,
    ReceiptPayloadFetcher? onFetchReceipt,
    ClinicBrandingFetcher? onFetchBrandingSettings,
    ReceiptAssetFetcher? onFetchAssetBytes,
  }) async {
    final results = await Future.wait<Map<String, dynamic>?>([
      fetchOfficialReceipt(
        paymentId: payment.id,
        memberId: memberProfile.id,
        onFetchReceipt: onFetchReceipt,
      ),
      fetchFreshBrandingSettings(
        onFetchBrandingSettings: onFetchBrandingSettings,
      ),
    ]);

    final data = MemberReceiptData.resolve(
      payment: payment,
      memberProfile: memberProfile,
      receiptPayload: results[0],
      hrSettings: results[1],
    );

    // 1. Prefer backend-provided official PDF if available and valid
    if (data.officialPdfUrl.isNotEmpty) {
      final serverPdf = await fetchBytes(
        data.officialPdfUrl,
        onFetchAssetBytes: onFetchAssetBytes,
      );
      if (_isValidPdfBytes(serverPdf)) {
        return PreparedMemberReceipt(
          data: data,
          assets: const ReceiptLoadedAssets(),
          pdfBytes: serverPdf!,
        );
      }
    }

    // 2. Otherwise fetch brand assets fresh and generate canonical PDF matching web template
    final assetFutures = await Future.wait<Uint8List?>([
      data.branding.logoUrl.isNotEmpty
          ? fetchBytes(data.branding.logoUrl, onFetchAssetBytes: onFetchAssetBytes)
          : Future<Uint8List?>.value(null),
      data.branding.letterheadMode == ReceiptLetterheadMode.digitalLetterhead &&
              data.branding.letterheadBgUrl.isNotEmpty
          ? fetchBytes(
              data.branding.letterheadBgUrl,
              onFetchAssetBytes: onFetchAssetBytes,
            )
          : Future<Uint8List?>.value(null),
      data.branding.signatureUrl.isNotEmpty
          ? fetchBytes(
              data.branding.signatureUrl,
              onFetchAssetBytes: onFetchAssetBytes,
            )
          : Future<Uint8List?>.value(null),
    ]);

    final assets = ReceiptLoadedAssets(
      logoBytes: assetFutures[0],
      letterheadBytes: assetFutures[1],
      signatureBytes: assetFutures[2],
    );

    final pdfBytes = await MemberReceiptPdfBuilder.build(data, assets: assets);
    return PreparedMemberReceipt(
      data: data,
      assets: assets,
      pdfBytes: pdfBytes,
    );
  }

  /// Opens the device's save flow pre-filled with `Receipt-<receipt-number>.pdf`.
  static Future<bool> downloadReceiptPdf(
    Uint8List pdfBytes,
    String filename, {
    ReceiptPdfDownloader? onDownloadPdf,
  }) async {
    if (onDownloadPdf != null) {
      return onDownloadPdf(pdfBytes, filename);
    }

    try {
      final savedUri = await FilePicker.saveFile(
        dialogTitle: 'Save Payment Receipt',
        fileName: filename,
        mimeType: 'application/pdf',
        bytes: pdfBytes,
      );
      if (savedUri == null) return false;
      // On desktop platforms saveFile returns a file URI without writing bytes itself.
      if (!kIsWeb && savedUri.scheme == 'file') {
        final file = File.fromUri(savedUri);
        if (!await file.exists() || (await file.length()) == 0) {
          await file.writeAsBytes(pdfBytes, flush: true);
        }
      }
      return true;
    } on UnimplementedError {
      return Printing.sharePdf(bytes: pdfBytes, filename: filename);
    } catch (_) {
      return Printing.sharePdf(bytes: pdfBytes, filename: filename);
    }
  }

  /// Opens the native system print dialog using the exact same [pdfBytes].
  static Future<bool> printReceiptPdf(
    Uint8List pdfBytes,
    String filename, {
    ReceiptPdfPrinter? onPrintPdf,
  }) async {
    if (onPrintPdf != null) {
      return onPrintPdf(pdfBytes, filename);
    }
    return Printing.layoutPdf(
      name: filename,
      format: PdfPageFormat.a4,
      onLayout: (_) async => pdfBytes,
    );
  }
}
