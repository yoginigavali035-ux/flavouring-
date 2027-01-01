import 'package:nutraite/core/brand/brand.dart';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:excel/excel.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/device_downloads.dart';

const List<String> kProductCategories = <String>[
  'Supplements',
  'Protein',
  'Energy Drinks',
  'Apparel',
  'Accessories',
  'Other',
];

IconData productCategoryIcon(String category) {
  switch (category) {
    case 'Supplements':
      return Icons.medication_outlined;
    case 'Protein':
      return Icons.fitness_center_rounded;
    case 'Energy Drinks':
      return Icons.bolt_rounded;
    case 'Apparel':
      return Icons.checkroom_outlined;
    case 'Accessories':
      return Icons.shopping_bag_outlined;
    case 'Other':
      return Icons.widgets_outlined;
    default:
      return Icons.grid_view_outlined;
  }
}

String resolveProductImageUrl(String? rawUrl) {
  final trimmed = (rawUrl ?? '').trim();
  if (trimmed.isEmpty) return '';
  if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
    return trimmed;
  }
  final path = trimmed.startsWith('/') ? trimmed : '/$trimmed';
  return '${ApiConstants.imageBaseUrl}$path';
}

double productToDouble(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString()) ?? 0;
}

int productToInt(dynamic v) {
  if (v == null) return 0;
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString()) ?? 0;
}

String formatProductAmount(dynamic v) {
  final d = productToDouble(v);
  final formatted = NumberFormat.decimalPattern('en_IN').format(d.round());
  return '₹$formatted';
}

String formatProductDate(dynamic raw) {
  if (raw == null) return 'N/A';
  try {
    return DateFormat('dd MMM yyyy').format(DateTime.parse(raw.toString()).toLocal());
  } catch (_) {
    return 'N/A';
  }
}

double productProfitMargin(dynamic price, dynamic cost) {
  final p = productToDouble(price);
  final c = productToDouble(cost);
  if (p <= 0) return 0;
  return ((p - c) / p) * 100;
}

abstract class ProductsRepository {
  Future<({List<Map<String, dynamic>> products, Map<String, dynamic> stats})>
      fetchInventory();

  Future<List<Map<String, dynamic>>> fetchMembers();

  Future<List<Map<String, dynamic>>> fetchOrders();

  Future<void> toggleStatus(String productId);

  Future<void> deleteProduct(String productId);

  Future<void> saveProduct({
    String? productId,
    required Map<String, dynamic> payload,
  });

  Future<void> createDirectSale(Map<String, dynamic> payload);

  Future<String> uploadProductImage({
    required Uint8List bytes,
    required String filename,
  });
}

class DefaultProductsRepository implements ProductsRepository {
  const DefaultProductsRepository();

  List<Map<String, dynamic>> _listOfMaps(dynamic raw) {
    if (raw is! List) return <Map<String, dynamic>>[];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  @override
  Future<({List<Map<String, dynamic>> products, Map<String, dynamic> stats})>
      fetchInventory() async {
    final results = await Future.wait([
      ApiService.get(ApiConstants.gymAdminProducts),
      ApiService.get(ApiConstants.gymAdminProductStats),
    ]);
    final products = _listOfMaps(results[0].data?['data']);
    final rawStats = results[1].data?['data'];
    final stats = rawStats is Map
        ? Map<String, dynamic>.from(rawStats)
        : <String, dynamic>{
            'totalProducts': products.length,
            'activeProducts': products.where((p) => p['isActive'] == true).length,
            'lowStockProducts': 0,
            'totalInventoryValue': 0,
          };
    return (products: products, stats: stats);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchMembers() async {
    final res = await ApiService.get(ApiConstants.nutraAdminMembers);
    return _listOfMaps(res.data?['data']);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchOrders() async {
    final res = await ApiService.get(ApiConstants.gymOrders);
    return _listOfMaps(res.data?['data']);
  }

  @override
  Future<void> toggleStatus(String productId) async {
    await ApiService.patch(ApiConstants.gymAdminProductToggle(productId));
  }

  @override
  Future<void> deleteProduct(String productId) async {
    await ApiService.delete(ApiConstants.gymAdminProductDelete(productId));
  }

  @override
  Future<void> saveProduct({
    String? productId,
    required Map<String, dynamic> payload,
  }) async {
    if (productId != null && productId.isNotEmpty) {
      await ApiService.put(
        ApiConstants.gymAdminProductUpdate(productId),
        data: payload,
      );
    } else {
      await ApiService.post(ApiConstants.gymAdminProducts, data: payload);
    }
  }

  @override
  Future<void> createDirectSale(Map<String, dynamic> payload) async {
    await ApiService.post(ApiConstants.gymAdminDirectSale, data: payload);
  }

  @override
  Future<String> uploadProductImage({
    required Uint8List bytes,
    required String filename,
  }) async {
    final form = FormData.fromMap({
      'files': MultipartFile.fromBytes(bytes, filename: filename),
    });
    final res = await ApiService.postFormData(
      ApiConstants.fileUpload,
      formData: form,
    );
    final data = res.data;
    if (data is Map) {
      final files = data['files'];
      if (files is List && files.isNotEmpty && files.first is Map) {
        final url = (files.first['url'] ?? '').toString().trim();
        if (url.isNotEmpty) return url;
      }
      final direct = (data['url'] ?? data['data']?['url'] ?? '').toString().trim();
      if (direct.isNotEmpty) return direct;
    }
    throw StateError('Image upload did not return a file URL.');
  }
}

const String kProductXlsxMime =
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

Future<SavedDownload> exportProductInventoryExcel(
  List<Map<String, dynamic>> products,
) async {
  final excel = Excel.createExcel();
  final defaultSheet = excel.getDefaultSheet();
  final sheet = excel['Product Inventory'];
  sheet.appendRow([
    TextCellValue('Product Name'),
    TextCellValue('SKU'),
    TextCellValue('Category'),
    TextCellValue('Selling Price (INR)'),
    TextCellValue('Cost Price (INR)'),
    TextCellValue('Quantity'),
    TextCellValue('Reorder Level'),
    TextCellValue('Status'),
    TextCellValue('Supplier'),
  ]);
  for (final p in products) {
    final active = p['isActive'] == true ? 'Active' : 'Inactive';
    sheet.appendRow([
      TextCellValue((p['name'] ?? '').toString()),
      TextCellValue((p['sku'] ?? '').toString()),
      TextCellValue((p['category'] ?? '').toString()),
      DoubleCellValue(productToDouble(p['price'])),
      DoubleCellValue(productToDouble(p['costPrice'])),
      IntCellValue(productToInt(p['quantity'])),
      IntCellValue(productToInt(p['reorderLevel'])),
      TextCellValue(active),
      TextCellValue((p['supplier'] ?? '').toString()),
    ]);
  }
  excel.setDefaultSheet('Product Inventory');
  if (defaultSheet != null && defaultSheet != 'Product Inventory') {
    excel.delete(defaultSheet);
  }
  final bytes = excel.encode();
  if (bytes == null) throw StateError('Failed to generate Excel file');
  final stamp = DateFormat('yyyy-MM-dd').format(DateTime.now());
  return DeviceDownloads.save(
    Uint8List.fromList(bytes),
    DeviceDownloads.safeFileName('${Brand.shortName}_Products_$stamp', extension: 'xlsx'),
    mimeType: kProductXlsxMime,
  );
}

Future<SavedDownload> exportProductSalesExcel(
  List<Map<String, dynamic>> saleRows,
) async {
  final excel = Excel.createExcel();
  final defaultSheet = excel.getDefaultSheet();
  final sheet = excel['Sales History'];
  sheet.appendRow([
    TextCellValue('Date'),
    TextCellValue('Member'),
    TextCellValue('Product'),
    TextCellValue('Quantity'),
    TextCellValue('Unit Price (INR)'),
    TextCellValue('Total (INR)'),
  ]);
  for (final r in saleRows) {
    sheet.appendRow([
      TextCellValue(formatProductDate(r['date'])),
      TextCellValue((r['memberName'] ?? '').toString()),
      TextCellValue((r['productName'] ?? '').toString()),
      IntCellValue(productToInt(r['quantity'])),
      DoubleCellValue(productToDouble(r['price'])),
      DoubleCellValue(productToDouble(r['total'])),
    ]);
  }
  excel.setDefaultSheet('Sales History');
  if (defaultSheet != null && defaultSheet != 'Sales History') {
    excel.delete(defaultSheet);
  }
  final bytes = excel.encode();
  if (bytes == null) throw StateError('Failed to generate Excel file');
  final stamp = DateFormat('yyyy-MM-dd').format(DateTime.now());
  return DeviceDownloads.save(
    Uint8List.fromList(bytes),
    DeviceDownloads.safeFileName('${Brand.shortName}_Product_Sales_$stamp', extension: 'xlsx'),
    mimeType: kProductXlsxMime,
  );
}
