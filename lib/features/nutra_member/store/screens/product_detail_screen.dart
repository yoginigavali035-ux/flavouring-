import 'package:nutraite/core/extensions/string_extension.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';
import '../models/gym_product_model.dart';
import '../store_theme.dart';

class ProductDetailScreen extends StatefulWidget {
  final String productId;
  final VoidCallback onCartUpdated;

  const ProductDetailScreen({super.key, required this.productId, required this.onCartUpdated});

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  bool _isLoading = true;
  String _error = '';
  GymProduct? _product;

  int _selectedImage = 0;
  int _quantity = 1;
  bool _isFavorite = false;
  bool _isAdding = false;

  @override
  void initState() {
    super.initState();
    _fetchProduct();
  }

  Future<void> _fetchProduct() async {
    setState(() { _isLoading = true; _error = ''; });
    try {
      final res = await ApiService.get(ApiConstants.gymProductDetail(widget.productId));
      if (res.data != null && res.data['success'] == true) {
        setState(() {
          _product = GymProduct.fromJson(res.data['data']);
        });
      } else {
        throw Exception('Failed to load product');
      }
    } catch (e) {
      setState(() => _error = 'Product details not found.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleAddToCart() async {
    if (_product == null || !_product!.inStock) return;
    setState(() => _isAdding = true);
    try {
      final res = await ApiService.post(ApiConstants.gymCartAdd, data: {
        'productId': widget.productId,
        'quantity': _quantity,
      });
      if (res.data['success'] == true) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle_outline, color: Colors.white),
                const SizedBox(width: 10),
                Text('Added $_quantity unit(s) to cart!'),
              ],
            ),
            backgroundColor: StoreTheme.forestGreen,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
        widget.onCartUpdated();
        if (mounted) {
          setState(() => _quantity = 1);
        }
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to add item to cart'), backgroundColor: Colors.redAccent, behavior: SnackBarBehavior.floating),
      );
    } finally {
      if (mounted) setState(() => _isAdding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    if (_isLoading) {
      return Scaffold(
        backgroundColor: StoreTheme.warmIvory,
        appBar: AppBar(backgroundColor: StoreTheme.forestGreen, foregroundColor: Colors.white, elevation: 0),
        body: const Center(child: CircularProgressIndicator(color: StoreTheme.forestGreen)),
      );
    }

    if (_error.isNotEmpty || _product == null) {
      return Scaffold(
        backgroundColor: StoreTheme.warmIvory,
        appBar: AppBar(backgroundColor: StoreTheme.forestGreen, foregroundColor: Colors.white, elevation: 0),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.inventory_2_outlined, size: 64, color: Colors.grey.shade300),
              const SizedBox(height: 16),
              Text('Product Not Found'.t, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: StoreTheme.darkGreenText)),
              const SizedBox(height: 8),
              ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(backgroundColor: StoreTheme.forestGreen, foregroundColor: Colors.white),
                child: const Text('Go Back'),
              ),
            ],
          ),
        ),
      );
    }

    final p = _product!;
    final images = p.media.isNotEmpty ? p.media : (p.image != null ? [p.image!] : <String>[]);

    return Scaffold(
      backgroundColor: StoreTheme.warmIvory,
      appBar: AppBar(
        foregroundColor: Colors.white,
        backgroundColor: StoreTheme.forestGreen,
        elevation: 0,
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded, color: Colors.white), onPressed: () => Navigator.pop(context)),
        actions: [
          IconButton(
            icon: Icon(_isFavorite ? Icons.favorite_rounded : Icons.favorite_outline_rounded, color: _isFavorite ? const Color(0xFFe11d48) : const Color(0xFF64748b)),
            onPressed: () => setState(() => _isFavorite = !_isFavorite),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Main Image Box
            Container(
              width: double.infinity,
              height: 320,
              decoration: BoxDecoration(color: StoreTheme.warmWhite, borderRadius: BorderRadius.circular(24), border: Border.all(color: StoreTheme.sageBorder)),
              clipBehavior: Clip.hardEdge,
              child: images.isNotEmpty
                  ? Image.network(images[_selectedImage], fit: BoxFit.contain, errorBuilder: (_, _, _) => const Icon(Icons.fitness_center_rounded, size: 80, color: StoreTheme.forestGreen))
                  : const Icon(Icons.inventory_2_outlined, size: 80, color: StoreTheme.forestGreen),
            ),
            const SizedBox(height: 16),

            // Thumbnails
            if (images.length > 1) ...[
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: images.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final imgUrl = entry.value;
                    final isSel = idx == _selectedImage;
                    return GestureDetector(
                      onTap: () => setState(() => _selectedImage = idx),
                      child: Container(
                        width: 64, height: 64,
                        margin: const EdgeInsets.only(right: 12),
                        decoration: BoxDecoration(color: StoreTheme.warmWhite, borderRadius: BorderRadius.circular(16), border: Border.all(color: isSel ? StoreTheme.forestGreen : StoreTheme.sageBorder, width: isSel ? 2 : 1)),
                        clipBehavior: Clip.hardEdge,
                        child: Image.network(imgUrl, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Icon(Icons.fitness_center_rounded, size: 20, color: StoreTheme.forestGreen)),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 24),
            ],

            // Category & Rating
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: StoreTheme.paleSage, borderRadius: BorderRadius.circular(10)),
                  child: Text(p.category.toUpperCase(), style: const TextStyle(color: StoreTheme.darkGreenText, fontWeight: FontWeight.bold, fontSize: 11, letterSpacing: 0.5)),
                ),
                Row(
                  children: [
                    const Icon(Icons.star_rounded, color: Colors.amber, size: 20),
                    const SizedBox(width: 4),
                    Text(p.rating.toStringAsFixed(1), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: StoreTheme.darkGreenText)),
                    const SizedBox(width: 4),
                    Text('(${p.reviewsCount} reviews)', style: const TextStyle(fontSize: 13, color: StoreTheme.mutedText)),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Title
            Text(p.name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: StoreTheme.darkGreenText)),
            const SizedBox(height: 16),

            // Price & Discount
            Row(
              children: [
                Text('₹${p.price.toStringAsFixed(0)}', style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: StoreTheme.forestGreen)),
                if (p.originalPrice != null && p.originalPrice! > p.price) ...[
                  const SizedBox(width: 12),
                  Text('₹${p.originalPrice!.toStringAsFixed(0)}', style: const TextStyle(fontSize: 18, color: Color(0xFF94a3b8), decoration: TextDecoration.lineThrough)),
                  const SizedBox(width: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: const Color(0xFFffe4e6), borderRadius: BorderRadius.circular(12)),
                    child: Text('${(((p.originalPrice! - p.price) / p.originalPrice!) * 100).round()}% OFF', style: const TextStyle(color: Color(0xFFe11d48), fontWeight: FontWeight.bold, fontSize: 12)),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 24),

            // In Stock banner
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: p.inStock ? StoreTheme.paleSage : const Color(0xFFfff1f2), borderRadius: BorderRadius.circular(16), border: Border.all(color: p.inStock ? StoreTheme.sageBorder : const Color(0xFFffe4e6))),
              child: Row(
                children: [
                  Icon(p.inStock ? Icons.check_circle_outline_rounded : Icons.cancel_outlined, color: p.inStock ? StoreTheme.forestGreen : const Color(0xFFe11d48)),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.inStock ? 'In Stock & Ready to Ship' : 'Currently Out of Stock', style: TextStyle(color: p.inStock ? StoreTheme.forestGreen : const Color(0xFFe11d48), fontWeight: FontWeight.bold, fontSize: 14)),
                      if (p.inStock)
                        Text('${p.quantity} units available', style: const TextStyle(color: StoreTheme.mutedText, fontSize: 12)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Description
            const Text('Description', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: StoreTheme.darkGreenText)),
            const SizedBox(height: 8),
            Text(p.description, style: const TextStyle(fontSize: 15, color: StoreTheme.mutedText, height: 1.5)),
            const SizedBox(height: 24),

            // Specifications
            if (p.brand != null || p.uom != null || p.weight != null) ...[
              const Text('Specifications', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: StoreTheme.darkGreenText)),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: StoreTheme.warmWhite, borderRadius: BorderRadius.circular(20), border: Border.all(color: StoreTheme.sageBorder)),
                child: Column(
                  children: [
                    if (p.brand != null) _specRow('Brand', p.brand!),
                    if (p.uom != null) _specRow('Unit', p.uom!),
                    if (p.weight != null) _specRow('Weight', '${p.weight} kg'),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],

            // Benefits checklist
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: StoreTheme.warmWhite, borderRadius: BorderRadius.circular(20), border: Border.all(color: StoreTheme.sageBorder)),
              child: Column(
                children: [
                  _benefitItem('🚚', 'Free shipping on orders over ₹500'),
                  const SizedBox(height: 10),
                  _benefitItem('↩️', '7-day easy return policy'),
                  const SizedBox(height: 10),
                  _benefitItem('✓', '100% authentic fitness products'),
                ],
              ),
            ),
            const SizedBox(height: 120), // Bottom padding
          ],
        ),
      ),
      bottomSheet: Container(
        padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.of(context).padding.bottom + 16),
        decoration: BoxDecoration(color: StoreTheme.warmWhite, boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 20, offset: const Offset(0, -4))]),
        child: Row(
          children: [
            // Qty selector
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: StoreTheme.paleSage, borderRadius: BorderRadius.circular(16), border: Border.all(color: StoreTheme.sageBorder)),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.remove_rounded, color: StoreTheme.darkGreenText, size: 20),
                    onPressed: () => setState(() => _quantity = _quantity > 1 ? _quantity - 1 : 1),
                    padding: EdgeInsets.zero, constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  ),
                  const SizedBox(width: 8),
                  Text('$_quantity', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: StoreTheme.darkGreenText)),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.add_rounded, color: StoreTheme.darkGreenText, size: 20),
                    onPressed: _quantity < p.quantity ? () => setState(() => _quantity++) : null,
                    padding: EdgeInsets.zero, constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            // Add button
            Expanded(
              child: ElevatedButton.icon(
                onPressed: !p.inStock || _isAdding ? null : _handleAddToCart,
                style: ElevatedButton.styleFrom(backgroundColor: StoreTheme.forestGreen, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), elevation: 0),
                icon: _isAdding ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Icon(Icons.shopping_cart_outlined, size: 20),
                label: Text(_isAdding ? 'Adding...' : 'Add to Cart • ₹${(p.price * _quantity).toStringAsFixed(0)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _specRow(String label, String val) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: StoreTheme.mutedText, fontSize: 14)),
          Text(val, style: const TextStyle(color: StoreTheme.darkGreenText, fontWeight: FontWeight.bold, fontSize: 14)),
        ],
      ),
    );
  }

  Widget _benefitItem(String emoji, String text) {
    return Row(
      children: [
        Text(emoji, style: const TextStyle(fontSize: 18)),
        const SizedBox(width: 12),
        Text(text, style: const TextStyle(color: StoreTheme.mutedText, fontSize: 13, fontWeight: FontWeight.w500)),
      ],
    );
  }
}
