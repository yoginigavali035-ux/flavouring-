import 'package:flutter/material.dart';
import 'package:nutraite/core/brand/brand.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/constants/api_constants.dart';
import '../models/gym_cart_model.dart';
import '../models/gym_order_model.dart';
import 'package:nutraite/core/extensions/string_extension.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:provider/provider.dart';

class CartTab extends StatefulWidget {
  final VoidCallback onContinueShopping;
  final VoidCallback onOrderPlaced;

  const CartTab({Key? key, required this.onContinueShopping, required this.onOrderPlaced}) : super(key: key);

  @override
  State<CartTab> createState() => _CartTabState();
}

class _CartTabState extends State<CartTab> {
  bool _isLoading = true;
  String _error = '';
  GymCart _cart = GymCart.empty();

  Set<String> _updatingIds = {};

  // Checkout form
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _stateCtrl = TextEditingController();
  final _postalCtrl = TextEditingController();
  String _paymentMethod = 'cash';
  bool _isPlacingOrder = false;
  GymOrder? _orderSuccess;

  static const _teal = Color(BrandHex.staff);

  @override
  void initState() {
    super.initState();
    _fetchCart();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _cityCtrl.dispose();
    _stateCtrl.dispose();
    _postalCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchCart() async {
    setState(() { _isLoading = true; _error = ''; });
    try {
      final res = await ApiService.get(ApiConstants.gymCart);
      if (res.data != null && res.data['success'] == true) {
        setState(() {
          _cart = GymCart.fromJson(res.data['data'] ?? {});
        });
      } else {
        setState(() { _cart = GymCart.empty(); });
      }
    } catch (e) {
      setState(() => _error = 'Failed to load cart.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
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
      await _fetchCart();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: const Text('Failed to update cart'), backgroundColor: Colors.redAccent, behavior: SnackBarBehavior.floating),
      );
    } finally {
      if (mounted) setState(() => _updatingIds.remove(pId));
    }
  }

  Future<void> _handleRemoveItem(String pId) async {
    setState(() => _updatingIds.add(pId));
    try {
      await ApiService.delete(ApiConstants.gymCartRemove, data: {'productId': pId});
      await _fetchCart();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: const Text('Item removed from cart'), backgroundColor: _teal, behavior: SnackBarBehavior.floating),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: const Text('Failed to remove item'), backgroundColor: Colors.redAccent, behavior: SnackBarBehavior.floating),
      );
    } finally {
      if (mounted) setState(() => _updatingIds.remove(pId));
    }
  }

  void _openCheckoutModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          return Container(
            decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
            padding: EdgeInsets.fromLTRB(24, 20, 24, MediaQuery.of(context).viewInsets.bottom + 24),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(child: Container(width: 40, height: 5, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(10)))),
                  const SizedBox(height: 20),
                  const Row(
                    children: [
                      Icon(Icons.local_shipping_outlined, color: _teal, size: 28),
                      SizedBox(width: 12),
                      Text('Shipping Details', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(BrandHex.staffDark))),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Order items brief
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(16)),
                    child: Column(
                      children: [
                        ..._cart.items.map((i) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('${i.productName} × ${i.quantity}', style: const TextStyle(fontSize: 13, color: Color(0xFF475569))),
                              Text('₹${i.subtotal.toStringAsFixed(0)}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(BrandHex.staffDark))),
                            ],
                          ),
                        )),
                        const Divider(),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Total Payable', style: TextStyle(fontWeight: FontWeight.bold, color: Color(BrandHex.staffDark))),
                            Text('₹${_cart.total.toStringAsFixed(0)}', style: const TextStyle(fontWeight: FontWeight.bold, color: _teal, fontSize: 16)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Form
                  _inputField('Full Name *', _nameCtrl),
                  const SizedBox(height: 12),
                  _inputField('Phone Number (10 digits) *', _phoneCtrl, isPhone: true),
                  const SizedBox(height: 12),
                  _inputField('Street Address *', _addressCtrl),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: _inputField('City *', _cityCtrl)),
                      const SizedBox(width: 12),
                      Expanded(child: _inputField('State *', _stateCtrl)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _inputField('Postal Code (6 digits) *', _postalCtrl, isPostal: true),
                  const SizedBox(height: 20),

                  const Text('Payment Method', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(BrandHex.staffDark))),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _paymentBtn('💵 Cash', 'cash', setModalState),
                      const SizedBox(width: 10),
                      _paymentBtn('💳 Card', 'card', setModalState),
                      const SizedBox(width: 10),
                      _paymentBtn('📱 UPI', 'upi', setModalState),
                    ],
                  ),
                  const SizedBox(height: 24),

                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _isPlacingOrder ? null : () => _placeOrder(setModalState),
                      style: ElevatedButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), elevation: 0),
                      icon: _isPlacingOrder ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Icon(Icons.check_circle_outline, size: 20),
                      label: Text(_isPlacingOrder ? 'Placing Order...' : 'Confirm Order • ₹${_cart.total.toStringAsFixed(0)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _inputField(String hint, TextEditingController ctrl, {bool isPhone = false, bool isPostal = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFe2e8f0))),
      child: TextField(
        controller: ctrl,
        keyboardType: isPhone || isPostal ? TextInputType.number : TextInputType.text,
        maxLength: isPhone ? 10 : (isPostal ? 6 : null),
        decoration: InputDecoration(hintText: hint, border: InputBorder.none, hintStyle: const TextStyle(color: Color(0xFF94a3b8), fontSize: 14), counterText: ''),
        style: const TextStyle(fontSize: 14, color: Color(BrandHex.staffDark)),
      ),
    );
  }

  Widget _paymentBtn(String label, String key, void Function(void Function()) setModalState) {
    final isSel = _paymentMethod == key;
    return Expanded(
      child: InkWell(
        onTap: () => setModalState(() => _paymentMethod = key),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(color: isSel ? const Color(BrandHex.staffTint) : Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: isSel ? _teal : const Color(0xFFe2e8f0), width: isSel ? 2 : 1)),
          alignment: Alignment.center,
          child: Text(label, style: TextStyle(color: isSel ? _teal : const Color(0xFF475569), fontWeight: isSel ? FontWeight.bold : FontWeight.w600, fontSize: 13)),
        ),
      ),
    );
  }

  Future<void> _placeOrder(void Function(void Function()) setModalState) async {
    if (_nameCtrl.text.trim().length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter valid Full Name'), backgroundColor: Colors.redAccent));
      return;
    }
    if (_phoneCtrl.text.length != 10) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter 10 digit Phone Number'), backgroundColor: Colors.redAccent));
      return;
    }
    if (_addressCtrl.text.trim().length < 5) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter valid Address'), backgroundColor: Colors.redAccent));
      return;
    }
    if (_cityCtrl.text.trim().isEmpty || _stateCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter City & State'), backgroundColor: Colors.redAccent));
      return;
    }
    if (_postalCtrl.text.length != 6) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter 6 digit Postal Code'), backgroundColor: Colors.redAccent));
      return;
    }

    setModalState(() => _isPlacingOrder = true);
    try {
      final res = await ApiService.post(ApiConstants.gymOrders, data: {
        'shippingAddress': {
          'fullName': _nameCtrl.text.trim(),
          'phone': _phoneCtrl.text.trim(),
          'address': _addressCtrl.text.trim(),
          'city': _cityCtrl.text.trim(),
          'state': _stateCtrl.text.trim(),
          'postalCode': _postalCtrl.text.trim(),
        },
        'paymentMethod': _paymentMethod,
      });

      if (res.data['success'] == true) {
        if (mounted && Navigator.canPop(context)) Navigator.pop(context);
        setState(() {
          _orderSuccess = GymOrder.fromJson(res.data['data']);
        });
        widget.onOrderPlaced();
        _fetchCart();
      } else {
        throw Exception(res.data['message'] ?? 'Failed to place order');
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error placing order: ${e.toString().replaceAll('Exception: ', '')}'), backgroundColor: Colors.redAccent),
      );
    } finally {
      if (mounted) setModalState(() => _isPlacingOrder = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    if (_orderSuccess != null) {
      final ord = _orderSuccess!;
      return SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(28), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 20, offset: const Offset(0, 10))]),
              child: Column(
                children: [
                  Container(
                    width: 80, height: 80,
                    decoration: BoxDecoration(color: const Color(BrandHex.staffTint), shape: BoxShape.circle, border: Border.all(color: const Color(BrandHex.staffTintStrong), width: 2)),
                    child: const Icon(Icons.check_circle_rounded, color: _teal, size: 48),
                  ),
                  const SizedBox(height: 20),
                  const Text('Order Placed Successfully!', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(BrandHex.staffDark))),
                  const SizedBox(height: 8),
                  Text('Order #${ord.orderNumber}', style: const TextStyle(fontSize: 14, color: Color(0xFF64748b), fontWeight: FontWeight.w600)),
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFf1f5f9))),
                    child: Column(
                      children: [
                        _orderRow('Total Paid', '₹${ord.total.toStringAsFixed(0)}', true),
                        const SizedBox(height: 8),
                        _orderRow('Status', ord.orderStatus.toUpperCase(), false, color: _teal),
                        const SizedBox(height: 8),
                        _orderRow('Payment', ord.paymentStatus.toUpperCase(), false, color: Colors.amber.shade800),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        setState(() => _orderSuccess = null);
                        widget.onContinueShopping();
                      },
                      style: ElevatedButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), elevation: 0),
                      child: const Text('Continue Shopping', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: _teal));
    }

    if (_error.isNotEmpty) {
      return Center(child: Text(_error, style: TextStyle(color: Colors.red.shade800)));
    }

    if (_cart.items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.shopping_cart_outlined, size: 80, color: Colors.grey.shade300),
              const SizedBox(height: 20),
              const Text('Your Cart is Empty', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(BrandHex.staffDark))),
              SizedBox(height: 8),
              Text('Add some top quality products & gear to get started!'.t, style: TextStyle(fontSize: 14, color: Color(0xFF64748b)), textAlign: TextAlign.center),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: widget.onContinueShopping,
                style: ElevatedButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), elevation: 0),
                icon: const Icon(Icons.shopping_bag_outlined, size: 20),
                label: const Text('Browse Store', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _fetchCart,
      color: _teal,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Title
            Row(
              children: [
                const Icon(Icons.shopping_cart_rounded, color: _teal, size: 28),
                const SizedBox(width: 12),
                Text('Shopping Cart (${_cart.itemCount})', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(BrandHex.staffDark))),
              ],
            ),
            const SizedBox(height: 20),

            // Item cards
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _cart.items.length,
              itemBuilder: (ctx, i) {
                final item = _cart.items[i];
                final isUpdating = _updatingIds.contains(item.productId);

                return Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFf1f5f9)), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 10, offset: const Offset(0, 4))]),
                  child: Row(
                    children: [
                      Container(
                        width: 80, height: 80,
                        decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(16)),
                        clipBehavior: Clip.hardEdge,
                        child: item.image != null
                            ? Image.network(item.image!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.fitness_center, color: _teal))
                            : const Icon(Icons.inventory_2_outlined, color: _teal),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item.productCategory.toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748b), letterSpacing: 0.5)),
                            const SizedBox(height: 4),
                            Text(item.productName, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(BrandHex.staffDark)), maxLines: 1, overflow: TextOverflow.ellipsis),
                            const SizedBox(height: 6),
                            Text('₹${item.price.toStringAsFixed(0)}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: _teal)),
                            const SizedBox(height: 12),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFe2e8f0))),
                                  child: Row(
                                    children: [
                                      InkWell(
                                        onTap: isUpdating ? null : () => _handleUpdateQty(item.productId, item.quantity - 1),
                                        child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.remove_rounded, size: 16, color: Color(BrandHex.staffDark))),
                                      ),
                                      const SizedBox(width: 8),
                                      isUpdating ? const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(color: _teal, strokeWidth: 2)) : Text('${item.quantity}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(BrandHex.staffDark))),
                                      const SizedBox(width: 8),
                                      InkWell(
                                        onTap: isUpdating ? null : () => _handleUpdateQty(item.productId, item.quantity + 1),
                                        child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.add_rounded, size: 16, color: Color(BrandHex.staffDark))),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFe11d48)),
                                  onPressed: isUpdating ? null : () => _handleRemoveItem(item.productId),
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
            ),
            const SizedBox(height: 20),

            // Summary Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFf1f5f9)), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 15, offset: const Offset(0, 6))]),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Order Summary', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(BrandHex.staffDark))),
                  const SizedBox(height: 16),
                  _summaryRow('Subtotal', '₹${_cart.subtotal.toStringAsFixed(0)}'),
                  const SizedBox(height: 8),
                  _summaryRow('Tax (18%)', '₹${_cart.tax.toStringAsFixed(0)}', color: Colors.amber.shade800),
                  const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Divider()),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Total Payable', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(BrandHex.staffDark))),
                      Text('₹${_cart.total.toStringAsFixed(0)}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: _teal)),
                    ],
                  ),
                  const SizedBox(height: 24),

                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _openCheckoutModal,
                      style: ElevatedButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), elevation: 0),
                      icon: const Icon(Icons.local_shipping_outlined, size: 20),
                      label: const Text('Proceed to Checkout', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: TextButton(
                      onPressed: widget.onContinueShopping,
                      style: TextButton.styleFrom(foregroundColor: const Color(0xFF64748b)),
                      child: const Text('Continue Shopping', style: TextStyle(fontWeight: FontWeight.w600)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _summaryRow(String label, String val, {Color? color}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: Color(0xFF64748b), fontSize: 14)),
        Text(val, style: TextStyle(color: color ?? const Color(BrandHex.staffDark), fontWeight: FontWeight.bold, fontSize: 14)),
      ],
    );
  }

  Widget _orderRow(String label, String val, bool isBold, {Color? color}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: Color(0xFF64748b), fontSize: 14)),
        Text(val, style: TextStyle(color: color ?? const Color(BrandHex.staffDark), fontWeight: isBold ? FontWeight.bold : FontWeight.w600, fontSize: isBold ? 16 : 14)),
      ],
    );
  }
}
