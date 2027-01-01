import 'package:flutter/material.dart';
import 'package:nutraite/core/brand/brand.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/constants/api_constants.dart';
import '../models/gym_product_model.dart';
import '../models/gym_cart_model.dart';
import '../screens/product_detail_screen.dart';
import 'package:nutraite/core/extensions/string_extension.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:provider/provider.dart';

class ProductsTab extends StatefulWidget {
  final VoidCallback onViewCart;
  const ProductsTab({Key? key, required this.onViewCart}) : super(key: key);

  @override
  State<ProductsTab> createState() => _ProductsTabState();
}

class _ProductsTabState extends State<ProductsTab> {
  bool _isLoading = true;
  String _error = '';
  List<GymProduct> _products = [];
  GymCart _cart = GymCart.empty();

  String _selectedCategory = 'All';
  String _searchQuery = '';
  List<String> _categories = ['All'];

  Set<String> _updatingIds = {};

  static const _teal = Color(BrandHex.staff);

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData() async {
    setState(() { _isLoading = true; _error = ''; });
    try {
      final results = await Future.wait([
        ApiService.get('${ApiConstants.gymProducts}?limit=100').catchError((_) => null),
        ApiService.get(ApiConstants.gymCart).catchError((_) => null),
      ]);

      final prodRes = results[0];
      final cartRes = results[1];

      List<GymProduct> prods = [];
      Set<String> cats = {};
      if (prodRes?.data != null && prodRes!.data['success'] == true) {
        final rawList = prodRes.data['data'] is List ? prodRes.data['data'] : [];
        prods = (rawList as List).map((e) => GymProduct.fromJson(e)).toList();
        for (var p in prods) {
          if (p.category.isNotEmpty) cats.add(p.category);
        }
      }

      GymCart userCart = GymCart.empty();
      if (cartRes?.data != null && cartRes!.data['success'] == true) {
        userCart = GymCart.fromJson(cartRes.data['data'] ?? {});
      }

      setState(() {
        _products = prods;
        _categories = ['All', ...cats.toList()..sort()];
        _cart = userCart;
      });
    } catch (e) {
      setState(() => _error = 'Failed to load products.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _refreshCart() async {
    try {
      final cartRes = await ApiService.get(ApiConstants.gymCart);
      if (cartRes.data != null && cartRes.data['success'] == true) {
        setState(() {
          _cart = GymCart.fromJson(cartRes.data['data'] ?? {});
        });
      }
    } catch (_) {}
  }

  int _getCartQty(String pId) {
    for (var item in _cart.items) {
      if (item.productId == pId) return item.quantity;
    }
    return 0;
  }

  Future<void> _handleAddToCart(String pId) async {
    setState(() => _updatingIds.add(pId));
    try {
      final res = await ApiService.post(ApiConstants.gymCartAdd, data: {
        'productId': pId,
        'quantity': 1,
      });
      if (res.data['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Row(
              children: [
                Icon(Icons.check_circle_outline, color: Colors.white),
                SizedBox(width: 10),
                Text('Added to cart!'),
              ],
            ),
            backgroundColor: _teal,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
        await _refreshCart();
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: const Text('Failed to add item to cart'), backgroundColor: Colors.redAccent, behavior: SnackBarBehavior.floating),
      );
    } finally {
      if (mounted) setState(() => _updatingIds.remove(pId));
    }
  }

  Future<void> _handleUpdateQty(String pId, int newQty) async {
    setState(() => _updatingIds.add(pId));
    try {
      if (newQty <= 0) {
        await ApiService.delete(ApiConstants.gymCartRemove, data: {'productId': pId});
      } else {
        await ApiService.put(ApiConstants.gymCartUpdate, data: {'productId': pId, 'quantity': newQty});
      }
      await _refreshCart();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: const Text('Failed to update quantity'), backgroundColor: Colors.redAccent, behavior: SnackBarBehavior.floating),
      );
    } finally {
      if (mounted) setState(() => _updatingIds.remove(pId));
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final filtered = _products.where((p) {
      final matchSearch = p.name.toLowerCase().contains(_searchQuery.toLowerCase());
      final matchCat = _selectedCategory == 'All' || p.category.toLowerCase() == _selectedCategory.toLowerCase();
      return matchSearch && matchCat;
    }).toList();

    return _isLoading
        ? const Center(child: CircularProgressIndicator(color: _teal))
        : RefreshIndicator(
            onRefresh: _fetchData,
            color: _teal,
            child: Stack(
              children: [
                SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_error.isNotEmpty) ...[
                        Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(12)), child: Text(_error, style: TextStyle(color: Colors.red.shade800))),
                        const SizedBox(height: 16),
                      ],

                      // Header Banner
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(colors: [Color(BrandHex.staff), Color(0xFF13b4a0)]),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [BoxShadow(color: _teal.withOpacity(0.3), blurRadius: 15, offset: const Offset(0, 6))],
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: const BoxDecoration(color: Colors.white24, shape: BoxShape.circle),
                              child: const Icon(Icons.shopping_bag_rounded, color: Colors.white, size: 36),
                            ),
                            const SizedBox(width: 16),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Store', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
                                  SizedBox(height: 4),
                                  Text('Premium fitness gear, apparel & supplements', style: TextStyle(color: Colors.white70, fontSize: 13)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Search and Filter Bar
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFe2e8f0)), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 10, offset: const Offset(0, 4))]),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                              decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFe2e8f0))),
                              child: Row(
                                children: [
                                  const Icon(Icons.search_rounded, color: Color(0xFF94a3b8), size: 20),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: TextField(
                                      onChanged: (val) => setState(() => _searchQuery = val),
                                      style: const TextStyle(fontSize: 14),
                                      decoration: const InputDecoration(hintText: 'Search products by name...', border: InputBorder.none, hintStyle: TextStyle(color: Color(0xFF94a3b8))),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            const Text('Category', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
                            const SizedBox(height: 8),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: _categories.map((cat) => _catFilterBtn(cat)).toList(),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      if (filtered.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFe2e8f0))),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.inventory_2_outlined, size: 48, color: Colors.grey.shade300),
                              SizedBox(height: 16),
                              Text('No products found'.t, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
                              const SizedBox(height: 8),
                              const Text('Try adjusting your search or category filter.', style: TextStyle(fontSize: 13, color: Color(0xFF94a3b8))),
                            ],
                          ),
                        )
                      else
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 16, crossAxisSpacing: 16, childAspectRatio: 0.65),
                          itemCount: filtered.length,
                          itemBuilder: (ctx, idx) {
                            final p = filtered[idx];
                            final cartQty = _getCartQty(p.id);
                            final isUpdating = _updatingIds.contains(p.id);

                            return InkWell(
                              onTap: () {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => ProductDetailScreen(productId: p.id, onCartUpdated: _refreshCart)));
                              },
                              borderRadius: BorderRadius.circular(20),
                              child: Container(
                                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.grey.shade200), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 10, offset: const Offset(0, 4))]),
                                clipBehavior: Clip.hardEdge,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // Image frame
                                    Expanded(
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          Container(
                                            decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(BrandHex.staffTint), Color(BrandHex.staffTintStrong)])),
                                            child: p.image != null
                                                ? Image.network(p.image!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.fitness_center_rounded, size: 40, color: _teal))
                                                : const Icon(Icons.inventory_2_outlined, size: 40, color: _teal),
                                          ),
                                          if (!p.inStock)
                                            Container(
                                              color: Colors.black.withOpacity(0.6),
                                              alignment: Alignment.center,
                                              child: const Text('OUT OF STOCK', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                                            ),
                                          if (p.lowStock)
                                            Positioned(
                                              bottom: 8, left: 8,
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                decoration: BoxDecoration(color: Colors.red.shade700, borderRadius: BorderRadius.circular(10)),
                                                child: const Text('Low Stock', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                                              ),
                                            ),
                                          if (p.originalPrice != null && p.originalPrice! > p.price)
                                            Positioned(
                                              top: 8, right: 8,
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                decoration: BoxDecoration(color: const Color(0xFFe11d48), borderRadius: BorderRadius.circular(10)),
                                                child: Text('${(((p.originalPrice! - p.price) / p.originalPrice!) * 100).round()}% OFF', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    // Details
                                    Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(p.category.toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748b), letterSpacing: 0.5)),
                                          const SizedBox(height: 4),
                                          Text(p.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(BrandHex.staffDark)), maxLines: 2, overflow: TextOverflow.ellipsis),
                                          const SizedBox(height: 6),
                                          Row(
                                            children: [
                                              const Icon(Icons.star_rounded, color: Colors.amber, size: 16),
                                              const SizedBox(width: 4),
                                              Text(p.rating.toStringAsFixed(1), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                              const SizedBox(width: 2),
                                              Text('(${p.reviewsCount})', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          Row(
                                            children: [
                                              Text('₹${p.price.toStringAsFixed(0)}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: _teal)),
                                              if (p.originalPrice != null && p.originalPrice! > p.price) ...[
                                                const SizedBox(width: 6),
                                                Text('₹${p.originalPrice!.toStringAsFixed(0)}', style: const TextStyle(fontSize: 12, color: Colors.grey, decoration: TextDecoration.lineThrough)),
                                              ],
                                            ],
                                          ),
                                          const SizedBox(height: 12),
                                          // Button / Counter
                                          if (cartQty > 0)
                                            Container(
                                              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                                              decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(12), border: Border.all(color: _teal.withOpacity(0.3))),
                                              child: Row(
                                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                                children: [
                                                  InkWell(
                                                    onTap: isUpdating ? null : () => _handleUpdateQty(p.id, cartQty - 1),
                                                    child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.remove_rounded, color: _teal, size: 16)),
                                                  ),
                                                  isUpdating ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(color: _teal, strokeWidth: 2)) : Text('$cartQty', style: const TextStyle(fontWeight: FontWeight.bold, color: _teal, fontSize: 13)),
                                                  InkWell(
                                                    onTap: isUpdating ? null : () => _handleUpdateQty(p.id, cartQty + 1),
                                                    child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.add_rounded, color: _teal, size: 16)),
                                                  ),
                                                ],
                                              ),
                                            )
                                          else
                                            SizedBox(
                                              width: double.infinity,
                                              child: ElevatedButton.icon(
                                                onPressed: !p.inStock || isUpdating ? null : () => _handleAddToCart(p.id),
                                                style: ElevatedButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), padding: const EdgeInsets.symmetric(vertical: 8), elevation: 0),
                                                icon: isUpdating ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Icon(Icons.shopping_cart_outlined, size: 16),
                                                label: const Text('Add', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      const SizedBox(height: 80), // space for floating bubble
                    ],
                  ),
                ),
                if (_cart.items.isNotEmpty)
                  Positioned(
                    bottom: 20, right: 20,
                    child: FloatingActionButton.extended(
                      onPressed: widget.onViewCart,
                      backgroundColor: _teal,
                      elevation: 8,
                      icon: const Icon(Icons.shopping_cart_rounded, color: Colors.white),
                      label: Text(
                        '${_cart.itemCount} items • ₹${_cart.total.toStringAsFixed(0)}',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                    ),
                  ),
              ],
            ),
          );
  }

  Widget _catFilterBtn(String cat) {
    final isSel = _selectedCategory == cat;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        onTap: () => setState(() => _selectedCategory = cat),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(color: isSel ? _teal : const Color(0xFFf1f5f9), borderRadius: BorderRadius.circular(12)),
          child: Text(cat, style: TextStyle(color: isSel ? Colors.white : const Color(0xFF475569), fontWeight: isSel ? FontWeight.bold : FontWeight.w600, fontSize: 13)),
        ),
      ),
    );
  }
}
