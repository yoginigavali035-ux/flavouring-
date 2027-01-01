import 'package:flutter/material.dart';

import 'admin_bottom_nav.dart';
import 'admin_navigation.dart';
import 'advertisements/ad_form.dart';
import 'advertisements/ads_api.dart';
import 'advertisements/ads_logic.dart';
import 'advertisements/ads_widgets.dart';
import 'ui/admin_panels.dart';
import 'ui/admin_ui.dart';

/// Admin → Advertisement Manager. Same endpoints as before
/// (`/api/gym/advertisements`); styled with the shared admin tokens.
class AdminAdvertisementScreen extends StatefulWidget {
  const AdminAdvertisementScreen({super.key, this.api = const AdsApi()});

  final AdsApi api;

  @override
  State<AdminAdvertisementScreen> createState() =>
      _AdminAdvertisementScreenState();
}

class _AdminAdvertisementScreenState extends State<AdminAdvertisementScreen> {
  final _search = TextEditingController();
  List<Map<String, dynamic>> _ads = [];
  bool _loading = true;
  String? _error;
  String _type = 'all';
  final Set<String> _toggling = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final ads = await widget.api.fetchAds();
      if (mounted) setState(() => _ads = ads);
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = adErrorMessage(
            e,
            fallback: 'Failed to load advertisements.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openForm([Map<String, dynamic>? ad]) async {
    final msg = await showAdForm(context, api: widget.api, existing: ad);
    if (msg == null || !mounted) return;
    showAdminSnack(context, msg);
    await _load();
  }

  Future<void> _toggle(Map<String, dynamic> ad) async {
    final id = adId(ad);
    if (_toggling.contains(id)) return;
    final wasActive = adActive(ad);
    setState(() => _toggling.add(id));
    try {
      await widget.api.toggleAd(id);
      if (!mounted) return;
      showAdminSnack(
        context,
        wasActive ? 'Advertisement deactivated' : 'Advertisement activated',
      );
      await _load();
    } catch (e) {
      if (mounted) {
        showAdminSnack(
          context,
          adErrorMessage(e, fallback: 'Failed to update status'),
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _toggling.remove(id));
    }
  }

  Future<void> _delete(Map<String, dynamic> ad) async {
    final ok = await confirmAdminDelete(
      context,
      title: 'Delete advertisement?',
      name: adTitle(ad),
      message:
          'The advertisement and its media will be removed permanently. This action cannot be undone.',
      keyPrefix: 'ad_delete',
    );
    if (!ok || !mounted) return;
    try {
      await widget.api.deleteAd(adId(ad));
      if (!mounted) return;
      showAdminSnack(context, 'Advertisement deleted successfully');
      await _load();
    } catch (e) {
      if (mounted) {
        showAdminSnack(
          context,
          adErrorMessage(e, fallback: 'Failed to delete advertisement'),
          error: true,
        );
      }
    }
  }

  Future<void> _openUrl(String url) async {
    try {
      await widget.api.openUrl(url);
    } catch (e) {
      if (mounted) {
        showAdminSnack(
          context,
          adErrorMessage(e, fallback: 'Could not open the video'),
          error: true,
        );
      }
    }
  }

  void _view(Map<String, dynamic> ad) => showAdDetails(
    context,
    ad,
    onEdit: () => _openForm(ad),
    onOpenUrl: _openUrl,
  );

  List<Map<String, dynamic>> get _visible =>
      filterAds(_ads, query: _search.text, type: _type);

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 900;
    return Scaffold(
      backgroundColor: AdminTokens.background,
      drawer: const NutraAdminDrawer(currentRoute: 'Advertisement Manager'),
      bottomNavigationBar: wide ? null : const AdminBottomNav(activeIndex: -1),
      appBar: AdminHeader(
        title: 'Advertisement Manager',
        refreshKey: const ValueKey('ads_refresh'),
        refreshTooltip: 'Refresh advertisements',
        onRefresh: _load,
      ),
      body: Stack(
        children: [
          RefreshIndicator(
            color: AdminTokens.olive,
            onRefresh: _load,
            child: ListView(
              key: const ValueKey('ads_list'),
              padding: EdgeInsets.fromLTRB(
                wide ? 28 : 14,
                14,
                wide ? 28 : 14,
                96,
              ),
              children: [
                AdStatsGrid(stats: adStats(_ads)),
                const SizedBox(height: 12),
                _filters(wide),
                if (_loading && _ads.isNotEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 10),
                    child: LinearProgressIndicator(
                      color: AdminTokens.olive,
                      backgroundColor: AdminTokens.oliveSoft,
                      minHeight: 2,
                    ),
                  ),
                if (_error != null && _ads.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        color: AdminTokens.error,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                _content(width),
              ],
            ),
          ),
          if (_ads.isNotEmpty)
            Positioned(
              right: wide ? 28 : 16,
              bottom: 16,
              child: AdminPressScale(
                child: FloatingActionButton.extended(
                  key: const ValueKey('ads_fab'),
                  heroTag: 'ads-fab',
                  backgroundColor: AdminTokens.olive,
                  foregroundColor: Colors.white,
                  elevation: 3,
                  onPressed: () => _openForm(),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text(
                    'Add Advertisement',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _filters(bool wide) {
    final search = TextField(
      key: const ValueKey('ads_search'),
      controller: _search,
      onChanged: (_) => setState(() {}),
      textInputAction: TextInputAction.search,
      style: const TextStyle(fontSize: 14, color: AdminTokens.text),
      decoration: adminInput(
        hint: 'Search advertisements…',
        icon: Icons.search_rounded,
        fill: AdminTokens.background,
        suffix: _search.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                icon: const Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: AdminTokens.sub,
                ),
                onPressed: () => setState(_search.clear),
              ),
      ),
    );
    final type = AdminSelectField<String>(
      key: const ValueKey('ads_type_filter'),
      value: _type,
      dense: true,
      fill: AdminTokens.background,
      options: [
        for (final e in kAdTypeFilters.entries) AdminOption(e.key, e.value),
      ],
      onChanged: (v) => setState(() => _type = v),
    );
    final count = Text(
      'Showing ${_visible.length} of ${_ads.length}',
      key: const ValueKey('ads_count'),
      style: const TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        color: AdminTokens.sub,
      ),
    );
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: AdminTokens.cardDecoration(),
      child: wide
          ? Row(
              children: [
                Expanded(flex: 3, child: search),
                const SizedBox(width: 12),
                SizedBox(width: 200, child: type),
                const SizedBox(width: 14),
                count,
              ],
            )
          : Column(
              children: [
                search,
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: type),
                    const SizedBox(width: 12),
                    count,
                  ],
                ),
              ],
            ),
    );
  }

  Widget _content(double width) {
    if (_loading && _ads.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(48),
        child: Center(
          child: CircularProgressIndicator(color: AdminTokens.olive),
        ),
      );
    }
    if (_error != null && _ads.isEmpty) {
      return _state(
        key: 'ads_error',
        icon: Icons.cloud_off_rounded,
        title: 'Could not load advertisements',
        message: _error!,
        danger: true,
        action: FilledButton.icon(
          key: const ValueKey('ads_retry'),
          style: adminPrimaryButtonStyle(),
          onPressed: _load,
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('Retry'),
        ),
      );
    }
    if (_ads.isEmpty) {
      return _state(
        key: 'ads_empty',
        icon: Icons.campaign_outlined,
        title: 'No advertisements available',
        message:
            'Upload an image or video to promote offers, services and updates to your members.',
        action: FilledButton.icon(
          key: const ValueKey('ads_empty_add'),
          style: adminPrimaryButtonStyle(),
          onPressed: () => _openForm(),
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Add Advertisement'),
        ),
      );
    }
    final visible = _visible;
    if (visible.isEmpty) {
      return _state(
        key: 'ads_no_match',
        icon: Icons.search_off_rounded,
        title: 'No advertisements match',
        message: 'Try another search or change the type filter.',
        action: OutlinedButton(
          key: const ValueKey('ads_clear_filters'),
          style: adminSecondaryButtonStyle(foreground: AdminTokens.olive),
          onPressed: () => setState(() {
            _search.clear();
            _type = 'all';
          }),
          child: const Text('Clear filters'),
        ),
      );
    }
    final cards = [
      for (var i = 0; i < visible.length; i++)
        AdminEntrance(
          key: ValueKey('ad_entry_${adId(visible[i])}'),
          index: i,
          child: AdCard(
            ad: visible[i],
            toggling: _toggling.contains(adId(visible[i])),
            onView: () => _view(visible[i]),
            onEdit: () => _openForm(visible[i]),
            onToggle: () => _toggle(visible[i]),
            onDelete: () => _delete(visible[i]),
          ),
        ),
    ];
    final cols = width >= 1200 ? 3 : (width >= 700 ? 2 : 1);
    if (cols == 1) {
      return Column(
        children: [
          for (final c in cards)
            Padding(padding: const EdgeInsets.only(bottom: 12), child: c),
        ],
      );
    }
    return Column(
      children: [
        for (var i = 0; i < cards.length; i += cols)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = 0; j < cols; j++) ...[
                    if (j > 0) const SizedBox(width: 14),
                    Expanded(
                      child: i + j < cards.length
                          ? cards[i + j]
                          : const SizedBox(),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _state({
    required String key,
    required IconData icon,
    required String title,
    required String message,
    Widget? action,
    bool danger = false,
  }) => AdminEntrance(
    index: 0,
    child: Container(
      key: ValueKey(key),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 36),
      decoration: AdminTokens.cardDecoration(),
      child: Column(
        children: [
          AdminIconBox(
            icon,
            size: 64,
            color: danger ? AdminTokens.error : AdminTokens.olive,
            bg: danger ? AdminTokens.errorSoft : AdminTokens.oliveSoft,
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AdminTokens.text,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              color: AdminTokens.sub,
              height: 1.4,
            ),
          ),
          if (action != null) ...[const SizedBox(height: 16), action],
        ],
      ),
    ),
  );
}
