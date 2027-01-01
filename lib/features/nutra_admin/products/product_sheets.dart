import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../core/providers/auth_provider.dart';
import '../ui/admin_ui.dart';
import 'products_repository.dart';

Future<void> showProductDetailSheet({
  required BuildContext context,
  required Map<String, dynamic> product,
  required VoidCallback onEdit,
  required VoidCallback onSell,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _ProductDetailSheet(
      product: product,
      onEdit: onEdit,
      onSell: onSell,
    ),
  );
}

Future<void> showProductFormSheet({
  required BuildContext context,
  required ProductsRepository repository,
  Map<String, dynamic>? product,
  required void Function(String message) onSuccess,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _ProductFormSheet(
      repository: repository,
      product: product,
      onSuccess: onSuccess,
    ),
  );
}

Future<void> showDirectSaleSheet({
  required BuildContext context,
  required ProductsRepository repository,
  required List<Map<String, dynamic>> members,
  required List<Map<String, dynamic>> products,
  String? preselectedProductId,
  String? preselectedProductName,
  required VoidCallback onSuccess,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _DirectSaleSheet(
      repository: repository,
      members: members,
      products: products,
      preselectedProductId: preselectedProductId,
      preselectedProductName: preselectedProductName,
      onSuccess: onSuccess,
    ),
  );
}

class _SheetTopHeader extends StatelessWidget {
  const _SheetTopHeader({
    required this.icon,
    required this.title,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 4),
          child: Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AdminTokens.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 12, 12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AdminTokens.tealSoft,
                  borderRadius: BorderRadius.circular(11),
                ),
                alignment: Alignment.center,
                child: Icon(icon, color: AdminTokens.olive, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AdminTokens.text,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty)
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AdminTokens.sub,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, color: AdminTokens.text),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: AdminTokens.border),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Product Detail Sheet
// ─────────────────────────────────────────────────────────────────────────────
class _ProductDetailSheet extends StatelessWidget {
  const _ProductDetailSheet({
    required this.product,
    required this.onEdit,
    required this.onSell,
  });

  final Map<String, dynamic> product;
  final VoidCallback onEdit;
  final VoidCallback onSell;

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final qty = productToInt(product['quantity']);
    final reorder = productToInt(product['reorderLevel']);
    final isActive = product['isActive'] == true;
    final imageUrl = resolveProductImageUrl(product['image']?.toString());
    final margin = productProfitMargin(product['price'], product['costPrice']);
    final stockColor = qty == 0
        ? AdminTokens.error
        : (qty <= reorder ? AdminTokens.warning : AdminTokens.success);
    final stockLabel = qty == 0
        ? 'Out of Stock'
        : (qty <= reorder ? 'Low Stock' : 'In Stock');
    final stockBg = qty == 0
        ? AdminTokens.errorSoft
        : (qty <= reorder ? AdminTokens.warningSoft : AdminTokens.successSoft);

    final supplier = (product['supplier'] ?? '').toString().trim();
    final manufacturer = (product['manufacturer'] ?? '').toString().trim();
    final batch = (product['batchNumber'] ?? '').toString().trim();
    final description = (product['description'] ?? '').toString().trim();

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.96,
      expand: false,
      builder: (_, ctrl) => Column(
        children: [
          _SheetTopHeader(
            icon: Icons.inventory_2_outlined,
            title: (product['name'] ?? 'Product Details').toString(),
            subtitle: 'SKU: ${(product['sku'] ?? '—').toString()}',
          ),
          Expanded(
            child: SingleChildScrollView(
              controller: ctrl,
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (imageUrl.isNotEmpty) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.network(
                        imageUrl,
                        height: 180,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _pill(
                        (product['category'] ?? 'Other').toString(),
                        AdminTokens.olive,
                        AdminTokens.oliveSoft,
                      ),
                      _pill(stockLabel, stockColor, stockBg),
                      _pill(
                        isActive ? 'Active' : 'Inactive',
                        isActive ? AdminTokens.success : AdminTokens.error,
                        isActive ? AdminTokens.successSoft : AdminTokens.errorSoft,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _sectionCard('Pricing', Icons.currency_rupee_rounded, [
                    _infoTile(
                      'Selling Price',
                      formatProductAmount(product['price']),
                      AdminTokens.olive,
                      bold: true,
                    ),
                    _infoTile(
                      'Cost Price',
                      formatProductAmount(product['costPrice']),
                      AdminTokens.sub,
                    ),
                    _infoTile(
                      'Profit Margin',
                      '${margin.toStringAsFixed(1)}%',
                      AdminTokens.warning,
                      bold: true,
                    ),
                  ]),
                  const SizedBox(height: 12),
                  _sectionCard('Inventory', Icons.inventory_2_outlined, [
                    _infoTile('Current Stock', '$qty units', stockColor, bold: true),
                    _infoTile('Reorder Level', '$reorder units', AdminTokens.sub),
                    _infoTile('Stock Status', stockLabel, stockColor),
                  ]),
                  if (supplier.isNotEmpty ||
                      manufacturer.isNotEmpty ||
                      batch.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _sectionCard('Supply Info', Icons.local_shipping_outlined, [
                      if (supplier.isNotEmpty)
                        _infoTile('Supplier', supplier, AdminTokens.text),
                      if (manufacturer.isNotEmpty)
                        _infoTile('Manufacturer', manufacturer, AdminTokens.text),
                      if (batch.isNotEmpty)
                        _infoTile('Batch Number', batch, AdminTokens.text),
                    ]),
                  ],
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _sectionCard('Description', Icons.description_outlined, [
                      Text(
                        description,
                        style: const TextStyle(
                          fontSize: 13.5,
                          height: 1.45,
                          color: AdminTokens.sub,
                        ),
                      ),
                    ]),
                  ],
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: AdminTokens.border)),
              ),
              child: Row(
                children: [
                  if (isActive && qty > 0) ...[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(context);
                          onSell();
                        },
                        style: adminSecondaryButtonStyle(foreground: AdminTokens.olive),
                        icon: const Icon(Icons.shopping_cart_outlined, size: 17),
                        label: const Text('Sell'),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        onEdit();
                      },
                      style: adminPrimaryButtonStyle(),
                      icon: const Icon(Icons.edit_outlined, size: 17),
                      label: const Text('Edit Product'),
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

  Widget _pill(String label, Color fg, Color bg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: fg),
        ),
      );

  Widget _sectionCard(String title, IconData icon, List<Widget> children) =>
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AdminTokens.background,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AdminTokens.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: AdminTokens.olive),
                const SizedBox(width: 6),
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                    color: AdminTokens.text,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ...children,
          ],
        ),
      );

  Widget _infoTile(String label, String value, Color valueColor, {bool bold = false}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontSize: 12.5, color: AdminTokens.sub),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: TextStyle(
                  fontSize: bold ? 14.5 : 13,
                  fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                  color: valueColor,
                ),
              ),
            ),
          ],
        ),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// Add / Edit Product Form Sheet (Panels 3 & 4)
// ─────────────────────────────────────────────────────────────────────────────
class _ProductFormSheet extends StatefulWidget {
  const _ProductFormSheet({
    required this.repository,
    this.product,
    required this.onSuccess,
  });

  final ProductsRepository repository;
  final Map<String, dynamic>? product;
  final void Function(String message) onSuccess;

  @override
  State<_ProductFormSheet> createState() => _ProductFormSheetState();
}

class _ProductFormSheetState extends State<_ProductFormSheet> {
  final _nameCtrl = TextEditingController();
  final _skuCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _costCtrl = TextEditingController();
  final _qtyCtrl = TextEditingController();
  final _reorderCtrl = TextEditingController();
  final _supplierCtrl = TextEditingController();
  final _manufacturerCtrl = TextEditingController();
  final _batchCtrl = TextEditingController();
  final _imageCtrl = TextEditingController();

  String _category = 'Supplements';
  bool _submitting = false;
  bool _uploadingImage = false;
  String? _formError;

  bool get _isEditing => widget.product != null;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    if (p != null) {
      _nameCtrl.text = (p['name'] ?? '').toString();
      _skuCtrl.text = (p['sku'] ?? '').toString();
      _descCtrl.text = (p['description'] ?? '').toString();
      _priceCtrl.text = (p['price'] ?? '').toString();
      _costCtrl.text = (p['costPrice'] ?? '').toString();
      _qtyCtrl.text = (p['quantity'] ?? '').toString();
      _reorderCtrl.text = (p['reorderLevel'] ?? '').toString();
      _supplierCtrl.text = (p['supplier'] ?? '').toString();
      _manufacturerCtrl.text = (p['manufacturer'] ?? '').toString();
      _batchCtrl.text = (p['batchNumber'] ?? '').toString();
      _imageCtrl.text = (p['image'] ?? '').toString();
      final cat = (p['category'] ?? 'Supplements').toString();
      _category = kProductCategories.contains(cat) ? cat : 'Other';
    }
  }

  @override
  void dispose() {
    for (final c in [
      _nameCtrl,
      _skuCtrl,
      _descCtrl,
      _priceCtrl,
      _costCtrl,
      _qtyCtrl,
      _reorderCtrl,
      _supplierCtrl,
      _manufacturerCtrl,
      _batchCtrl,
      _imageCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickAndUploadImage() async {
    if (_uploadingImage) return;
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        if (!mounted) return;
        setState(() => _formError = 'Image exceeds 5MB limit.');
        return;
      }
      if (!mounted) return;
      setState(() {
        _uploadingImage = true;
        _formError = null;
      });
      final uploadedUrl = await widget.repository.uploadProductImage(
        bytes: bytes,
        filename: picked.name.isEmpty ? 'product.jpg' : picked.name,
      );
      if (!mounted) return;
      setState(() => _imageCtrl.text = uploadedUrl);
    } catch (e) {
      if (!mounted) return;
      setState(() => _formError = 'Could not upload image. You can paste a URL instead.');
    } finally {
      if (mounted) setState(() => _uploadingImage = false);
    }
  }

  Future<void> _submit() async {
    String? err;
    if (_nameCtrl.text.trim().isEmpty) {
      err = 'Product name is required';
    } else if (_skuCtrl.text.trim().isEmpty) {
      err = 'SKU is required';
    } else if (double.tryParse(_priceCtrl.text.trim()) == null) {
      err = 'Valid selling price is required';
    } else if (double.tryParse(_costCtrl.text.trim()) == null) {
      err = 'Valid cost price is required';
    } else if (int.tryParse(_qtyCtrl.text.trim()) == null) {
      err = 'Valid quantity is required';
    } else if (int.tryParse(_reorderCtrl.text.trim()) == null) {
      err = 'Valid reorder level is required';
    }

    if (err != null) {
      setState(() => _formError = err);
      return;
    }

    setState(() {
      _formError = null;
      _submitting = true;
    });

    try {
      final payload = <String, dynamic>{
        'name': _nameCtrl.text.trim(),
        'sku': _skuCtrl.text.trim(),
        'category': _category,
        'description': _descCtrl.text.trim(),
        'price': double.parse(_priceCtrl.text.trim()),
        'costPrice': double.parse(_costCtrl.text.trim()),
        'quantity': int.parse(_qtyCtrl.text.trim()),
        'reorderLevel': int.parse(_reorderCtrl.text.trim()),
        'supplier': _supplierCtrl.text.trim(),
        'manufacturer': _manufacturerCtrl.text.trim(),
        'batchNumber': _batchCtrl.text.trim(),
        if (_imageCtrl.text.trim().isNotEmpty) 'image': _imageCtrl.text.trim(),
      };

      await widget.repository.saveProduct(
        productId: _isEditing ? (widget.product!['_id'] ?? '').toString() : null,
        payload: payload,
      );

      if (mounted) {
        Navigator.pop(context);
        widget.onSuccess(
          _isEditing ? 'Product updated successfully' : 'Product added successfully',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _formError = 'Failed to ${_isEditing ? 'update' : 'add'} product.',
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final previewUrl = resolveProductImageUrl(_imageCtrl.text);

    return DraggableScrollableSheet(
      initialChildSize: 0.92,
      minChildSize: 0.55,
      maxChildSize: 0.97,
      expand: false,
      builder: (_, ctrl) => Padding(
        padding: EdgeInsets.only(bottom: keyboardInset),
        child: Column(
          children: [
            _SheetTopHeader(
              icon: _isEditing ? Icons.edit_outlined : Icons.inventory_2_outlined,
              title: _isEditing ? 'Edit Product' : 'Add New Product',
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final twoCols = constraints.maxWidth >= 300;
                  return SingleChildScrollView(
                    controller: ctrl,
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_formError != null) ...[
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AdminTokens.errorSoft,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: AdminTokens.error.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Text(
                              _formError!,
                              style: const TextStyle(
                                color: AdminTokens.error,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],
                        const AdminFieldLabel('Product Name', required: true),
                        TextField(
                          key: const ValueKey('product_name_field'),
                          controller: _nameCtrl,
                          textInputAction: TextInputAction.next,
                          decoration: adminInput(
                            hint: 'Enter product name',
                            icon: Icons.sell_outlined,
                          ),
                        ),
                        const SizedBox(height: 14),
                        const AdminFieldLabel('SKU', required: true),
                        TextField(
                          key: const ValueKey('product_sku_field'),
                          controller: _skuCtrl,
                          textInputAction: TextInputAction.next,
                          decoration: adminInput(
                            hint: 'Enter SKU',
                            icon: Icons.qr_code_2_rounded,
                          ),
                        ),
                        const SizedBox(height: 14),
                        const AdminFieldLabel('Category', required: true),
                        AdminSelectField<String>(
                          value: _category,
                          icon: productCategoryIcon(_category),
                          options: [
                            for (final c in kProductCategories)
                              AdminOption(c, c, icon: productCategoryIcon(c)),
                          ],
                          onChanged: (v) => setState(() => _category = v),
                        ),
                        const SizedBox(height: 14),
                        _responsivePair(
                          twoCols: twoCols,
                          left: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const AdminFieldLabel('Selling Price (₹)', required: true),
                              TextField(
                                key: const ValueKey('product_price_field'),
                                controller: _priceCtrl,
                                keyboardType: const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                decoration: adminInput(
                                  hint: '0.00',
                                  icon: Icons.currency_rupee_rounded,
                                ),
                              ),
                            ],
                          ),
                          right: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const AdminFieldLabel('Cost Price (₹)', required: true),
                              TextField(
                                key: const ValueKey('product_cost_field'),
                                controller: _costCtrl,
                                keyboardType: const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                decoration: adminInput(
                                  hint: '0.00',
                                  icon: Icons.currency_rupee_rounded,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        _responsivePair(
                          twoCols: twoCols,
                          left: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const AdminFieldLabel('Quantity', required: true),
                              TextField(
                                key: const ValueKey('product_qty_field'),
                                controller: _qtyCtrl,
                                keyboardType: TextInputType.number,
                                decoration: adminInput(
                                  hint: '0',
                                  icon: Icons.inventory_2_outlined,
                                ),
                              ),
                            ],
                          ),
                          right: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const AdminFieldLabel('Reorder Level', required: true),
                              TextField(
                                key: const ValueKey('product_reorder_field'),
                                controller: _reorderCtrl,
                                keyboardType: TextInputType.number,
                                decoration: adminInput(
                                  hint: '0',
                                  icon: Icons.warning_amber_rounded,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        const AdminFieldLabel('Supplier'),
                        TextField(
                          controller: _supplierCtrl,
                          textInputAction: TextInputAction.next,
                          decoration: adminInput(
                            hint: 'Enter supplier',
                            icon: Icons.local_shipping_outlined,
                          ),
                        ),
                        const SizedBox(height: 14),
                        const AdminFieldLabel('Manufacturer'),
                        TextField(
                          controller: _manufacturerCtrl,
                          textInputAction: TextInputAction.next,
                          decoration: adminInput(
                            hint: 'Enter manufacturer',
                            icon: Icons.factory_outlined,
                          ),
                        ),
                        const SizedBox(height: 14),
                        const AdminFieldLabel('Batch Number'),
                        TextField(
                          controller: _batchCtrl,
                          textInputAction: TextInputAction.next,
                          decoration: adminInput(
                            hint: 'Enter batch number (optional)',
                            icon: Icons.tag_rounded,
                          ),
                        ),
                        const SizedBox(height: 14),
                        const AdminFieldLabel('Product Image'),
                        InkWell(
                          onTap: _pickAndUploadImage,
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 18,
                            ),
                            decoration: BoxDecoration(
                              color: AdminTokens.background,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AdminTokens.border),
                            ),
                            child: _uploadingImage
                                ? const Column(
                                    children: [
                                      SizedBox(
                                        width: 24,
                                        height: 24,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.2,
                                          color: AdminTokens.olive,
                                        ),
                                      ),
                                      SizedBox(height: 8),
                                      Text(
                                        'Uploading image...',
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: AdminTokens.sub,
                                        ),
                                      ),
                                    ],
                                  )
                                : previewUrl.isNotEmpty
                                    ? Row(
                                        children: [
                                          ClipRRect(
                                            borderRadius: BorderRadius.circular(8),
                                            child: Image.network(
                                              previewUrl,
                                              width: 56,
                                              height: 56,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, _, _) => Container(
                                                width: 56,
                                                height: 56,
                                                color: AdminTokens.oliveSoft,
                                                child: const Icon(
                                                  Icons.image_outlined,
                                                  color: AdminTokens.olive,
                                                ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          const Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  'Product image attached',
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 13.5,
                                                    color: AdminTokens.text,
                                                  ),
                                                ),
                                                SizedBox(height: 2),
                                                Text(
                                                  'Tap to choose a different image',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color: AdminTokens.sub,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          IconButton(
                                            tooltip: 'Remove image',
                                            onPressed: () =>
                                                setState(() => _imageCtrl.clear()),
                                            icon: const Icon(
                                              Icons.close_rounded,
                                              color: AdminTokens.error,
                                              size: 18,
                                            ),
                                          ),
                                        ],
                                      )
                                    : const Column(
                                        children: [
                                          Icon(
                                            Icons.image_outlined,
                                            size: 32,
                                            color: AdminTokens.sub,
                                          ),
                                          SizedBox(height: 8),
                                          Text(
                                            'Tap to upload image',
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w700,
                                              color: AdminTokens.text,
                                            ),
                                          ),
                                          SizedBox(height: 2),
                                          Text(
                                            'PNG, JPG or GIF (Max 5MB)',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: AdminTokens.muted,
                                            ),
                                          ),
                                        ],
                                      ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _imageCtrl,
                          onChanged: (_) => setState(() {}),
                          decoration: adminInput(
                            hint: 'Or paste image URL (optional)',
                            icon: Icons.link_rounded,
                          ),
                        ),
                        const SizedBox(height: 14),
                        const AdminFieldLabel('Description'),
                        TextField(
                          controller: _descCtrl,
                          maxLines: 3,
                          decoration: adminInput(
                            hint: 'Enter brief description...',
                            icon: Icons.description_outlined,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: AdminTokens.border)),
                ),
                child: SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton(
                    key: const ValueKey('product_submit_btn'),
                    onPressed: _submitting ? null : _submit,
                    style: adminPrimaryButtonStyle(),
                    child: _submitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.2,
                            ),
                          )
                        : Text(
                            _isEditing ? 'Update Product' : 'Add Product',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _responsivePair({
    required bool twoCols,
    required Widget left,
    required Widget right,
  }) {
    if (!twoCols) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [left, const SizedBox(height: 14), right],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: left),
        const SizedBox(width: 12),
        Expanded(child: right),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Direct Sale Sheet (Panel 5)
// ─────────────────────────────────────────────────────────────────────────────
class _DirectSaleSheet extends StatefulWidget {
  const _DirectSaleSheet({
    required this.repository,
    required this.members,
    required this.products,
    this.preselectedProductId,
    this.preselectedProductName,
    required this.onSuccess,
  });

  final ProductsRepository repository;
  final List<Map<String, dynamic>> members;
  final List<Map<String, dynamic>> products;
  final String? preselectedProductId;
  final String? preselectedProductName;
  final VoidCallback onSuccess;

  @override
  State<_DirectSaleSheet> createState() => _DirectSaleSheetState();
}

class _DirectSaleSheetState extends State<_DirectSaleSheet> {
  String _memberId = '';
  String _memberLabel = '';
  String _productId = '';
  String _paymentMethod = 'cash';
  final _qtyCtrl = TextEditingController(text: '1');
  final _taxCtrl = TextEditingController(text: '0');
  final _notesCtrl = TextEditingController();
  final _memberSearch = TextEditingController();

  bool _memberDropdownOpen = false;
  bool _submitting = false;
  String? _formError;

  @override
  void initState() {
    super.initState();
    if (widget.preselectedProductId != null &&
        widget.preselectedProductId!.isNotEmpty) {
      final exists = widget.products.any(
        (p) => (p['_id'] ?? '').toString() == widget.preselectedProductId,
      );
      if (exists) {
        _productId = widget.preselectedProductId!;
        _notesCtrl.text =
            'Direct sale for ${widget.preselectedProductName ?? ''}'.trim();
      }
    }
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _taxCtrl.dispose();
    _notesCtrl.dispose();
    _memberSearch.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _filteredMembers {
    final q = _memberSearch.text.trim().toLowerCase();
    if (q.isEmpty) return widget.members;
    return widget.members.where((m) {
      final n = (m['name'] ?? m['fullName'] ?? '').toString().toLowerCase();
      final mobile = (m['mobile'] ?? m['phone'] ?? '').toString().toLowerCase();
      return n.contains(q) || mobile.contains(q);
    }).toList();
  }

  Map<String, dynamic>? get _selectedProduct {
    if (_productId.isEmpty) return null;
    for (final p in widget.products) {
      if ((p['_id'] ?? '').toString() == _productId) return p;
    }
    return null;
  }

  Future<void> _submit() async {
    final qty = int.tryParse(_qtyCtrl.text.trim()) ?? 0;
    final taxPct = double.tryParse(_taxCtrl.text.trim()) ?? 0;

    if (_memberId.isEmpty) {
      setState(() => _formError = 'Please select a member');
      return;
    }
    if (_productId.isEmpty) {
      setState(() => _formError = 'Please select a product');
      return;
    }
    if (qty <= 0) {
      setState(() => _formError = 'Quantity must be at least 1');
      return;
    }
    final prod = _selectedProduct;
    if (prod != null) {
      final stock = productToInt(prod['quantity']);
      if (qty > stock) {
        setState(() => _formError = 'Insufficient stock. Available: $stock');
        return;
      }
    }

    setState(() {
      _formError = null;
      _submitting = true;
    });
    try {
      await widget.repository.createDirectSale({
        'memberId': _memberId,
        'items': [
          {'productId': _productId, 'quantity': qty},
        ],
        'paymentMethod': _paymentMethod,
        'taxPercentage': taxPct,
        'notes': _notesCtrl.text.trim(),
      });
      if (mounted) {
        Navigator.pop(context);
        widget.onSuccess();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _formError = 'Failed to create direct sale. Please retry.');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final selectedProd = _selectedProduct;
    final qty = int.tryParse(_qtyCtrl.text.trim()) ?? 1;
    final taxPct = double.tryParse(_taxCtrl.text.trim()) ?? 0;
    final unitPrice =
        selectedProd == null ? 0.0 : productToDouble(selectedProd['price']);
    final subtotal = unitPrice * (qty > 0 ? qty : 0);
    final total = subtotal + (subtotal * (taxPct > 0 ? taxPct : 0) / 100);

    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      minChildSize: 0.55,
      maxChildSize: 0.96,
      expand: false,
      builder: (_, ctrl) => Padding(
        padding: EdgeInsets.only(bottom: keyboardInset),
        child: Column(
          children: [
            const _SheetTopHeader(
              icon: Icons.shopping_cart_outlined,
              title: 'Sell Product to Member',
            ),
            Expanded(
              child: SingleChildScrollView(
                controller: ctrl,
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_formError != null) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AdminTokens.errorSoft,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: AdminTokens.error.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Text(
                          _formError!,
                          style: const TextStyle(
                            color: AdminTokens.error,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    const AdminFieldLabel('Select Member', required: true),
                    InkWell(
                      key: const ValueKey('sell_member_selector'),
                      onTap: () => setState(
                        () => _memberDropdownOpen = !_memberDropdownOpen,
                      ),
                      borderRadius: BorderRadius.circular(AdminTokens.fieldRadius),
                      child: InputDecorator(
                        isEmpty: _memberLabel.isEmpty,
                        decoration: adminInput(
                          hint: 'Choose member',
                          icon: Icons.person_outline_rounded,
                          suffix: Icon(
                            _memberDropdownOpen
                                ? Icons.keyboard_arrow_up_rounded
                                : Icons.keyboard_arrow_down_rounded,
                            color: AdminTokens.sub,
                          ),
                        ),
                        child: Text(
                          _memberLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AdminTokens.text,
                          ),
                        ),
                      ),
                    ),
                    AdminAnimatedSize(
                      child: _memberDropdownOpen
                          ? Container(
                              margin: const EdgeInsets.only(top: 8),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AdminTokens.background,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AdminTokens.border),
                              ),
                              child: Column(
                                children: [
                                  TextField(
                                    key: const ValueKey('sell_member_search'),
                                    controller: _memberSearch,
                                    onChanged: (_) => setState(() {}),
                                    decoration: adminInput(
                                      hint: 'Search member name or phone...',
                                      icon: Icons.search_rounded,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(maxHeight: 180),
                                    child: _filteredMembers.isEmpty
                                        ? const Padding(
                                            padding: EdgeInsets.all(12),
                                            child: Text(
                                              'No members found',
                                              style: TextStyle(
                                                color: AdminTokens.muted,
                                                fontSize: 13,
                                              ),
                                            ),
                                          )
                                        : ListView.builder(
                                            shrinkWrap: true,
                                            itemCount: _filteredMembers.length,
                                            itemBuilder: (_, i) {
                                              final m = _filteredMembers[i];
                                              final id = (m['_id'] ?? m['id'] ?? '').toString();
                                              final name = (m['name'] ?? m['fullName'] ?? 'Member').toString();
                                              final selected = id == _memberId;
                                              return InkWell(
                                                borderRadius: BorderRadius.circular(8),
                                                onTap: () => setState(() {
                                                  _memberId = id;
                                                  _memberLabel = name;
                                                  _memberDropdownOpen = false;
                                                }),
                                                child: Container(
                                                  padding: const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 9,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: selected
                                                        ? AdminTokens.tealSoft
                                                        : Colors.transparent,
                                                    borderRadius: BorderRadius.circular(8),
                                                  ),
                                                  child: Row(
                                                    children: [
                                                      CircleAvatar(
                                                        radius: 14,
                                                        backgroundColor:
                                                            AdminTokens.oliveSoft,
                                                        child: Text(
                                                          name.isNotEmpty
                                                              ? name[0].toUpperCase()
                                                              : 'M',
                                                          style: const TextStyle(
                                                            color: AdminTokens.olive,
                                                            fontWeight: FontWeight.w700,
                                                            fontSize: 12,
                                                          ),
                                                        ),
                                                      ),
                                                      const SizedBox(width: 10),
                                                      Expanded(
                                                        child: Text(
                                                          name,
                                                          maxLines: 1,
                                                          overflow: TextOverflow.ellipsis,
                                                          style: const TextStyle(
                                                            fontSize: 13.5,
                                                            fontWeight: FontWeight.w600,
                                                            color: AdminTokens.text,
                                                          ),
                                                        ),
                                                      ),
                                                      if (selected)
                                                        const Icon(
                                                          Icons.check_rounded,
                                                          size: 18,
                                                          color: AdminTokens.olive,
                                                        ),
                                                    ],
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                  ),
                                ],
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                    const SizedBox(height: 14),
                    const AdminFieldLabel('Product', required: true),
                    AdminSelectField<String>(
                      key: const ValueKey('sell_product_select'),
                      value: _productId.isEmpty ? null : _productId,
                      hint: 'Choose product',
                      icon: Icons.inventory_2_outlined,
                      options: [
                        for (final p in widget.products)
                          AdminOption(
                            (p['_id'] ?? '').toString(),
                            '${(p['name'] ?? '').toString()} (Stock: ${productToInt(p['quantity'])})',
                            icon: productCategoryIcon((p['category'] ?? '').toString()),
                          ),
                      ],
                      onChanged: (v) => setState(() => _productId = v),
                    ),
                    const SizedBox(height: 14),
                    const AdminFieldLabel('Quantity', required: true),
                    TextField(
                      key: const ValueKey('sell_qty_field'),
                      controller: _qtyCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setState(() {}),
                      decoration: adminInput(hint: '1', icon: Icons.tag_rounded),
                    ),
                    const SizedBox(height: 14),
                    const AdminFieldLabel('Payment Method', required: true),
                    AdminSelectField<String>(
                      value: _paymentMethod,
                      icon: Icons.credit_card_outlined,
                      options: const [
                        AdminOption('cash', 'Cash', icon: Icons.payments_outlined),
                        AdminOption('upi', 'UPI', icon: Icons.qr_code_scanner_rounded),
                        AdminOption('card', 'Card', icon: Icons.credit_card_outlined),
                        AdminOption(
                          'bank_transfer',
                          'Bank Transfer',
                          icon: Icons.account_balance_outlined,
                        ),
                      ],
                      onChanged: (v) => setState(() => _paymentMethod = v),
                    ),
                    const SizedBox(height: 14),
                    const AdminFieldLabel('Tax %'),
                    TextField(
                      key: const ValueKey('sell_tax_field'),
                      controller: _taxCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {}),
                      decoration: adminInput(hint: '0', icon: Icons.percent_rounded),
                    ),
                    const SizedBox(height: 14),
                    const AdminFieldLabel('Notes'),
                    TextField(
                      controller: _notesCtrl,
                      maxLines: 3,
                      decoration: adminInput(
                        hint: 'Optional notes...',
                        icon: Icons.description_outlined,
                      ),
                    ),
                    if (selectedProd != null && qty > 0) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AdminTokens.oliveSoft.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AdminTokens.border),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Estimated Total ($qty × ${formatProductAmount(unitPrice)})',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: AdminTokens.sub,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              formatProductAmount(total),
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: AdminTokens.olive,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: AdminTokens.border)),
                ),
                child: SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton.icon(
                    key: const ValueKey('sell_confirm_btn'),
                    onPressed: _submitting ? null : _submit,
                    style: adminPrimaryButtonStyle(),
                    icon: _submitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Icon(Icons.shopping_cart_outlined, size: 19),
                    label: Text(
                      _submitting ? 'Processing...' : 'Confirm Sale',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
