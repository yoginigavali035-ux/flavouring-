import 'package:flutter/material.dart';
import 'package:nutraite/core/brand/brand.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/constants/api_constants.dart';
import '../models/gym_order_model.dart';
import 'package:intl/intl.dart';

class OrdersTab extends StatefulWidget {
  final VoidCallback onBrowseProducts;
  const OrdersTab({Key? key, required this.onBrowseProducts}) : super(key: key);

  @override
  State<OrdersTab> createState() => _OrdersTabState();
}

class _OrdersTabState extends State<OrdersTab> {
  bool _isLoading = true;
  String _error = '';
  List<GymOrder> _orders = [];
  Map<String, dynamic> _summary = {};

  String _selectedStatus = 'all';
  String _searchQuery = '';
  String? _expandedId;
  String? _cancellingId;

  static const _teal = Color(BrandHex.staff);

  @override
  void initState() {
    super.initState();
    _fetchOrders();
  }

  Future<void> _fetchOrders() async {
    setState(() { _isLoading = true; _error = ''; });
    try {
      final results = await Future.wait([
        ApiService.get(ApiConstants.gymOrders).catchError((_) => null),
        ApiService.get(ApiConstants.gymOrdersSummary).catchError((_) => null),
      ]);

      final ordRes = results[0];
      final sumRes = results[1];

      List<GymOrder> ordList = [];
      if (ordRes?.data != null && ordRes!.data['success'] == true) {
        final rawList = ordRes.data['data'] is List ? ordRes.data['data'] : [];
        ordList = (rawList as List).map((e) => GymOrder.fromJson(e)).toList();
      }

      Map<String, dynamic> sumMap = {};
      if (sumRes?.data != null && sumRes!.data['success'] == true) {
        sumMap = sumRes.data['data'] ?? {};
      }

      setState(() {
        _orders = ordList;
        _summary = sumMap;
      });
    } catch (e) {
      setState(() => _error = 'Failed to load order history.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleCancel(String orderId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel Order?'),
        content: const Text('Are you sure you want to cancel this order?'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('No', style: TextStyle(color: Color(0xFF64748b)))),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFe11d48), foregroundColor: Colors.white), child: const Text('Cancel Order')),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => _cancellingId = orderId);
    try {
      final res = await ApiService.patch(ApiConstants.gymOrderCancel(orderId));
      if (res.data['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Order cancelled successfully'), backgroundColor: _teal));
        _fetchOrders();
      } else {
        throw Exception(res.data['message'] ?? 'Failed to cancel');
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to cancel order'), backgroundColor: Colors.redAccent));
    } finally {
      if (mounted) setState(() => _cancellingId = null);
    }
  }

  Color _getStatusColor(String st) {
    switch (st.toLowerCase()) {
      case 'placed':
      case 'processing': return Colors.blue.shade700;
      case 'approved':
      case 'shipped': return Colors.purple.shade700;
      case 'delivered':
      case 'completed': return Colors.green.shade700;
      case 'cancelled':
      case 'rejected': return const Color(0xFFe11d48);
      default: return Colors.amber.shade800;
    }
  }

  Color _getStatusBg(String st) {
    switch (st.toLowerCase()) {
      case 'placed':
      case 'processing': return Colors.blue.shade50;
      case 'approved':
      case 'shipped': return Colors.purple.shade50;
      case 'delivered':
      case 'completed': return Colors.green.shade50;
      case 'cancelled':
      case 'rejected': return const Color(0xFFfff1f2);
      default: return Colors.amber.shade50;
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _orders.where((o) {
      final matchSearch = o.orderNumber.toLowerCase().contains(_searchQuery.toLowerCase()) || o.items.any((i) => i.productName.toLowerCase().contains(_searchQuery.toLowerCase()));
      final matchStatus = _selectedStatus == 'all' || o.orderStatus.toLowerCase() == _selectedStatus.toLowerCase();
      return matchSearch && matchStatus;
    }).toList();

    int totalSpent = double.tryParse(_summary['totalSpent']?.toString() ?? '0')?.round() ?? 0;
    if (totalSpent == 0) {
      totalSpent = _orders.fold(0, (s, o) => s + (o.isCancelled ? 0 : o.total.round()));
    }

    int activeCount = _orders.where((o) => !o.isCancelled && o.orderStatus != 'delivered' && o.orderStatus != 'completed').length;
    int deliveredCount = _orders.where((o) => o.orderStatus == 'delivered' || o.orderStatus == 'completed').length;

    return _isLoading
        ? const Center(child: CircularProgressIndicator(color: _teal))
        : RefreshIndicator(
            onRefresh: _fetchOrders,
            color: _teal,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_error.isNotEmpty) ...[
                    Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(12)), child: Text(_error, style: TextStyle(color: Colors.red.shade800))),
                    const SizedBox(height: 16),
                  ],

                  // Stats row
                  Row(
                    children: [
                      Expanded(child: _statCard('Total Orders', '${_summary['totalOrders'] ?? _orders.length}', Icons.shopping_bag_outlined, Colors.blue)),
                      const SizedBox(width: 12),
                      Expanded(child: _statCard('Total Spent', '₹$totalSpent', Icons.account_balance_wallet_outlined, Colors.green)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: _statCard('Active Orders', '$activeCount', Icons.local_shipping_outlined, Colors.purple)),
                      const SizedBox(width: 12),
                      Expanded(child: _statCard('Delivered', '$deliveredCount', Icons.check_circle_outline, _teal)),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Search & Filter Box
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
                                  decoration: const InputDecoration(hintText: 'Search order number or item...', border: InputBorder.none, hintStyle: TextStyle(color: Color(0xFF94a3b8))),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text('Order Status', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
                        const SizedBox(height: 8),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _statusBtn('All', 'all'),
                              _statusBtn('Placed', 'placed'),
                              _statusBtn('Shipped', 'shipped'),
                              _statusBtn('Delivered', 'delivered'),
                              _statusBtn('Cancelled', 'cancelled'),
                            ],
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
                          Icon(Icons.history_rounded, size: 48, color: Colors.grey.shade300),
                          const SizedBox(height: 16),
                          const Text('No orders found', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
                          const SizedBox(height: 8),
                          const Text('You have not placed any orders matching this filter.', style: TextStyle(fontSize: 13, color: Color(0xFF94a3b8))),
                          const SizedBox(height: 20),
                          ElevatedButton.icon(
                            onPressed: widget.onBrowseProducts,
                            style: ElevatedButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12), elevation: 0),
                            icon: const Icon(Icons.shopping_bag_outlined, size: 18),
                            label: const Text('Start Shopping', style: TextStyle(fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                    )
                  else
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: filtered.length,
                      itemBuilder: (ctx, i) {
                        final o = filtered[i];
                        final isExp = _expandedId == o.id;
                        final color = _getStatusColor(o.orderStatus);
                        final bg = _getStatusBg(o.orderStatus);

                        return Container(
                          margin: const EdgeInsets.only(bottom: 16),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: isExp ? _teal : const Color(0xFFe2e8f0), width: isExp ? 2 : 1), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 10, offset: const Offset(0, 4))]),
                          clipBehavior: Clip.hardEdge,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Header Bar
                              InkWell(
                                onTap: () => setState(() => _expandedId = isExp ? null : o.id),
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Row(
                                    children: [
                                      Container(width: 12, height: 12, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                          // Order Number & Status Badge
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              Expanded(
                                                child: Text(o.orderNumber, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(BrandHex.staffDark)), overflow: TextOverflow.ellipsis),
                                              ),
                                              const SizedBox(width: 8),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                                decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
                                                child: Text(o.orderStatus.toUpperCase(), style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 11)),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 6),
                                          // Date & Item count
                                          Wrap(
                                            crossAxisAlignment: WrapCrossAlignment.center,
                                            spacing: 8,
                                            children: [
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(Icons.calendar_today, size: 12, color: Colors.grey.shade500),
                                                  const SizedBox(width: 4),
                                                  Text(DateFormat('dd MMM yyyy').format(o.createdAt), style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                                                ],
                                              ),
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(Icons.shopping_bag_outlined, size: 12, color: Colors.grey.shade500),
                                                  const SizedBox(width: 4),
                                                  Text('${o.items.length} item(s)', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Text('₹${o.total.toStringAsFixed(0)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: _teal)),
                                        Icon(isExp ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded, color: Colors.grey.shade400),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            // Expanded section
                              if (isExp) ...[
                                const Divider(height: 1),
                                Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      // Timeline
                                      _buildTimeline(o.orderStatus),
                                      const SizedBox(height: 20),

                                      // Items Table
                                      const Text('Order Items', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(BrandHex.staffDark))),
                                      const SizedBox(height: 8),
                                      Container(
                                        decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFf1f5f9))),
                                        padding: const EdgeInsets.all(12),
                                        child: Column(
                                          children: o.items.map((i) => Padding(
                                            padding: const EdgeInsets.symmetric(vertical: 6),
                                            child: Row(
                                              children: [
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: [
                                                      Text(i.productName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(BrandHex.staffDark))),
                                                      if (i.productCategory.isNotEmpty)
                                                        Text(i.productCategory, style: const TextStyle(fontSize: 11, color: Color(0xFF64748b))),
                                                    ],
                                                  ),
                                                ),
                                                Text('x${i.quantity}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF64748b))),
                                                const SizedBox(width: 16),
                                                Text('₹${i.subtotal.toStringAsFixed(0)}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(BrandHex.staffDark))),
                                              ],
                                            ),
                                          )).toList(),
                                        ),
                                      ),
                                      const SizedBox(height: 16),

                                      // Summary Box & Shipping Box stacked vertically
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.stretch,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(12),
                                            decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(BrandHex.staffTintStrong))),
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                const Text('Payment Summary', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _teal)),
                                                const SizedBox(height: 8),
                                                _infoRow('Subtotal', '₹${o.subtotal.toStringAsFixed(0)}'),
                                                _infoRow('Tax', '₹${o.tax.toStringAsFixed(0)}'),
                                                const Divider(color: Color(BrandHex.staffTintStrong)),
                                                _infoRow('Total', '₹${o.total.toStringAsFixed(0)}', isBold: true, color: _teal),
                                                const SizedBox(height: 6),
                                                _infoRow('Method', o.paymentMethod.toUpperCase()),
                                              ],
                                            ),
                                          ),
                                          if (o.shippingAddress != null) ...[
                                            const SizedBox(height: 12),
                                            Container(
                                              padding: const EdgeInsets.all(12),
                                              decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFf1f5f9))),
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  const Text('Shipping Address', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF475569))),
                                                  const SizedBox(height: 8),
                                                  Text(o.shippingAddress!.fullName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(BrandHex.staffDark))),
                                                  const SizedBox(height: 2),
                                                  Text(o.shippingAddress!.address, style: const TextStyle(fontSize: 12, color: Color(0xFF64748b))),
                                                  Text('${o.shippingAddress!.city}, ${o.shippingAddress!.state}', style: const TextStyle(fontSize: 12, color: Color(0xFF64748b))),
                                                  Text(o.shippingAddress!.phone, style: const TextStyle(fontSize: 12, color: Color(0xFF64748b))),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 16),

                                      // Actions
                                      Wrap(
                                        spacing: 12,
                                        runSpacing: 10,
                                        alignment: WrapAlignment.spaceBetween,
                                        children: [
                                          if (o.orderStatus == 'placed')
                                            ElevatedButton.icon(
                                              onPressed: _cancellingId == o.id ? null : () => _handleCancel(o.id),
                                              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFffe4e6), foregroundColor: const Color(0xFFe11d48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), elevation: 0),
                                              icon: _cancellingId == o.id ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(color: Color(0xFFe11d48), strokeWidth: 2)) : const Icon(Icons.cancel_outlined, size: 16),
                                              label: const Text('Cancel Order', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                            )
                                          else
                                            const SizedBox(),
                                          ElevatedButton.icon(
                                            onPressed: widget.onBrowseProducts,
                                            style: ElevatedButton.styleFrom(backgroundColor: const Color(BrandHex.staffTint), foregroundColor: _teal, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), elevation: 0),
                                            icon: const Icon(Icons.shopping_bag_outlined, size: 16),
                                            label: const Text('Order Again', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          );
  }

  Widget _statCard(String label, String val, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFf1f5f9)), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 10, offset: const Offset(0, 4))]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(height: 8),
          Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFF64748b), fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(val, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(BrandHex.staffDark))),
        ],
      ),
    );
  }

  Widget _statusBtn(String label, String key) {
    final isSel = _selectedStatus == key;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        onTap: () => setState(() => _selectedStatus = key),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(color: isSel ? _teal : const Color(0xFFf1f5f9), borderRadius: BorderRadius.circular(12)),
          child: Text(label, style: TextStyle(color: isSel ? Colors.white : const Color(0xFF475569), fontWeight: isSel ? FontWeight.bold : FontWeight.w600, fontSize: 13)),
        ),
      ),
    );
  }

  Widget _infoRow(String label, String val, {bool isBold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Color(0xFF64748b), fontSize: 12)),
          Text(val, style: TextStyle(color: color ?? const Color(BrandHex.staffDark), fontWeight: isBold ? FontWeight.bold : FontWeight.w600, fontSize: isBold ? 14 : 12)),
        ],
      ),
    );
  }

  Widget _buildTimeline(String status) {
    int cur = 0;
    switch (status.toLowerCase()) {
      case 'placed': cur = 1; break;
      case 'processing': cur = 1; break;
      case 'approved':
      case 'shipped': cur = 2; break;
      case 'delivered':
      case 'completed': cur = 3; break;
      case 'cancelled':
      case 'rejected': cur = -1; break;
    }

    if (cur == -1) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(color: const Color(0xFFfff1f2), borderRadius: BorderRadius.circular(16)),
        child: const Row(
          children: [
            Icon(Icons.cancel_outlined, color: Color(0xFFe11d48), size: 20),
            SizedBox(width: 10),
            Text('This order has been cancelled', style: TextStyle(color: Color(0xFFe11d48), fontWeight: FontWeight.bold, fontSize: 13)),
          ],
        ),
      );
    }

    final steps = ['Placed', 'Shipped', 'Delivered'];
    return Row(
      children: steps.asMap().entries.map((entry) {
        final idx = entry.key;
        final name = entry.value;
        final stepNum = idx + 1;
        final done = cur >= stepNum;

        return Expanded(
          child: Row(
            children: [
              Column(
                children: [
                  Container(
                    width: 28, height: 28,
                    decoration: BoxDecoration(color: done ? _teal : const Color(0xFFf1f5f9), shape: BoxShape.circle),
                    alignment: Alignment.center,
                    child: done ? const Icon(Icons.check_rounded, color: Colors.white, size: 16) : Text('$stepNum', style: const TextStyle(color: Color(0xFF64748b), fontWeight: FontWeight.bold, fontSize: 12)),
                  ),
                  const SizedBox(height: 4),
                  Text(name, style: TextStyle(fontSize: 10, fontWeight: done ? FontWeight.bold : FontWeight.w600, color: done ? _teal : const Color(0xFF64748b))),
                ],
              ),
              if (idx < steps.length - 1)
                Expanded(child: Container(height: 2, color: cur > stepNum ? _teal : const Color(0xFFe2e8f0))),
            ],
          ),
        );
      }).toList(),
    );
  }
}
