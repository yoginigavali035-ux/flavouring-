import 'package:nutraite/core/brand/brand.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:nutraite/core/providers/text_scale_provider.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';
import '../member_bottom_nav.dart';
import '../member_navigation.dart';
import 'models/gym_cart_model.dart';
import 'models/gym_order_model.dart';
import 'models/gym_product_model.dart';
import 'screens/product_detail_screen.dart';
import 'store_theme.dart';

class StoreScreen extends StatefulWidget {
  final int initialTab;
  final StoreProductsFetcher? onFetchProducts;
  final StoreCartFetcher? onFetchCart;
  final StoreCartAdder? onAddToCart;
  final StoreCartUpdater? onUpdateCartQty;
  final StoreCartRemover? onRemoveCartItem;
  final StoreOrdersFetcher? onFetchOrders;
  final StoreOrderSummaryFetcher? onFetchOrderSummary;
  final StoreOrderPlacer? onPlaceOrder;
  final StoreOrderCanceller? onCancelOrder;

  const StoreScreen({
    super.key,
    this.initialTab = 0,
    this.onFetchProducts,
    this.onFetchCart,
    this.onAddToCart,
    this.onUpdateCartQty,
    this.onRemoveCartItem,
    this.onFetchOrders,
    this.onFetchOrderSummary,
    this.onPlaceOrder,
    this.onCancelOrder,
  });

  @override
  State<StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends State<StoreScreen> {
  static const List<String> _tabLabels = ['Products', 'Cart', 'Orders'];
  static const List<String> _orderStatusOptions = [
    'All orders',
    'Placed',
    'Shipped',
    'Confirmed',
    'Rejected',
    'Cancelled',
  ];

  late int _activeTab;
  double _textScaleChoice = 1.0;

  // Products state
  bool _loadingProducts = true;
  String? _productsError;
  List<GymProduct> _products = [];
  List<String> _categories = ['All categories'];
  String _selectedCategory = 'All categories';
  String _productSearch = '';
  final TextEditingController _productSearchCtrl = TextEditingController();

  // Cart state
  bool _loadingCart = true;
  String? _cartError;
  GymCart _cart = GymCart.empty();
  final Set<String> _updatingCartIds = {};

  // Checkout form controllers
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _stateCtrl = TextEditingController();
  final _postalCtrl = TextEditingController();
  String _paymentMethod = 'cash';
  bool _isPlacingOrder = false;

  // Orders state
  bool _loadingOrders = true;
  String? _ordersError;
  List<GymOrder> _orders = [];
  Map<String, dynamic> _orderSummary = {};
  String _orderSearch = '';
  String _selectedOrderStatus = 'All orders';
  final TextEditingController _orderSearchCtrl = TextEditingController();
  String? _cancellingOrderId;

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab.clamp(0, 2);
    _loadTextScaleChoice();
    _loadAllStoreData();
  }

  @override
  void dispose() {
    _productSearchCtrl.dispose();
    _orderSearchCtrl.dispose();
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _cityCtrl.dispose();
    _stateCtrl.dispose();
    _postalCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadTextScaleChoice() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final val = prefs.getDouble('nutra_member_text_scale') ?? 1.0;
      if (mounted) {
        setState(() => _textScaleChoice = val);
      }
    } catch (_) {}
  }

  Future<void> _loadAllStoreData() async {
    await Future.wait([_fetchProducts(), _fetchCart(), _fetchOrders()]);
  }

  List<dynamic> _extractList(dynamic body) {
    if (body is List) return List<dynamic>.from(body);
    if (body is Map) {
      if (body['success'] == false) {
        throw Exception(body['message']?.toString() ?? 'Request failed');
      }
      final raw = body['data'] ?? body['products'] ?? body['orders'];
      if (raw is List) return List<dynamic>.from(raw);
    }
    return const [];
  }

  Map<String, dynamic>? _extractMap(dynamic body) {
    if (body is Map) {
      if (body['success'] == false) {
        throw Exception(body['message']?.toString() ?? 'Request failed');
      }
      final raw = body['data'];
      if (raw is Map) return Map<String, dynamic>.from(raw);
      return Map<String, dynamic>.from(body);
    }
    return null;
  }

  // ── API Fetchers ──────────────────────────────────────────────────────────

  Future<void> _fetchProducts() async {
    if (!mounted) return;
    setState(() {
      _loadingProducts = true;
      _productsError = null;
    });
    try {
      final raw = widget.onFetchProducts != null
          ? await widget.onFetchProducts!()
          : _extractList(
              (await ApiService.get(
                '${ApiConstants.gymProducts}?limit=100',
              )).data,
            );
      if (!mounted) return;

      final List<GymProduct> prods = [];
      final Set<String> cats = {};
      for (final item in raw) {
        if (item is! Map) continue;
        final p = GymProduct.fromJson(Map<String, dynamic>.from(item));
        prods.add(p);
        if (p.category.trim().isNotEmpty) {
          cats.add(p.category.trim());
        }
      }
      final sortedCats = cats.toList()..sort();

      setState(() {
        _products = prods;
        _categories = ['All categories', ...sortedCats];
        if (!_categories.contains(_selectedCategory)) {
          _selectedCategory = 'All categories';
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() => _productsError = 'Failed to load products.');
      }
    } finally {
      if (mounted) setState(() => _loadingProducts = false);
    }
  }

  Future<void> _fetchCart({bool showSpinner = true}) async {
    if (!mounted) return;
    if (showSpinner) {
      setState(() {
        _loadingCart = true;
        _cartError = null;
      });
    }
    try {
      final raw = widget.onFetchCart != null
          ? await widget.onFetchCart!()
          : _extractMap((await ApiService.get(ApiConstants.gymCart)).data);
      if (!mounted) return;

      final parsed = raw != null
          ? _normalizeCart(GymCart.fromJson(raw))
          : GymCart.empty();
      setState(() {
        _cart = parsed;
        _cartError = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _cartError = 'Failed to load cart.');
      }
    } finally {
      if (mounted && showSpinner) {
        setState(() => _loadingCart = false);
      }
    }
  }

  Future<void> _fetchOrders({bool showSpinner = true}) async {
    if (!mounted) return;
    if (showSpinner) {
      setState(() {
        _loadingOrders = true;
        _ordersError = null;
      });
    }
    try {
      final Future<List<dynamic>> ordersFuture = widget.onFetchOrders != null
          ? widget.onFetchOrders!()
          : ApiService.get(
              ApiConstants.gymOrders,
            ).then((res) => _extractList(res.data));

      final Future<Map<String, dynamic>?> summaryFuture =
          widget.onFetchOrderSummary != null
          ? widget.onFetchOrderSummary!()
          : ApiService.get(
              ApiConstants.gymOrdersSummary,
            ).then((res) => _extractMap(res.data)).catchError((_) => null);

      final results = await Future.wait<dynamic>([ordersFuture, summaryFuture]);
      if (!mounted) return;

      final rawOrders = results[0] as List<dynamic>;
      final List<GymOrder> parsedOrders = [];
      final Set<String> seenOrderIds = {};
      for (final item in rawOrders) {
        if (item is! Map) continue;
        final ord = GymOrder.fromJson(Map<String, dynamic>.from(item));
        if (ord.id.isNotEmpty) {
          if (seenOrderIds.contains(ord.id)) continue;
          seenOrderIds.add(ord.id);
        }
        parsedOrders.add(ord);
      }
      parsedOrders.sort((a, b) => b.createdAt.compareTo(a.createdAt));

      setState(() {
        _orders = parsedOrders;
        _orderSummary = (results[1] as Map<String, dynamic>?) ?? {};
        _ordersError = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _ordersError = 'Failed to load orders.');
      }
    } finally {
      if (mounted && showSpinner) {
        setState(() => _loadingOrders = false);
      }
    }
  }

  /// Ensures cart items remain deduplicated by productId and totals match items.
  GymCart _normalizeCart(GymCart raw) {
    final Map<String, GymCartItem> merged = {};
    for (final item in raw.items) {
      final key = item.productId.isNotEmpty
          ? item.productId
          : item.productName.toLowerCase();
      if (merged.containsKey(key)) {
        final existing = merged[key]!;
        final newQty = existing.quantity + item.quantity;
        merged[key] = GymCartItem(
          productId: existing.productId,
          productName: existing.productName,
          productCategory: existing.productCategory,
          image: existing.image ?? item.image,
          price: existing.price,
          quantity: newQty,
          subtotal: existing.price * newQty,
        );
      } else {
        merged[key] = GymCartItem(
          productId: item.productId,
          productName: item.productName,
          productCategory: item.productCategory,
          image: item.image,
          price: item.price,
          quantity: item.quantity,
          subtotal: item.price * item.quantity,
        );
      }
    }
    final items = merged.values.toList();
    final subtotal = items.fold<double>(0, (s, i) => s + i.subtotal);
    final tax = raw.tax > 0 ? raw.tax : subtotal * 0.18;
    final total = raw.total > 0 ? raw.total : subtotal + tax;
    final count = items.fold<int>(0, (s, i) => s + i.quantity);
    return GymCart(
      items: items,
      subtotal: subtotal,
      tax: tax,
      total: total,
      itemCount: count,
      cartId: raw.cartId,
    );
  }

  GymProduct? _findProduct(String productId) {
    for (final p in _products) {
      if (p.id == productId) return p;
    }
    return null;
  }

  int _cartQtyFor(String productId) {
    for (final item in _cart.items) {
      if (item.productId == productId) return item.quantity;
    }
    return 0;
  }

  // ── Cart Actions ──────────────────────────────────────────────────────────

  Future<void> _handleAddToCart(GymProduct product) async {
    if (!product.inStock || _updatingCartIds.contains(product.id)) return;

    final currentQty = _cartQtyFor(product.id);
    if (currentQty >= product.quantity) {
      _showSnack('Only ${product.quantity} available in stock', isError: true);
      return;
    }

    setState(() => _updatingCartIds.add(product.id));
    try {
      Map<String, dynamic>? responseData;
      if (widget.onAddToCart != null) {
        responseData = await widget.onAddToCart!(product.id, 1);
      } else {
        final res = await ApiService.post(
          ApiConstants.gymCartAdd,
          data: {'productId': product.id, 'quantity': 1},
        );
        if (res.data is Map) {
          responseData = Map<String, dynamic>.from(res.data as Map);
        }
      }

      if (!mounted) return;
      if (responseData != null && responseData['success'] == false) {
        _showSnack(
          responseData['message']?.toString() ?? 'Could not add item to cart',
          isError: true,
        );
        return;
      }

      // If API returns full cart payload in data, apply immediately; else re-fetch
      final inner = responseData?['data'];
      if (inner is Map && inner['items'] is List) {
        setState(() {
          _cart = _normalizeCart(
            GymCart.fromJson(Map<String, dynamic>.from(inner)),
          );
        });
      } else if (widget.onFetchCart != null || widget.onAddToCart == null) {
        await _fetchCart(showSpinner: false);
      }

      if (!mounted) return;
      _showSnack(
        'Added ${product.name} to cart',
        actionLabel: 'Cart',
        onAction: () {
          if (mounted) setState(() => _activeTab = 1);
        },
      );
    } catch (_) {
      if (mounted) {
        _showSnack('Failed to add item to cart', isError: true);
      }
    } finally {
      if (mounted) setState(() => _updatingCartIds.remove(product.id));
    }
  }

  Future<void> _handleUpdateCartQty(String productId, int newQty) async {
    if (_updatingCartIds.contains(productId)) return;

    if (newQty <= 0) {
      await _handleRemoveCartItem(productId);
      return;
    }

    final prod = _findProduct(productId);
    if (prod != null && newQty > prod.quantity) {
      _showSnack('Only ${prod.quantity} available in stock', isError: true);
      return;
    }

    setState(() => _updatingCartIds.add(productId));
    try {
      Map<String, dynamic>? responseData;
      if (widget.onUpdateCartQty != null) {
        responseData = await widget.onUpdateCartQty!(productId, newQty);
      } else {
        final res = await ApiService.put(
          ApiConstants.gymCartUpdate,
          data: {'productId': productId, 'quantity': newQty},
        );
        if (res.data is Map) {
          responseData = Map<String, dynamic>.from(res.data as Map);
        }
      }

      if (!mounted) return;
      if (responseData != null && responseData['success'] == false) {
        _showSnack(
          responseData['message']?.toString() ?? 'Failed to update quantity',
          isError: true,
        );
        return;
      }

      final inner = responseData?['data'];
      if (inner is Map && inner['items'] is List) {
        setState(() {
          _cart = _normalizeCart(
            GymCart.fromJson(Map<String, dynamic>.from(inner)),
          );
        });
      } else {
        await _fetchCart(showSpinner: false);
      }
    } catch (_) {
      if (mounted) {
        _showSnack('Failed to update quantity', isError: true);
      }
    } finally {
      if (mounted) setState(() => _updatingCartIds.remove(productId));
    }
  }

  Future<void> _handleRemoveCartItem(String productId) async {
    if (_updatingCartIds.contains(productId)) return;

    setState(() => _updatingCartIds.add(productId));
    try {
      if (widget.onRemoveCartItem != null) {
        await widget.onRemoveCartItem!(productId);
      } else {
        await ApiService.delete(
          ApiConstants.gymCartRemove,
          data: {'productId': productId},
        );
      }

      if (!mounted) return;
      await _fetchCart(showSpinner: false);
      if (mounted) {
        _showSnack('Item removed from cart');
      }
    } catch (_) {
      if (mounted) {
        _showSnack('Failed to remove item', isError: true);
      }
    } finally {
      if (mounted) setState(() => _updatingCartIds.remove(productId));
    }
  }

  // ── Checkout Flow ─────────────────────────────────────────────────────────

  void _openCheckoutModal() {
    if (_cart.items.isEmpty) return;

    final user = context.read<AuthProvider>().nutraUser;
    if (_nameCtrl.text.trim().isEmpty && user?['name'] != null) {
      _nameCtrl.text = user!['name'].toString();
    }
    if (_phoneCtrl.text.trim().isEmpty && user?['phone'] != null) {
      _phoneCtrl.text = user!['phone'].toString();
    }

    String? checkoutError;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (modalCtx, setModalState) {
          return Container(
            decoration: const BoxDecoration(
              color: StoreTheme.warmIvory,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: EdgeInsets.fromLTRB(
              20,
              12,
              20,
              MediaQuery.of(modalCtx).viewInsets.bottom +
                  MediaQuery.of(modalCtx).padding.bottom +
                  24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: StoreTheme.sageBorder,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      const Icon(
                        Icons.local_shipping_outlined,
                        color: StoreTheme.forestGreen,
                        size: 24,
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Shipping Details',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: StoreTheme.darkGreenText,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(sheetCtx),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: StoreTheme.mutedText,
                        ),
                        tooltip: 'Close',
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Order Summary Card
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: StoreTheme.warmWhite,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: StoreTheme.cardBorder),
                    ),
                    child: Column(
                      children: [
                        ..._cart.items.map(
                          (item) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${item.productName} × ${item.quantity}',
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: StoreTheme.darkGreenText,
                                    ),
                                  ),
                                ),
                                Text(
                                  '₹${item.subtotal.toStringAsFixed(0)}',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: StoreTheme.darkGreenText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const Divider(color: Color(BrandHex.tint1)),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Total Payable',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                                color: StoreTheme.darkGreenText,
                              ),
                            ),
                            Text(
                              '₹${_cart.total.toStringAsFixed(0)}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 17,
                                color: StoreTheme.forestGreen,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  _checkoutField('Full Name *', _nameCtrl),
                  const SizedBox(height: 10),
                  _checkoutField(
                    'Phone Number (10 digits) *',
                    _phoneCtrl,
                    isPhone: true,
                  ),
                  const SizedBox(height: 10),
                  _checkoutField('Street Address *', _addressCtrl),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: _checkoutField('City *', _cityCtrl)),
                      const SizedBox(width: 10),
                      Expanded(child: _checkoutField('State *', _stateCtrl)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _checkoutField(
                    'Postal Code (6 digits) *',
                    _postalCtrl,
                    isPostal: true,
                  ),
                  const SizedBox(height: 16),

                  const Text(
                    'Payment Method',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: StoreTheme.darkGreenText,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _paymentOption('Cash', 'cash', setModalState),
                      const SizedBox(width: 8),
                      _paymentOption('Card', 'card', setModalState),
                      const SizedBox(width: 8),
                      _paymentOption('UPI', 'upi', setModalState),
                    ],
                  ),

                  if (checkoutError != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: StoreTheme.errorBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: StoreTheme.errorBorder),
                      ),
                      child: Text(
                        checkoutError!,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: StoreTheme.errorText,
                        ),
                      ),
                    ),
                  ],

                  const SizedBox(height: 18),
                  SizedBox(
                    height: 50,
                    child: ElevatedButton.icon(
                      onPressed: _isPlacingOrder
                          ? null
                          : () => _placeOrder(
                              sheetCtx,
                              setModalState,
                              (err) => setModalState(() => checkoutError = err),
                            ),
                      icon: _isPlacingOrder
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.check_circle_outline, size: 20),
                      label: Text(
                        _isPlacingOrder
                            ? 'Placing Order...'
                            : 'Confirm Order · ₹${_cart.total.toStringAsFixed(0)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15.5,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: StoreTheme.forestGreen,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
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

  Widget _checkoutField(
    String hint,
    TextEditingController ctrl, {
    bool isPhone = false,
    bool isPostal = false,
  }) {
    return TextField(
      controller: ctrl,
      keyboardType: isPhone || isPostal
          ? TextInputType.number
          : TextInputType.text,
      maxLength: isPhone ? 10 : (isPostal ? 6 : null),
      style: const TextStyle(
        fontSize: 14.5,
        color: StoreTheme.darkGreenText,
        fontWeight: FontWeight.w500,
      ),
      decoration: InputDecoration(
        hintText: hint,
        counterText: '',
        hintStyle: const TextStyle(color: StoreTheme.mutedText, fontSize: 13.5),
        filled: true,
        fillColor: StoreTheme.warmWhite,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: StoreTheme.sageBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: StoreTheme.sageBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: StoreTheme.forestGreen,
            width: 1.8,
          ),
        ),
      ),
    );
  }

  Widget _paymentOption(
    String label,
    String key,
    void Function(void Function()) setModalState,
  ) {
    final bool selected = _paymentMethod == key;
    return Expanded(
      child: InkWell(
        onTap: () => setModalState(() => _paymentMethod = key),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? StoreTheme.mintSelectedFill
                : StoreTheme.warmWhite,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? StoreTheme.forestGreen : StoreTheme.sageBorder,
              width: selected ? 1.6 : 1.1,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected
                  ? StoreTheme.forestGreen
                  : StoreTheme.darkGreenText,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _placeOrder(
    BuildContext sheetCtx,
    void Function(void Function()) setModalState,
    ValueChanged<String?> setError,
  ) async {
    if (_isPlacingOrder) return;
    if (_nameCtrl.text.trim().length < 3) {
      setError('Please enter a valid Full Name.');
      return;
    }
    if (_phoneCtrl.text.trim().length != 10) {
      setError('Please enter a 10-digit Phone Number.');
      return;
    }
    if (_addressCtrl.text.trim().length < 5) {
      setError('Please enter a valid Street Address.');
      return;
    }
    if (_cityCtrl.text.trim().isEmpty || _stateCtrl.text.trim().isEmpty) {
      setError('Please enter City & State.');
      return;
    }
    if (_postalCtrl.text.trim().length != 6) {
      setError('Please enter a 6-digit Postal Code.');
      return;
    }

    setError(null);
    setModalState(() => _isPlacingOrder = true);

    final payload = <String, dynamic>{
      'shippingAddress': {
        'fullName': _nameCtrl.text.trim(),
        'phone': _phoneCtrl.text.trim(),
        'address': _addressCtrl.text.trim(),
        'city': _cityCtrl.text.trim(),
        'state': _stateCtrl.text.trim(),
        'postalCode': _postalCtrl.text.trim(),
      },
      'paymentMethod': _paymentMethod,
    };

    try {
      Map<String, dynamic>? responseData;
      if (widget.onPlaceOrder != null) {
        responseData = await widget.onPlaceOrder!(payload);
      } else {
        final res = await ApiService.post(
          ApiConstants.gymOrders,
          data: payload,
        );
        if (res.data is Map) {
          responseData = Map<String, dynamic>.from(res.data as Map);
        }
      }

      if (!mounted) return;
      if (responseData == null || responseData['success'] == false) {
        setError(
          responseData?['message']?.toString() ?? 'Failed to place order.',
        );
        return;
      }

      if (sheetCtx.mounted) Navigator.pop(sheetCtx);

      setState(() {
        _cart = GymCart.empty();
        _activeTab = 2; // Navigate to Orders to track
      });

      await Future.wait([
        _fetchOrders(showSpinner: false),
        _fetchCart(showSpinner: false),
        _fetchProducts(),
      ]);

      if (mounted) {
        _showSnack('Order placed successfully!');
      }
    } on DioException catch (err) {
      final msg = err.response?.data is Map
          ? (err.response?.data['message'] ?? err.message ?? 'Order failed')
                .toString()
          : (err.message ?? 'Order failed');
      setError(msg);
    } catch (e) {
      setError(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setModalState(() => _isPlacingOrder = false);
    }
  }

  Future<void> _handleCancelOrder(GymOrder order) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: StoreTheme.warmWhite,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'Cancel Order?',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: StoreTheme.darkGreenText,
          ),
        ),
        content: Text(
          'Are you sure you want to cancel Order #${order.orderNumber}?',
          style: const TextStyle(color: StoreTheme.mutedText),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text(
              'No',
              style: TextStyle(color: StoreTheme.mutedText),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: StoreTheme.errorText,
              foregroundColor: Colors.white,
              elevation: 0,
            ),
            child: const Text('Cancel Order'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    setState(() => _cancellingOrderId = order.id);
    try {
      Map<String, dynamic>? responseData;
      if (widget.onCancelOrder != null) {
        responseData = await widget.onCancelOrder!(order.id);
      } else {
        final res = await ApiService.patch(
          ApiConstants.gymOrderCancel(order.id),
        );
        if (res.data is Map) {
          responseData = Map<String, dynamic>.from(res.data as Map);
        }
      }

      if (!mounted) return;
      if (responseData != null && responseData['success'] == false) {
        _showSnack(
          responseData['message']?.toString() ?? 'Failed to cancel order',
          isError: true,
        );
        return;
      }

      _showSnack('Order cancelled');
      await _fetchOrders(showSpinner: false);
    } catch (_) {
      if (mounted) {
        _showSnack('Failed to cancel order', isError: true);
      }
    } finally {
      if (mounted) setState(() => _cancellingOrderId = null);
    }
  }

  void _showSnack(
    String msg, {
    bool isError = false,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: isError
              ? StoreTheme.errorText
              : StoreTheme.forestGreen,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Row(
            children: [
              Icon(
                isError
                    ? Icons.error_outline_rounded
                    : Icons.check_circle_rounded,
                color: Colors.white,
                size: 19,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  msg,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ],
          ),
          action: (actionLabel != null && onAction != null)
              ? SnackBarAction(
                  label: actionLabel,
                  textColor: const Color(0xFFBEF264),
                  onPressed: onAction,
                )
              : null,
        ),
      );
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final bool globalActive = GlobalTextScaleScope.isActive(context);
    final phoneScale = MediaQuery.textScalerOf(context).scale(1.0);
    final effectiveScale = globalActive
        ? phoneScale
        : phoneScale * _textScaleChoice;

    return MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(effectiveScale)),
      child: Scaffold(
        backgroundColor: StoreTheme.warmIvory,
        drawer: const NutraMemberDrawer(currentRoute: 'Store'),
        bottomNavigationBar: const MemberBottomNav(activeIndex: -1),
        appBar: AppBar(
          backgroundColor: StoreTheme.forestGreen,
          foregroundColor: Colors.white,
          elevation: 0,
          leading: Builder(
            builder: (ctx) => IconButton(
              icon: const Icon(Icons.menu_rounded, color: Colors.white),
              onPressed: () => Scaffold.of(ctx).openDrawer(),
              tooltip: 'Menu',
            ),
          ),
          title: const Row(
            children: [
              Icon(Icons.shopping_bag_rounded, color: Colors.white, size: 22),
              SizedBox(width: 10),
              Text(
                'Store',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 20,
                ),
              ),
            ],
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(46),
            child: _buildHeaderTabs(),
          ),
        ),
        body: IndexedStack(
          index: _activeTab,
          children: [_buildProductsTab(), _buildCartTab(), _buildOrdersTab()],
        ),
      ),
    );
  }

  Widget _buildHeaderTabs() {
    return Container(
      color: StoreTheme.forestGreen,
      child: Row(
        children: List.generate(_tabLabels.length, (i) {
          final selected = _activeTab == i;
          return Expanded(
            child: InkWell(
              onTap: () => setState(() => _activeTab = i),
              child: Container(
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: selected
                          ? StoreTheme.limeAccent
                          : Colors.transparent,
                      width: 3,
                    ),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _tabLabels[i],
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: selected
                            ? FontWeight.w800
                            : FontWeight.w500,
                        color: selected ? Colors.white : Colors.white70,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  // ── Tab 0: Products ───────────────────────────────────────────────────────

  List<GymProduct> get _filteredProducts {
    final q = _productSearch.toLowerCase().trim();
    return _products.where((p) {
      final matchesSearch =
          q.isEmpty ||
          p.name.toLowerCase().contains(q) ||
          p.category.toLowerCase().contains(q) ||
          (p.brand?.toLowerCase().contains(q) ?? false);
      final matchesCat =
          _selectedCategory == 'All categories' ||
          p.category.toLowerCase() == _selectedCategory.toLowerCase();
      return matchesSearch && matchesCat;
    }).toList();
  }

  void _clearProductFilters() {
    _productSearchCtrl.clear();
    setState(() {
      _productSearch = '';
      _selectedCategory = 'All categories';
    });
  }

  Widget _buildProductsTab() {
    if (_loadingProducts) {
      return const Center(
        child: CircularProgressIndicator(color: StoreTheme.forestGreen),
      );
    }

    if (_productsError != null && _products.isEmpty) {
      return _buildErrorCard(message: _productsError!, onRetry: _fetchProducts);
    }

    if (_products.isEmpty) {
      return RefreshIndicator(
        onRefresh: _fetchProducts,
        color: StoreTheme.forestGreen,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 48, 20, 84),
          children: [
            Column(
              children: [
                const StoreEmptyIllustration(icon: Icons.inventory_2_outlined),
                const SizedBox(height: 18),
                const Text(
                  'No products available yet',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: StoreTheme.darkGreenText,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Products the clinic adds will appear here.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: StoreTheme.mutedText),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  height: 46,
                  child: OutlinedButton.icon(
                    onPressed: _fetchProducts,
                    icon: const Icon(
                      Icons.refresh_rounded,
                      size: 19,
                      color: StoreTheme.forestGreen,
                    ),
                    label: const Text(
                      'Refresh',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: StoreTheme.forestGreen,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: StoreTheme.warmWhite,
                      side: const BorderSide(color: StoreTheme.forestGreen),
                      padding: const EdgeInsets.symmetric(horizontal: 22),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    final filtered = _filteredProducts;
    final bool hasCategories = _categories.length > 1;

    return RefreshIndicator(
      onRefresh: _loadAllStoreData,
      color: StoreTheme.forestGreen,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 84),
        children: [
          _searchInput(
            controller: _productSearchCtrl,
            hint: 'Search products',
            query: _productSearch,
            onChanged: (v) => setState(() => _productSearch = v),
            onClear: () {
              _productSearchCtrl.clear();
              setState(() => _productSearch = '');
            },
          ),
          if (hasCategories) ...[
            const SizedBox(height: 10),
            ClinicStoreDropdown(
              semanticLabel: 'Category',
              value: _selectedCategory,
              options: _categories,
              onChanged: (v) => setState(() => _selectedCategory = v),
            ),
          ],
          const SizedBox(height: 14),
          if (filtered.isEmpty)
            _buildNoMatchingProductsCard()
          else
            ...filtered.map(_productCard),
        ],
      ),
    );
  }

  Widget _productCard(GymProduct p) {
    final bool isUpdating = _updatingCartIds.contains(p.id);
    final int cartQty = _cartQtyFor(p.id);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: StoreTheme.warmWhite,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ProductDetailScreen(
                  productId: p.id,
                  onCartUpdated: () => _fetchCart(showSpinner: false),
                ),
              ),
            );
          },
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: StoreTheme.cardBorder),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                StoreProductImage(imageUrl: p.image, size: 86, radius: 12),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.name,
                        softWrap: true,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: StoreTheme.darkGreenText,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '₹${p.price.toStringAsFixed(0)}',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: StoreTheme.darkGreenText,
                            ),
                          ),
                          if (p.originalPrice != null &&
                              p.originalPrice! > p.price)
                            Text(
                              '₹${p.originalPrice!.toStringAsFixed(0)}',
                              style: const TextStyle(
                                fontSize: 13,
                                color: StoreTheme.mutedText,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (!p.inStock)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFECEFE9),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: StoreTheme.sageBorder,
                                ),
                              ),
                              child: const Text(
                                'Out of stock',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: StoreTheme.mutedText,
                                ),
                              ),
                            )
                          else
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {},
                              child: SizedBox(
                                height: 38,
                                child: OutlinedButton.icon(
                                  onPressed: isUpdating
                                      ? null
                                      : () => _handleAddToCart(p),
                                  icon: isUpdating
                                      ? const SizedBox(
                                          width: 14,
                                          height: 14,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: StoreTheme.forestGreen,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.add_rounded,
                                          size: 18,
                                          color: StoreTheme.forestGreen,
                                        ),
                                  label: Text(
                                    isUpdating ? 'Adding...' : 'Add',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: StoreTheme.darkGreenText,
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    backgroundColor: StoreTheme.warmWhite,
                                    side: const BorderSide(
                                      color: StoreTheme.forestGreen,
                                      width: 1.2,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          if (cartQty > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: StoreTheme.mintSelectedFill,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '$cartQty in cart',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: StoreTheme.forestGreen,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNoMatchingProductsCard() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: StoreTheme.warmWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: StoreTheme.cardBorder),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.search_off_rounded,
            size: 42,
            color: StoreTheme.forestGreen,
          ),
          const SizedBox(height: 12),
          const Text(
            'No matching products',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: StoreTheme.darkGreenText,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Try another search or clear your active filters.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.5, color: StoreTheme.mutedText),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 44,
            child: OutlinedButton(
              onPressed: _clearProductFilters,
              style: OutlinedButton.styleFrom(
                foregroundColor: StoreTheme.darkGreenText,
                side: const BorderSide(color: StoreTheme.sageBorder),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Clear filters',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Tab 1: Cart ───────────────────────────────────────────────────────────

  Widget _buildCartTab() {
    if (_loadingCart) {
      return const Center(
        child: CircularProgressIndicator(color: StoreTheme.forestGreen),
      );
    }

    if (_cartError != null && _cart.items.isEmpty) {
      return _buildErrorCard(message: _cartError!, onRetry: _fetchCart);
    }

    if (_cart.items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _fetchCart,
        color: StoreTheme.forestGreen,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 48, 20, 84),
          children: [
            Column(
              children: [
                const StoreEmptyIllustration(
                  icon: Icons.shopping_basket_outlined,
                ),
                const SizedBox(height: 18),
                const Text(
                  'Your cart is empty',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: StoreTheme.darkGreenText,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Add a product to see it here.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: StoreTheme.mutedText),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: () => setState(() => _activeTab = 0),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: StoreTheme.forestGreen,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'Browse products',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    final int totalUnits = _cart.items.fold<int>(0, (s, i) => s + i.quantity);
    final double subtotal = _cart.items.fold<double>(
      0,
      (s, i) => s + (i.price * i.quantity),
    );

    return RefreshIndicator(
      onRefresh: _fetchCart,
      color: StoreTheme.forestGreen,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 92),
        children: [
          const Text(
            'Your cart',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: StoreTheme.darkGreenText,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 12),

          ..._cart.items.map(_cartItemCard),

          const SizedBox(height: 8),
          const Divider(color: StoreTheme.cardBorder, thickness: 1.2),
          const SizedBox(height: 10),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Subtotal ($totalUnits ${totalUnits == 1 ? 'item' : 'items'})',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: StoreTheme.darkGreenText,
                  ),
                ),
              ),
              Text(
                '₹${subtotal.toStringAsFixed(0)}',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: StoreTheme.darkGreenText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          SizedBox(
            height: 52,
            child: ElevatedButton(
              onPressed: _openCheckoutModal,
              style: ElevatedButton.styleFrom(
                backgroundColor: StoreTheme.forestGreen,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text(
                'Review order',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cartItemCard(GymCartItem item) {
    final bool isUpdating = _updatingCartIds.contains(item.productId);
    final prod = _findProduct(item.productId);
    final bool atStockLimit = prod != null && item.quantity >= prod.quantity;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: StoreTheme.warmWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: StoreTheme.cardBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          StoreProductImage(imageUrl: item.image, size: 78, radius: 12),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        item.productName,
                        softWrap: true,
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: StoreTheme.darkGreenText,
                          height: 1.25,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: isUpdating
                          ? null
                          : () => _handleRemoveCartItem(item.productId),
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        color: StoreTheme.mutedText,
                        size: 21,
                      ),
                      tooltip: 'Remove item',
                      constraints: const BoxConstraints(
                        minWidth: 40,
                        minHeight: 40,
                      ),
                      padding: EdgeInsets.zero,
                    ),
                  ],
                ),
                Text(
                  '₹${item.price.toStringAsFixed(0)}',
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: StoreTheme.darkGreenText,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  decoration: BoxDecoration(
                    color: StoreTheme.warmWhite,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: StoreTheme.sageBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _qtyStepperBtn(
                        icon: Icons.remove_rounded,
                        tooltip: 'Decrease quantity',
                        onTap: isUpdating
                            ? null
                            : () => _handleUpdateCartQty(
                                item.productId,
                                item.quantity - 1,
                              ),
                      ),
                      Container(
                        constraints: const BoxConstraints(minWidth: 34),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: isUpdating
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: StoreTheme.forestGreen,
                                ),
                              )
                            : Text(
                                '${item.quantity}',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: StoreTheme.darkGreenText,
                                ),
                              ),
                      ),
                      _qtyStepperBtn(
                        icon: Icons.add_rounded,
                        tooltip: 'Increase quantity',
                        onTap: (isUpdating || atStockLimit)
                            ? null
                            : () => _handleUpdateCartQty(
                                item.productId,
                                item.quantity + 1,
                              ),
                      ),
                    ],
                  ),
                ),
                if (atStockLimit)
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Text(
                      'Max stock (${prod.quantity}) reached',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: StoreTheme.mutedText,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _qtyStepperBtn({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 40,
          height: 36,
          decoration: BoxDecoration(
            color: onTap != null
                ? StoreTheme.paleSage
                : StoreTheme.paleSage.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: Icon(
            icon,
            size: 18,
            color: onTap != null
                ? StoreTheme.forestGreen
                : StoreTheme.mutedText.withValues(alpha: 0.5),
          ),
        ),
      ),
    );
  }

  // ── Tab 2: Orders ─────────────────────────────────────────────────────────

  List<GymOrder> get _filteredOrders {
    final q = _orderSearch.toLowerCase().trim();
    return _orders.where((o) {
      final matchesSearch =
          q.isEmpty ||
          o.orderNumber.toLowerCase().contains(q) ||
          o.items.any((i) => i.productName.toLowerCase().contains(q));
      final normalizedSelected = _selectedOrderStatus.toLowerCase().trim();
      final displayStatus = StoreTheme.formatOrderStatusLabel(
        o.orderStatus,
      ).toLowerCase().trim();
      final matchesStatus =
          _selectedOrderStatus == 'All orders' ||
          displayStatus == normalizedSelected ||
          o.orderStatus.toLowerCase().trim() == normalizedSelected;
      return matchesSearch && matchesStatus;
    }).toList();
  }

  Future<void> _openOrderStatusFilterSheet() async {
    final String? picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetCtx) {
        return SafeArea(
          top: false,
          child: Container(
            decoration: const BoxDecoration(
              color: StoreTheme.warmWhite,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: StoreTheme.sageBorder,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Filter by status',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: StoreTheme.darkGreenText,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(sheetCtx).pop(),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: StoreTheme.darkGreenText,
                        ),
                        constraints: const BoxConstraints(
                          minWidth: 36,
                          minHeight: 36,
                        ),
                        padding: EdgeInsets.zero,
                      ),
                    ],
                  ),
                  const Divider(height: 16, color: StoreTheme.paleSage),
                  for (int i = 0; i < _orderStatusOptions.length; i++) ...[
                    if (i > 0)
                      const Divider(height: 1, color: StoreTheme.paleSage),
                    _statusSheetChoiceRow(
                      label: _orderStatusOptions[i],
                      selected: _orderStatusOptions[i] == _selectedOrderStatus,
                      onTap: () =>
                          Navigator.of(sheetCtx).pop(_orderStatusOptions[i]),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );

    if (picked != null && mounted && picked != _selectedOrderStatus) {
      setState(() => _selectedOrderStatus = picked);
    }
  }

  Widget _statusSheetChoiceRow({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? StoreTheme.mintSelectedFill : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 20,
              color: selected ? StoreTheme.forestGreen : StoreTheme.mutedText,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: StoreTheme.darkGreenText,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOrdersTab() {
    if (_loadingOrders) {
      return const Center(
        child: CircularProgressIndicator(color: StoreTheme.forestGreen),
      );
    }

    if (_ordersError != null && _orders.isEmpty) {
      return _buildErrorCard(message: _ordersError!, onRetry: _fetchOrders);
    }

    // Summary totals computed across ALL orders (independent of current search/status filter)
    final int totalOrders =
        int.tryParse(_orderSummary['totalOrders']?.toString() ?? '') ??
        _orders.length;
    double totalSpent =
        double.tryParse(_orderSummary['totalSpent']?.toString() ?? '') ?? 0.0;
    if (totalSpent == 0.0 && _orders.isNotEmpty) {
      totalSpent = _orders.fold<double>(
        0.0,
        (s, o) => s + (o.isCancelled ? 0.0 : o.total),
      );
    }
    final int activeCount = _orders.where((o) {
      final st = o.orderStatus.toLowerCase().trim();
      return !o.isCancelled &&
          st != 'delivered' &&
          st != 'completed' &&
          st != 'cancelled' &&
          st != 'rejected';
    }).length;
    final int deliveredCount = _orders.where((o) {
      final st = o.orderStatus.toLowerCase().trim();
      return st == 'delivered' || st == 'completed';
    }).length;

    final filtered = _filteredOrders;

    return RefreshIndicator(
      onRefresh: _fetchOrders,
      color: StoreTheme.forestGreen,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
        children: [
          const Text(
            'Order history',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: StoreTheme.darkGreenText,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 12),

          // Compact 2x2 summary panel (always visible after load, even with 0 orders)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: StoreTheme.sageSummaryBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: StoreTheme.sageBorder),
            ),
            child: Column(
              children: [
                IntrinsicHeight(
                  child: Row(
                    children: [
                      Expanded(
                        child: _summaryCell(
                          icon: Icons.shopping_bag_outlined,
                          label: 'Total orders',
                          value: '$totalOrders',
                        ),
                      ),
                      const VerticalDivider(
                        color: StoreTheme.sageBorder,
                        width: 20,
                      ),
                      Expanded(
                        child: _summaryCell(
                          icon: Icons.currency_rupee_rounded,
                          label: 'Total spent',
                          value: '₹${totalSpent.toStringAsFixed(2)}',
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(color: StoreTheme.sageBorder, height: 20),
                IntrinsicHeight(
                  child: Row(
                    children: [
                      Expanded(
                        child: _summaryCell(
                          icon: Icons.local_shipping_outlined,
                          label: 'Active orders',
                          value: '$activeCount',
                        ),
                      ),
                      const VerticalDivider(
                        color: StoreTheme.sageBorder,
                        width: 20,
                      ),
                      Expanded(
                        child: _summaryCell(
                          icon: Icons.check_circle_outline_rounded,
                          label: 'Delivered',
                          value: '$deliveredCount',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Search by order number or product name
          _searchInput(
            controller: _orderSearchCtrl,
            hint: 'Order number or product name',
            query: _orderSearch,
            onChanged: (v) => setState(() => _orderSearch = v),
            onClear: () {
              _orderSearchCtrl.clear();
              setState(() => _orderSearch = '');
            },
          ),
          const SizedBox(height: 10),

          // Status filter trigger opening themed bottom sheet
          Semantics(
            button: true,
            label: 'Filter by status',
            value: _selectedOrderStatus,
            child: InkWell(
              onTap: _openOrderStatusFilterSheet,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 13,
                ),
                decoration: BoxDecoration(
                  color: StoreTheme.warmWhite,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _selectedOrderStatus != 'All orders'
                        ? StoreTheme.forestGreen
                        : StoreTheme.sageBorder,
                    width: _selectedOrderStatus != 'All orders' ? 1.5 : 1.2,
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.filter_alt_outlined,
                      size: 20,
                      color: StoreTheme.forestGreen,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _selectedOrderStatus,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: StoreTheme.darkGreenText,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 22,
                      color: StoreTheme.darkGreenText,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          if (_orders.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 26),
              decoration: BoxDecoration(
                color: StoreTheme.warmWhite,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: StoreTheme.cardBorder),
              ),
              child: Column(
                children: [
                  const StoreParcelEmptyIllustration(size: 88),
                  const SizedBox(height: 14),
                  const Text(
                    'No orders yet',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: StoreTheme.darkGreenText,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Your orders will appear here after checkout.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: StoreTheme.mutedText),
                  ),
                  const SizedBox(height: 18),
                  ElevatedButton.icon(
                    onPressed: () => setState(() => _activeTab = 0),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: StoreTheme.forestGreen,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 13,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.shopping_bag_outlined, size: 19),
                    label: const Text(
                      'Browse products',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else if (filtered.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: StoreTheme.warmWhite,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: StoreTheme.cardBorder),
              ),
              child: Column(
                children: [
                  const Icon(
                    Icons.search_off_rounded,
                    size: 40,
                    color: StoreTheme.forestGreen,
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'No matching orders',
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      color: StoreTheme.darkGreenText,
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () {
                      _orderSearchCtrl.clear();
                      setState(() {
                        _orderSearch = '';
                        _selectedOrderStatus = 'All orders';
                      });
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: StoreTheme.darkGreenText,
                      side: const BorderSide(color: StoreTheme.sageBorder),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Clear filters',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            )
          else
            ...filtered.map(_orderCard),
        ],
      ),
    );
  }

  Widget _summaryCell({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      children: [
        Icon(icon, size: 22, color: StoreTheme.forestGreen),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: StoreTheme.mutedText,
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 17.5,
                    fontWeight: FontWeight.w800,
                    color: StoreTheme.darkGreenText,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _orderCard(GymOrder order) {
    final cleanOrdNum = order.orderNumber.replaceFirst(RegExp(r'^#'), '');
    final statusLabel = StoreTheme.formatOrderStatusLabel(order.orderStatus);
    final statusBg = StoreTheme.statusPillBg(order.orderStatus);
    final statusFg = StoreTheme.statusPillFg(order.orderStatus);
    final int totalUnits = order.items.fold<int>(0, (s, i) => s + i.quantity);
    final int itemCountDisplay = totalUnits > 0
        ? totalUnits
        : order.items.length;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: StoreTheme.warmWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: StoreTheme.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Order #$cleanOrdNum',
                            style: const TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w800,
                              color: StoreTheme.darkGreenText,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            DateFormat('dd MMM yyyy').format(order.createdAt),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: StoreTheme.mutedText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: statusBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        statusLabel,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: statusFg,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (order.items.isNotEmpty)
                  for (int i = 0; i < order.items.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    Row(
                      children: [
                        StoreProductImage(
                          imageUrl: order.items[i].image,
                          size: 46,
                          radius: 10,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            order.items[i].productName,
                            softWrap: true,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: StoreTheme.darkGreenText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ]
                else
                  const Row(
                    children: [
                      StoreProductImage(imageUrl: null, size: 46, radius: 10),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Store order',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: StoreTheme.mutedText,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(BrandHex.tint5)),
          InkWell(
            onTap: () => _openOrderDetailsSheet(order),
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '$itemCountDisplay ${itemCountDisplay == 1 ? 'item' : 'items'}',
                          maxLines: 1,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            color: StoreTheme.mutedText,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '₹${order.total.toStringAsFixed(2)}',
                          maxLines: 1,
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: StoreTheme.darkGreenText,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const Expanded(
                    flex: 3,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'View order',
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: StoreTheme.forestGreen,
                              ),
                            ),
                            SizedBox(width: 2),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 19,
                              color: StoreTheme.forestGreen,
                            ),
                          ],
                        ),
                      ),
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

  void _openOrderDetailsSheet(GymOrder order) {
    final cleanOrdNum = order.orderNumber.replaceFirst(RegExp(r'^#'), '');
    final statusLabel = StoreTheme.formatOrderStatusLabel(order.orderStatus);

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetCtx) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.86,
        ),
        decoration: const BoxDecoration(
          color: StoreTheme.warmIvory,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          MediaQuery.of(sheetCtx).padding.bottom + 24,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: StoreTheme.sageBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Order #$cleanOrdNum',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: StoreTheme.darkGreenText,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${DateFormat('dd MMM yyyy').format(order.createdAt)} · $statusLabel',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: StoreTheme.forestGreen,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(sheetCtx),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: StoreTheme.mutedText,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _buildOrderTimeline(order.orderStatus),
              const SizedBox(height: 16),
              const Text(
                'Items',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: StoreTheme.darkGreenText,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: StoreTheme.warmWhite,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: StoreTheme.cardBorder),
                ),
                child: Column(
                  children: order.items
                      .map(
                        (item) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              StoreProductImage(
                                imageUrl: item.image,
                                size: 46,
                                radius: 10,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '${item.productName} × ${item.quantity}',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: StoreTheme.darkGreenText,
                                  ),
                                ),
                              ),
                              Text(
                                '₹${item.subtotal.toStringAsFixed(0)}',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: StoreTheme.darkGreenText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: StoreTheme.sageSummaryBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: StoreTheme.sageBorder),
                ),
                child: Column(
                  children: [
                    _summaryLine(
                      'Subtotal',
                      '₹${order.subtotal.toStringAsFixed(0)}',
                    ),
                    const SizedBox(height: 4),
                    _summaryLine('Tax', '₹${order.tax.toStringAsFixed(0)}'),
                    const Divider(color: StoreTheme.sageBorder),
                    _summaryLine(
                      'Total',
                      '₹${order.total.toStringAsFixed(0)}',
                      bold: true,
                    ),
                    const SizedBox(height: 4),
                    _summaryLine(
                      'Payment',
                      StoreTheme.formatOrderStatusLabel(order.paymentMethod),
                    ),
                  ],
                ),
              ),
              if (order.shippingAddress != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: StoreTheme.warmWhite,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: StoreTheme.cardBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Shipping Address',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: StoreTheme.darkGreenText,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        order.shippingAddress!.fullName,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: StoreTheme.darkGreenText,
                        ),
                      ),
                      Text(
                        '${order.shippingAddress!.address}, ${order.shippingAddress!.city}, ${order.shippingAddress!.state} ${order.shippingAddress!.postalCode}',
                        style: const TextStyle(
                          fontSize: 13,
                          color: StoreTheme.mutedText,
                        ),
                      ),
                      Text(
                        order.shippingAddress!.phone,
                        style: const TextStyle(
                          fontSize: 13,
                          color: StoreTheme.mutedText,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              if (order.orderStatus == 'placed')
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: OutlinedButton.icon(
                    onPressed: _cancellingOrderId == order.id
                        ? null
                        : () {
                            Navigator.pop(sheetCtx);
                            _handleCancelOrder(order);
                          },
                    icon: const Icon(
                      Icons.cancel_outlined,
                      size: 18,
                      color: StoreTheme.errorText,
                    ),
                    label: const Text(
                      'Cancel Order',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: StoreTheme.errorText,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: StoreTheme.errorBg,
                      side: const BorderSide(color: StoreTheme.errorBorder),
                      minimumSize: const Size.fromHeight(46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(sheetCtx);
                  setState(() => _activeTab = 0);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: StoreTheme.forestGreen,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(48),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'Order Again',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _summaryLine(String label, String val, {bool bold = false}) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Text(
        label,
        style: TextStyle(
          fontSize: bold ? 15 : 13.5,
          fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
          color: bold ? StoreTheme.darkGreenText : StoreTheme.mutedText,
        ),
      ),
      Text(
        val,
        style: TextStyle(
          fontSize: bold ? 16 : 13.5,
          fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
          color: bold ? StoreTheme.forestGreen : StoreTheme.darkGreenText,
        ),
      ),
    ],
  );

  Widget _buildOrderTimeline(String status) {
    final lower = status.toLowerCase();
    if (lower == 'cancelled' || lower == 'rejected') {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: StoreTheme.errorBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: StoreTheme.errorBorder),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.cancel_outlined,
              color: StoreTheme.errorText,
              size: 20,
            ),
            const SizedBox(width: 8),
            Text(
              'This order was $lower',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: StoreTheme.errorText,
              ),
            ),
          ],
        ),
      );
    }

    int step = 1;
    if (lower == 'approved' || lower == 'shipped') step = 2;
    if (lower == 'delivered' || lower == 'completed') step = 3;

    const steps = ['Placed', 'Shipped', 'Delivered'];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (int i = 0; i < steps.length; i++) ...[
          Expanded(
            flex: 3,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: step >= i + 1
                        ? StoreTheme.forestGreen
                        : StoreTheme.paleSage,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: step >= i + 1
                      ? const Icon(
                          Icons.check_rounded,
                          color: Colors.white,
                          size: 16,
                        )
                      : Text(
                          '${i + 1}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                            color: StoreTheme.mutedText,
                          ),
                        ),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    steps[i],
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: step >= i + 1
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: step >= i + 1
                          ? StoreTheme.forestGreen
                          : StoreTheme.mutedText,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (i < steps.length - 1)
            Expanded(
              flex: 1,
              child: Padding(
                padding: const EdgeInsets.only(top: 13),
                child: Container(
                  height: 2,
                  color: step > i + 1
                      ? StoreTheme.forestGreen
                      : StoreTheme.sageBorder,
                ),
              ),
            ),
        ],
      ],
    );
  }

  // ── Shared UI Helpers ─────────────────────────────────────────────────────

  Widget _searchInput({
    required TextEditingController controller,
    required String hint,
    required String query,
    required ValueChanged<String> onChanged,
    required VoidCallback onClear,
  }) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      style: const TextStyle(
        fontSize: 15,
        color: StoreTheme.darkGreenText,
        fontWeight: FontWeight.w500,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: StoreTheme.mutedText, fontSize: 14.5),
        prefixIcon: const Icon(
          Icons.search_rounded,
          color: StoreTheme.mutedText,
          size: 21,
        ),
        suffixIcon: query.isNotEmpty
            ? IconButton(
                onPressed: onClear,
                icon: const Icon(
                  Icons.close_rounded,
                  size: 19,
                  color: StoreTheme.mutedText,
                ),
                tooltip: 'Clear search',
              )
            : null,
        filled: true,
        fillColor: StoreTheme.warmWhite,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: StoreTheme.sageBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: StoreTheme.sageBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(
            color: StoreTheme.forestGreen,
            width: 1.8,
          ),
        ),
      ),
    );
  }

  Widget _buildErrorCard({
    required String message,
    required Future<void> Function() onRetry,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: StoreTheme.warmWhite,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: StoreTheme.cardBorder),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                size: 42,
                color: StoreTheme.errorText,
              ),
              const SizedBox(height: 12),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: StoreTheme.darkGreenText,
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 46,
                child: ElevatedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text(
                    'Retry',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: StoreTheme.forestGreen,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
