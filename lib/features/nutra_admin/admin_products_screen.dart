import 'package:nutraite/core/brand/brand.dart';
import 'package:nutraite/core/extensions/string_extension.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:nutraite/core/services/device_downloads.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'admin_bottom_nav.dart';
import 'admin_navigation.dart';
import 'products/product_sheets.dart';
import 'products/products_repository.dart';
import 'ui/admin_ui.dart';

class AdminProductsScreen extends StatefulWidget {
  const AdminProductsScreen({super.key, this.repository});

  final ProductsRepository? repository;

  @override
  State<AdminProductsScreen> createState() => _AdminProductsScreenState();
}

class _AdminProductsScreenState extends State<AdminProductsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late final ProductsRepository _repository;
  final TextEditingController _searchCtrl = TextEditingController();

  bool _loading = true;
  bool _ordersLoading = false;
  bool _exporting = false;
  bool _filtersOpen = false;
  bool _isGridView = false;
  String? _loadError;
  String? _ordersError;

  List<Map<String, dynamic>> _products = <Map<String, dynamic>>[];
  Map<String, dynamic> _stats = <String, dynamic>{
    'totalProducts': 0,
    'activeProducts': 0,
    'lowStockProducts': 0,
    'totalInventoryValue': 0,
  };
  List<Map<String, dynamic>> _members = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _orders = <Map<String, dynamic>>[];

  String _search = '';
  String _statusFilter = 'all';
  String _categoryFilter = 'all';

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? const DefaultProductsRepository();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
      if (_tabController.index == 1 && _orders.isEmpty && !_ordersLoading) {
        _fetchOrders();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _fetchData();
      _fetchMembers();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchData() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final result = await _repository.fetchInventory();
      if (!mounted) return;
      setState(() {
        _products = result.products;
        _stats = result.stats;
      });
    } catch (e) {
      debugPrint('Products load error: $e');
      if (!mounted) return;
      setState(() => _loadError = 'Failed to load products');
      _snack('Failed to load products', error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _fetchMembers() async {
    try {
      final members = await _repository.fetchMembers();
      if (mounted) setState(() => _members = members);
    } catch (e) {
      debugPrint('Members load error: $e');
    }
  }

  Future<void> _fetchOrders() async {
    if (!mounted) return;
    setState(() {
      _ordersLoading = true;
      _ordersError = null;
    });
    try {
      final orders = await _repository.fetchOrders();
      if (mounted) setState(() => _orders = orders);
    } catch (e) {
      debugPrint('Orders load error: $e');
      if (mounted) {
        setState(() => _ordersError = 'Failed to load sales history');
        _snack('Failed to load sales history', error: true);
      }
    } finally {
      if (mounted) setState(() => _ordersLoading = false);
    }
  }

  Future<void> _toggleStatus(String id) async {
    try {
      await _repository.toggleStatus(id);
      _snack('Product status updated');
      await _fetchData();
    } catch (_) {
      _snack('Failed to toggle status', error: true);
    }
  }

  Future<void> _deleteProduct(String id) async {
    try {
      await _repository.deleteProduct(id);
      _snack('Product deleted');
      await _fetchData();
    } catch (_) {
      _snack('Failed to delete product', error: true);
    }
  }

  Future<void> _exportExcel() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final isSalesTab = _tabController.index == 1;
      final saved = isSalesTab
          ? await exportProductSalesExcel(_saleRows)
          : await exportProductInventoryExcel(_filtered);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AdminTokens.olive,
          content: Text('Exported to ${saved.location}: ${saved.fileName}'),
          action: saved.openTarget.isNotEmpty
              ? SnackBarAction(
                  label: 'Open',
                  textColor: Colors.white,
                  onPressed: () => DeviceDownloads.open(saved),
                )
              : null,
        ),
      );
    } catch (_) {
      _snack('Excel export failed', error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: error ? AdminTokens.error : AdminTokens.olive,
      ),
    );
  }

  bool get _hasActiveFilters =>
      _search.trim().isNotEmpty ||
      _statusFilter != 'all' ||
      _categoryFilter != 'all';

  List<Map<String, dynamic>> get _filtered {
    final q = _search.trim().toLowerCase();
    return _products.where((p) {
      final name = (p['name'] ?? '').toString().toLowerCase();
      final sku = (p['sku'] ?? '').toString().toLowerCase();
      final matchSearch = q.isEmpty || name.contains(q) || sku.contains(q);
      final matchStatus = _statusFilter == 'all' ||
          (_statusFilter == 'active' && p['isActive'] == true) ||
          (_statusFilter == 'inactive' && p['isActive'] != true);
      final matchCategory =
          _categoryFilter == 'all' || p['category'] == _categoryFilter;
      return matchSearch && matchStatus && matchCategory;
    }).toList();
  }

  List<Map<String, dynamic>> get _saleRows {
    final rows = <Map<String, dynamic>>[];
    for (final order in _orders) {
      final memberName = (order['memberId']?['fullName'] ??
              order['shippingAddress']?['fullName'] ??
              order['memberEmail'] ??
              'Unknown')
          .toString();
      final items = order['items'];
      if (items is List) {
        for (final item in items) {
          if (item is! Map) continue;
          final qty = productToInt(item['quantity']);
          final price = productToDouble(item['price']);
          rows.add(<String, dynamic>{
            'date': order['createdAt'],
            'memberName': memberName,
            'productName': (item['productName'] ??
                    item['productId']?['name'] ??
                    'Product')
                .toString(),
            'quantity': qty,
            'price': price,
            'total': productToDouble(item['subtotal'] ?? (qty * price)),
          });
        }
      }
    }
    rows.sort((a, b) {
      final da = DateTime.tryParse(a['date']?.toString() ?? '') ?? DateTime(2000);
      final db = DateTime.tryParse(b['date']?.toString() ?? '') ?? DateTime(2000);
      return db.compareTo(da);
    });
    return rows;
  }

  void _openAddSheet() {
    showProductFormSheet(
      context: context,
      repository: _repository,
      onSuccess: (msg) {
        _snack(msg);
        _fetchData();
      },
    );
  }

  void _openEditSheet(Map<String, dynamic> product) {
    showProductFormSheet(
      context: context,
      repository: _repository,
      product: product,
      onSuccess: (msg) {
        _snack(msg);
        _fetchData();
      },
    );
  }

  void _openViewSheet(Map<String, dynamic> product) {
    showProductDetailSheet(
      context: context,
      product: product,
      onEdit: () => _openEditSheet(product),
      onSell: () => _openSellSheet(product),
    );
  }

  void _openSellSheet([Map<String, dynamic>? product]) {
    showDirectSaleSheet(
      context: context,
      repository: _repository,
      members: _members,
      products: _products.where((p) => p['isActive'] == true).toList(),
      preselectedProductId: product?['_id']?.toString(),
      preselectedProductName: product?['name']?.toString(),
      onSuccess: () {
        _snack('Direct sale created successfully');
        _fetchData();
        if (_tabController.index == 1) _fetchOrders();
      },
    );
  }

  void _confirmDelete(Map<String, dynamic> product) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AdminTokens.border),
        ),
        title: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AdminTokens.errorSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.warning_amber_rounded,
                color: AdminTokens.error,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Delete Product?'.t,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AdminTokens.text,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          'Delete "${product['name']}"? This action cannot be undone.',
          style: const TextStyle(fontSize: 14, color: AdminTokens.sub, height: 1.4),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx),
            style: adminSecondaryButtonStyle(foreground: AdminTokens.sub),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AdminTokens.error,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, AdminTokens.buttonHeight),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AdminTokens.fieldRadius),
              ),
            ),
            onPressed: () {
              Navigator.pop(ctx);
              _deleteProduct((product['_id'] ?? '').toString());
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final isWide = MediaQuery.sizeOf(context).width >= 900;
    final onSalesTab = _tabController.index == 1;

    return Scaffold(
      backgroundColor: AdminTokens.background,
      drawer: const NutraAdminDrawer(currentRoute: 'Products'),
      bottomNavigationBar: isWide ? null : const AdminBottomNav(activeIndex: -1),
      appBar: AdminHeader(
        title: 'Products'.t,
        refreshKey: const ValueKey('products_refresh'),
        onRefresh: onSalesTab ? _fetchOrders : _fetchData,
        tabs: adminTabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Inventory'),
            Tab(text: 'Sales History'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: ValueKey(onSalesTab ? 'products_fab_sell' : 'products_fab_add'),
        heroTag: onSalesTab ? 'sell_product_fab' : 'add_product_fab',
        backgroundColor: AdminTokens.olive,
        foregroundColor: Colors.white,
        elevation: 3,
        shape: const StadiumBorder(),
        icon: Icon(
          onSalesTab ? Icons.shopping_cart_outlined : Icons.add_rounded,
          size: 20,
        ),
        label: Text(
          onSalesTab ? 'Sell Product' : 'Add Product'.t,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
        onPressed: onSalesTab ? () => _openSellSheet() : _openAddSheet,
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: AdminTokens.olive),
            )
          : TabBarView(
              controller: _tabController,
              children: [
                _buildInventoryTab(),
                _buildSalesTab(),
              ],
            ),
    );
  }

  Widget _buildInventoryTab() {
    final filtered = _filtered;
    return RefreshIndicator(
      color: AdminTokens.olive,
      onRefresh: _fetchData,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final compactCards = width < 260;
          final gridCols = width >= 680 ? 3 : (width >= 300 ? 2 : 1);

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 108),
            children: [
              _ProductEntrance(
                child: _buildStats(singleColumn: compactCards),
              ),
              const SizedBox(height: 14),
              _buildSearchAndControls(width),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Showing ${filtered.length} product${filtered.length == 1 ? '' : 's'}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AdminTokens.sub,
                      ),
                    ),
                  ),
                  if (_hasActiveFilters)
                    TextButton(
                      key: const ValueKey('products_clear_filters'),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() {
                          _search = '';
                          _statusFilter = 'all';
                          _categoryFilter = 'all';
                        });
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: AdminTokens.olive,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 32),
                      ),
                      child: const Text(
                        'Clear',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              if (_loadError != null && _products.isEmpty)
                _buildErrorState(_loadError!, _fetchData)
              else if (filtered.isEmpty)
                _buildEmpty(
                  _hasActiveFilters
                      ? 'No products match your filters'
                      : 'No products found',
                  Icons.inventory_2_outlined,
                )
              else if (_isGridView)
                _buildProductGrid(filtered, gridCols)
              else
                ...filtered.map(
                  (p) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _ProductListCard(
                      product: p,
                      onTap: () => _openViewSheet(p),
                      onSell: () => _openSellSheet(p),
                      onEdit: () => _openEditSheet(p),
                      onToggle: () => _toggleStatus((p['_id'] ?? '').toString()),
                      onDelete: () => _confirmDelete(p),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildStats({required bool singleColumn}) {
    final cards = <Widget>[
      _SummaryStatCard(
        key: const ValueKey('stat_total_products'),
        label: 'Total Products'.t,
        value: '${_stats['totalProducts'] ?? 0}',
        accent: const Color(BrandHex.staff),
        bg: const Color(BrandHex.tintPale),
        iconBg: const Color(BrandHex.tint9),
        icon: Icons.inventory_2_outlined,
      ),
      _SummaryStatCard(
        key: const ValueKey('stat_active_products'),
        label: 'Active',
        value: '${_stats['activeProducts'] ?? 0}',
        accent: const Color(BrandHex.primaryMid),
        bg: const Color(BrandHex.tintPale),
        iconBg: const Color(BrandHex.tint1),
        icon: Icons.check_circle_outline_rounded,
      ),
      _SummaryStatCard(
        key: const ValueKey('stat_low_stock'),
        label: 'Low Stock',
        value: '${_stats['lowStockProducts'] ?? 0}',
        accent: const Color(0xFFF59E0B),
        bg: const Color(0xFFFFFBF0),
        iconBg: const Color(0xFFFEF0D1),
        icon: Icons.warning_amber_rounded,
      ),
      _SummaryStatCard(
        key: const ValueKey('stat_stock_value'),
        label: 'Stock Value',
        value: formatProductAmount(_stats['totalInventoryValue']),
        accent: const Color(0xFF7C3AED),
        bg: const Color(0xFFF7F4FF),
        iconBg: const Color(0xFFEDE7FE),
        icon: Icons.trending_up_rounded,
      ),
    ];

    if (singleColumn) {
      return Column(
        children: [
          for (var i = 0; i < cards.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            cards[i],
          ],
        ],
      );
    }

    return Column(
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: cards[0]),
              const SizedBox(width: 10),
              Expanded(child: cards[1]),
            ],
          ),
        ),
        const SizedBox(height: 10),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: cards[2]),
              const SizedBox(width: 10),
              Expanded(child: cards[3]),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSearchAndControls(double maxWidth) {
    final narrow = maxWidth < 310;
    final hasDropdownFilters = _statusFilter != 'all' || _categoryFilter != 'all';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const ValueKey('products_search_field'),
          controller: _searchCtrl,
          onChanged: (v) => setState(() => _search = v),
          decoration: adminInput(
            hint: 'Search by name or SKU...',
            icon: Icons.search_rounded,
            suffix: _search.isNotEmpty
                ? IconButton(
                    tooltip: 'Clear search',
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () {
                      _searchCtrl.clear();
                      setState(() => _search = '');
                    },
                  )
                : null,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _ActionPillButton(
                  key: const ValueKey('products_filters_toggle'),
                  icon: Icons.tune_rounded,
                  label: 'Filters',
                  selected: _filtersOpen,
                  showDot: hasDropdownFilters,
                  onTap: () => setState(() => _filtersOpen = !_filtersOpen),
                ),
                _ActionPillButton(
                  key: const ValueKey('products_excel_btn'),
                  icon: Icons.download_rounded,
                  label: _exporting ? 'Exporting...' : 'Excel',
                  onTap: _exporting ? null : _exportExcel,
                ),
              ],
            ),
            Container(
              height: 40,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: AdminTokens.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _ViewModeButton(
                    key: const ValueKey('products_view_grid'),
                    icon: Icons.grid_view_rounded,
                    tooltip: 'Grid view',
                    active: _isGridView,
                    onTap: () => setState(() => _isGridView = true),
                  ),
                  _ViewModeButton(
                    key: const ValueKey('products_view_list'),
                    icon: Icons.view_list_rounded,
                    tooltip: 'List view',
                    active: !_isGridView,
                    onTap: () => setState(() => _isGridView = false),
                  ),
                ],
              ),
            ),
          ],
        ),
        AdminAnimatedSize(
          child: _filtersOpen
              ? Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: narrow
                      ? Column(
                          children: [
                            _statusSelect(),
                            const SizedBox(height: 8),
                            _categorySelect(),
                          ],
                        )
                      : Row(
                          children: [
                            Expanded(child: _statusSelect()),
                            const SizedBox(width: 10),
                            Expanded(child: _categorySelect()),
                          ],
                        ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }

  Widget _statusSelect() => AdminSelectField<String>(
        key: const ValueKey('products_status_filter'),
        value: _statusFilter,
        dense: true,
        options: const [
          AdminOption('all', 'All Status', icon: Icons.layers_outlined),
          AdminOption('active', 'Active', icon: Icons.check_circle_outline),
          AdminOption('inactive', 'Inactive', icon: Icons.pause_circle_outline),
        ],
        onChanged: (v) => setState(() => _statusFilter = v),
      );

  Widget _categorySelect() => AdminSelectField<String>(
        key: const ValueKey('products_category_filter'),
        value: _categoryFilter,
        dense: true,
        options: [
          const AdminOption(
            'all',
            'All Categories',
            icon: Icons.grid_view_outlined,
          ),
          for (final c in kProductCategories)
            AdminOption(c, c, icon: productCategoryIcon(c)),
        ],
        onChanged: (v) => setState(() => _categoryFilter = v),
      );

  Widget _buildProductGrid(List<Map<String, dynamic>> items, int cols) {
    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += cols) {
      final slice = items.skip(i).take(cols).toList();
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var j = 0; j < cols; j++) ...[
                  if (j > 0) const SizedBox(width: 10),
                  Expanded(
                    child: j < slice.length
                        ? _ProductGridCard(
                            product: slice[j],
                            onTap: () => _openViewSheet(slice[j]),
                            onSell: () => _openSellSheet(slice[j]),
                            onEdit: () => _openEditSheet(slice[j]),
                            onToggle: () =>
                                _toggleStatus((slice[j]['_id'] ?? '').toString()),
                            onDelete: () => _confirmDelete(slice[j]),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }
    return Column(children: rows);
  }

  Widget _buildSalesTab() {
    if (_ordersLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AdminTokens.olive),
      );
    }
    final rows = _saleRows;
    final totalRevenue = rows.fold<double>(
      0,
      (sum, row) => sum + productToDouble(row['total']),
    );

    return RefreshIndicator(
      color: AdminTokens.olive,
      onRefresh: _fetchOrders,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 108),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: AdminTokens.cardDecoration(),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: AdminTokens.oliveSoft,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(
                    Icons.bar_chart_rounded,
                    color: AdminTokens.olive,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Sales History',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: AdminTokens.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${rows.length} transaction${rows.length == 1 ? '' : 's'} · ${formatProductAmount(totalRevenue)}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AdminTokens.sub,
                        ),
                      ),
                    ],
                  ),
                ),
                if (rows.isNotEmpty)
                  _ActionPillButton(
                    icon: Icons.download_rounded,
                    label: 'Excel',
                    onTap: _exporting ? null : _exportExcel,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (_ordersError != null && rows.isEmpty)
            _buildErrorState(_ordersError!, _fetchOrders)
          else if (rows.isEmpty)
            _buildEmpty('No products sold yet', Icons.shopping_bag_outlined)
          else
            ...rows.map((row) => _SaleRowCard(row: row)),
        ],
      ),
    );
  }

  Widget _buildEmpty(String msg, IconData icon) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        decoration: AdminTokens.cardDecoration(),
        child: Column(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: AdminTokens.oliveSoft,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, size: 28, color: AdminTokens.olive),
            ),
            const SizedBox(height: 12),
            Text(
              msg,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AdminTokens.text,
                fontWeight: FontWeight.w700,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _hasActiveFilters
                  ? 'Try adjusting your search or filter selections.'
                  : 'Use the button below to add or sell a product.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AdminTokens.sub, fontSize: 13),
            ),
          ],
        ),
      );

  Widget _buildErrorState(String msg, Future<void> Function() onRetry) =>
      Container(
        padding: const EdgeInsets.all(24),
        decoration: AdminTokens.cardDecoration(),
        child: Column(
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 40,
              color: AdminTokens.error,
            ),
            const SizedBox(height: 10),
            Text(
              msg,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AdminTokens.text,
                fontWeight: FontWeight.w700,
                fontSize: 14.5,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onRetry,
              style: adminPrimaryButtonStyle(),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Retry'),
            ),
          ],
        ),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// Summary Stat Card
// ─────────────────────────────────────────────────────────────────────────────
class _SummaryStatCard extends StatelessWidget {
  const _SummaryStatCard({
    super.key,
    required this.label,
    required this.value,
    required this.accent,
    required this.bg,
    required this.iconBg,
    required this.icon,
  });

  final String label;
  final String value;
  final Color accent;
  final Color bg;
  final Color iconBg;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.22)),
        boxShadow: AdminTokens.shadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 4,
            child: ColoredBox(color: accent),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: iconBg,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  alignment: Alignment.center,
                  child: Icon(icon, color: accent, size: 19),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AdminTokens.sub,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                          color: AdminTokens.text,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionPillButton extends StatelessWidget {
  const _ActionPillButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.showDot = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool selected;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AdminTokens.oliveSoft : Colors.white,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: selected ? AdminTokens.olive : AdminTokens.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 17,
                color: selected ? AdminTokens.olive : AdminTokens.text,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: selected ? AdminTokens.olive : AdminTokens.text,
                ),
              ),
              if (showDot) ...[
                const SizedBox(width: 6),
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: AdminTokens.success,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ViewModeButton extends StatelessWidget {
  const _ViewModeButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: active ? AdminTokens.olive : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          alignment: Alignment.center,
          child: Icon(
            icon,
            size: 19,
            color: active ? Colors.white : AdminTokens.sub,
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Compact Product Cards (List & Grid)
// ─────────────────────────────────────────────────────────────────────────────
class _ProductListCard extends StatelessWidget {
  const _ProductListCard({
    required this.product,
    required this.onTap,
    required this.onSell,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
  });

  final Map<String, dynamic> product;
  final VoidCallback onTap;
  final VoidCallback onSell;
  final VoidCallback onEdit;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final isActive = product['isActive'] == true;
    final name = (product['name'] ?? '').toString();
    final sku = (product['sku'] ?? '').toString();
    final qty = productToInt(product['quantity']);
    final reorder = productToInt(product['reorderLevel']);
    final imageUrl = resolveProductImageUrl(product['image']?.toString());

    final stockInfo = _stockVisual(qty, reorder);

    return Container(
      decoration: AdminTokens.cardDecoration(),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AdminTokens.radius),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AdminTokens.radius),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 6, 12),
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _ProductThumbnail(imageUrl: imageUrl, size: 50),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: AdminTokens.text,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'SKU: $sku',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AdminTokens.sub,
                                ),
                              ),
                              if (!isActive)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AdminTokens.errorSoft,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Text(
                                    'Inactive',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: AdminTokens.error,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    _StockBadge(
                      label: stockInfo.$1,
                      fg: stockInfo.$2,
                      bg: stockInfo.$3,
                    ),
                    _ProductActionsMenu(
                      productId: (product['_id'] ?? '').toString(),
                      isActive: isActive,
                      canSell: isActive && qty > 0,
                      onSell: onSell,
                      onView: onTap,
                      onEdit: onEdit,
                      onToggle: onToggle,
                      onDelete: onDelete,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Divider(height: 1, color: Color(BrandHex.tint9)),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: IntrinsicHeight(
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            children: [
                              Text(
                                formatProductAmount(product['price']),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: AdminTokens.text,
                                ),
                              ),
                              const SizedBox(height: 1),
                              const Text(
                                'Selling Price',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: AdminTokens.sub,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const VerticalDivider(
                          width: 1,
                          thickness: 1,
                          color: Color(BrandHex.tint9),
                        ),
                        Expanded(
                          child: Column(
                            children: [
                              Text(
                                '$qty',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: qty <= reorder
                                      ? stockInfo.$2
                                      : AdminTokens.text,
                                ),
                              ),
                              const SizedBox(height: 1),
                              const Text(
                                'Quantity',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: AdminTokens.sub,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProductGridCard extends StatelessWidget {
  const _ProductGridCard({
    required this.product,
    required this.onTap,
    required this.onSell,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
  });

  final Map<String, dynamic> product;
  final VoidCallback onTap;
  final VoidCallback onSell;
  final VoidCallback onEdit;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final isActive = product['isActive'] == true;
    final name = (product['name'] ?? '').toString();
    final sku = (product['sku'] ?? '').toString();
    final qty = productToInt(product['quantity']);
    final reorder = productToInt(product['reorderLevel']);
    final imageUrl = resolveProductImageUrl(product['image']?.toString());
    final stockInfo = _stockVisual(qty, reorder);

    return Container(
      decoration: AdminTokens.cardDecoration(),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AdminTokens.radius),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AdminTokens.radius),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _ProductThumbnail(imageUrl: imageUrl, size: 42),
                    const Spacer(),
                    _ProductActionsMenu(
                      productId: (product['_id'] ?? '').toString(),
                      isActive: isActive,
                      canSell: isActive && qty > 0,
                      onSell: onSell,
                      onView: onTap,
                      onEdit: onEdit,
                      onToggle: onToggle,
                      onDelete: onDelete,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AdminTokens.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'SKU: $sku',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: AdminTokens.sub),
                ),
                const SizedBox(height: 6),
                _StockBadge(
                  label: stockInfo.$1,
                  fg: stockInfo.$2,
                  bg: stockInfo.$3,
                ),
                const Spacer(),
                const SizedBox(height: 8),
                const Divider(height: 1, color: Color(BrandHex.tint9)),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        formatProductAmount(product['price']),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: AdminTokens.olive,
                        ),
                      ),
                    ),
                    Text(
                      'Qty: $qty',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AdminTokens.sub,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

(String, Color, Color) _stockVisual(int qty, int reorder) {
  if (qty <= 0) {
    return ('Out of Stock', AdminTokens.error, AdminTokens.errorSoft);
  }
  if (qty <= reorder) {
    return ('Low Stock', AdminTokens.warning, AdminTokens.warningSoft);
  }
  return ('In Stock', AdminTokens.success, AdminTokens.successSoft);
}

class _ProductThumbnail extends StatelessWidget {
  const _ProductThumbnail({required this.imageUrl, required this.size});

  final String imageUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AdminTokens.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AdminTokens.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: imageUrl.isNotEmpty
          ? Image.network(
              imageUrl,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const Icon(
                Icons.inventory_2_outlined,
                color: AdminTokens.sub,
                size: 22,
              ),
            )
          : const Icon(
              Icons.inventory_2_outlined,
              color: AdminTokens.sub,
              size: 22,
            ),
    );
  }
}

class _StockBadge extends StatelessWidget {
  const _StockBadge({
    required this.label,
    required this.fg,
    required this.bg,
  });

  final String label;
  final Color fg;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}

class _ProductActionsMenu extends StatelessWidget {
  const _ProductActionsMenu({
    required this.productId,
    required this.isActive,
    required this.canSell,
    required this.onSell,
    required this.onView,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
  });

  final String productId;
  final bool isActive;
  final bool canSell;
  final VoidCallback onSell;
  final VoidCallback onView;
  final VoidCallback onEdit;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      key: ValueKey('product_menu_$productId'),
      tooltip: 'Product actions',
      icon: const Icon(Icons.more_vert_rounded, color: AdminTokens.sub, size: 20),
      color: Colors.white,
      surfaceTintColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AdminTokens.border),
      ),
      onSelected: (action) {
        switch (action) {
          case 'sell':
            onSell();
            break;
          case 'view':
            onView();
            break;
          case 'edit':
            onEdit();
            break;
          case 'toggle':
            onToggle();
            break;
          case 'delete':
            onDelete();
            break;
        }
      },
      itemBuilder: (_) => [
        if (canSell)
          const PopupMenuItem(
            value: 'sell',
            child: Row(
              children: [
                Icon(Icons.shopping_cart_outlined, size: 18, color: AdminTokens.olive),
                SizedBox(width: 10),
                Text('Sell Product'),
              ],
            ),
          ),
        const PopupMenuItem(
          value: 'view',
          child: Row(
            children: [
              Icon(Icons.visibility_outlined, size: 18, color: AdminTokens.sub),
              SizedBox(width: 10),
              Text('View Details'),
            ],
          ),
        ),
        const PopupMenuItem(
          value: 'edit',
          child: Row(
            children: [
              Icon(Icons.edit_outlined, size: 18, color: AdminTokens.olive),
              SizedBox(width: 10),
              Text('Edit Product'),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'toggle',
          child: Row(
            children: [
              Icon(
                Icons.power_settings_new_rounded,
                size: 18,
                color: isActive ? AdminTokens.warning : AdminTokens.success,
              ),
              const SizedBox(width: 10),
              Text(isActive ? 'Deactivate' : 'Activate'),
            ],
          ),
        ),
        const PopupMenuItem(
          value: 'delete',
          child: Row(
            children: [
              Icon(Icons.delete_outline_rounded, size: 18, color: AdminTokens.error),
              SizedBox(width: 10),
              Text('Delete', style: TextStyle(color: AdminTokens.error)),
            ],
          ),
        ),
      ],
    );
  }
}

class _SaleRowCard extends StatelessWidget {
  const _SaleRowCard({required this.row});

  final Map<String, dynamic> row;

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: AdminTokens.cardDecoration(),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: AdminTokens.oliveSoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.shopping_cart_outlined,
              size: 18,
              color: AdminTokens.olive,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row['productName']?.toString() ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: AdminTokens.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  row['memberName']?.toString() ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, color: AdminTokens.sub),
                ),
                const SizedBox(height: 2),
                Text(
                  formatProductDate(row['date']),
                  style: const TextStyle(fontSize: 11.5, color: AdminTokens.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatProductAmount(row['total']),
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: AdminTokens.olive,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Qty: ${row['quantity']}',
                style: const TextStyle(fontSize: 12, color: AdminTokens.sub),
              ),
              Text(
                '@ ${formatProductAmount(row['price'])}',
                style: const TextStyle(fontSize: 11, color: AdminTokens.muted),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProductEntrance extends StatefulWidget {
  const _ProductEntrance({required this.child});

  final Widget child;

  @override
  State<_ProductEntrance> createState() => _ProductEntranceState();
}

class _ProductEntranceState extends State<_ProductEntrance> {
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _shown = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (adminReduceMotion(context)) return widget.child;
    return AnimatedOpacity(
      opacity: _shown ? 1 : 0,
      duration: adminDuration(context, 240),
      curve: Curves.easeOut,
      child: AnimatedSlide(
        offset: _shown ? Offset.zero : const Offset(0, 0.03),
        duration: adminDuration(context, 240),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}
