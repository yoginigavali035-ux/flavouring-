import 'package:nutraite/core/brand/brand.dart';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../nutra_meal_plans/meal_plans_theme.dart';
import 'reports_calc.dart';

/// Reports palette. Greens come straight from [MealPlansTheme] so the
/// Reports header and accents match the Meal Plans module exactly.
class RC {
  RC._();

  /// Solid header colour, identical to the Meal Plans app bar.
  static const header = MealPlansTheme.forestGreen;
  static const green = MealPlansTheme.forestMid;
  static const greenDark = MealPlansTheme.forestGreen;
  static const greenSoft = MealPlansTheme.paleSage;
  static const lime = MealPlansTheme.freshGreen;
  static const blue = Color(0xFF2F80ED);
  static const blueSoft = Color(0xFFE6F0FD);
  static const orange = Color(0xFFF2793A);
  static const orangeSoft = Color(0xFFFDEDE3);
  static const teal = MealPlansTheme.teal;
  static const tealSoft = Color(BrandHex.tint9);
  static const red = Color(0xFFE53935);
  static const redSoft = Color(0xFFFDE8E7);
  static const bg = MealPlansTheme.warmOffWhite;
  static const card = MealPlansTheme.cardWhite;
  static const border = MealPlansTheme.sageBorder;
  static const text = MealPlansTheme.darkText;
  static const muted = MealPlansTheme.mutedText;

  static const chart = [
    green,
    blue,
    orange,
    teal,
    Color(0xFF8E5CD9),
    Color(0xFFE0A100),
    Color(0xFF5C6BC0),
    red,
  ];
  static Color chartAt(int i) => chart[i % chart.length];

  static List<BoxShadow> get shadow => [
    BoxShadow(
      color: MealPlansTheme.forestGreen.withValues(alpha: 0.06),
      blurRadius: 14,
      offset: const Offset(0, 4),
    ),
  ];

  static InputDecoration input(String hint, {IconData? icon, Widget? suffix}) =>
      InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: muted, fontSize: 14),
        prefixIcon: icon == null ? null : Icon(icon, color: muted, size: 21),
        suffixIcon: suffix,
        filled: true,
        fillColor: card,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: green, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: red),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: red, width: 1.5),
        ),
      );

  static ButtonStyle primaryButton({bool compact = false}) =>
      ElevatedButton.styleFrom(
        backgroundColor: greenDark,
        foregroundColor: Colors.white,
        elevation: 0,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 14 : 18,
          vertical: compact ? 10 : 14,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
      );
}

/// Load state of one report section.
class Loadable<T> {
  const Loadable._(this.data, this.error, this.loading);
  const Loadable.idle() : this._(null, null, false);
  const Loadable.loading([T? previous]) : this._(previous, null, true);
  const Loadable.ready(T value) : this._(value, null, false);
  const Loadable.failed(String message, [T? previous])
    : this._(previous, message, false);

  final T? data;
  final String? error;
  final bool loading;
  bool get hasData => data != null;
}

// ── Basic blocks ─────────────────────────────────────────────────────────────

class ReportLoading extends StatelessWidget {
  const ReportLoading({super.key, this.label = 'Loading report…'});
  final String label;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 48),
    child: Column(
      children: [
        const SizedBox(
          width: 30,
          height: 30,
          child: CircularProgressIndicator(strokeWidth: 3, color: RC.green),
        ),
        const SizedBox(height: 12),
        Text(label, style: const TextStyle(color: RC.muted, fontSize: 13)),
      ],
    ),
  );
}

class ReportError extends StatelessWidget {
  const ReportError({super.key, required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(vertical: 12),
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: RC.redSoft,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: RC.red.withValues(alpha: 0.25)),
    ),
    child: Column(
      children: [
        const Icon(Icons.cloud_off_rounded, color: RC.red, size: 32),
        const SizedBox(height: 8),
        const Text(
          "Couldn't load this report",
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: RC.text,
            fontSize: 15,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: RC.muted, fontSize: 13),
        ),
        const SizedBox(height: 12),
        ElevatedButton.icon(
          key: const ValueKey('report_retry'),
          onPressed: onRetry,
          style: RC.primaryButton(compact: true),
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('Retry'),
        ),
      ],
    ),
  );
}

class ReportEmpty extends StatelessWidget {
  const ReportEmpty({
    super.key,
    required this.message,
    this.icon = Icons.insights_rounded,
    this.action,
  });
  final String message;
  final IconData icon;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 12),
    child: Column(
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: const BoxDecoration(
            color: RC.greenSoft,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: RC.green, size: 28),
        ),
        const SizedBox(height: 10),
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: RC.muted, fontSize: 13.5),
        ),
        if (action != null) ...[const SizedBox(height: 10), action!],
      ],
    ),
  );
}

/// Icon + value + label tile used across the dashboards.
class KpiTile extends StatelessWidget {
  const KpiTile({
    super.key,
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
    this.soft,
    this.onTap,
    this.selected = false,
    this.valueColor,
    this.wrapValue = false,
    this.fullWidth = false,
  });

  /// Wrap a text value (e.g. a plan name) across multiple lines instead of
  /// shrinking or truncating it.
  final bool wrapValue;

  /// Span the full row width inside [KpiGrid] (ideal for long text like Top Plan).
  final bool fullWidth;
  final IconData icon;
  final Color color;
  final Color? soft;
  final String value;
  final String label;
  final VoidCallback? onTap;
  final bool selected;
  final Color? valueColor;

  Widget _iconBox(bool tight, {double? overrideSize}) {
    final boxSize = overrideSize ?? (tight ? 32.0 : 36.0);
    return Container(
      width: boxSize,
      height: boxSize,
      decoration: BoxDecoration(
        color: soft ?? color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, color: color, size: tight ? 18 : 20),
    );
  }

  Widget _valueText(bool tight) {
    if (wrapValue) {
      return Text(
        value,
        softWrap: true,
        style: TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 15.5,
          height: 1.25,
          color: valueColor ?? RC.text,
        ),
      );
    }
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        value,
        style: TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: tight ? 18 : 20,
          height: 1.15,
          color: valueColor ?? RC.text,
        ),
      ),
    );
  }

  Widget _labelText() => Text(
    label,
    softWrap: true,
    style: const TextStyle(
      fontSize: 12,
      height: 1.3,
      color: RC.muted,
      fontWeight: FontWeight.w600,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? color.withValues(alpha: 0.10) : RC.card,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        hoverColor: color.withValues(alpha: 0.06),
        child: Builder(
          builder: (context) {
            // Set by KpiGrid for narrow cells (LayoutBuilder can't be used
            // under the grid's IntrinsicHeight rows).
            final tight = !fullWidth && _KpiTight.of(context);
            final arrow = onTap != null
                ? Icon(
                    Icons.arrow_outward_rounded,
                    size: tight ? 15 : 16,
                    color: RC.muted.withValues(alpha: 0.8),
                  )
                : null;

            return Container(
              padding: EdgeInsets.all(tight ? 10 : 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: selected ? color : RC.border,
                  width: selected ? 1.5 : 1,
                ),
              ),
              child: fullWidth
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _iconBox(false, overrideSize: 40),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _valueText(false),
                              const SizedBox(height: 4),
                              _labelText(),
                            ],
                          ),
                        ),
                        if (arrow != null) ...[
                          const SizedBox(width: 8),
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: arrow,
                          ),
                        ],
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _iconBox(tight),
                            if (arrow != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: arrow,
                              ),
                          ],
                        ),
                        SizedBox(height: tight ? 8 : 9),
                        _valueText(tight),
                        const SizedBox(height: 3),
                        _labelText(),
                      ],
                    ),
            );
          },
        ),
      ),
    );
  }
}

class _KpiTight extends InheritedWidget {
  const _KpiTight({required this.tight, required super.child});
  final bool tight;
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_KpiTight>()?.tight ?? false;
  @override
  bool updateShouldNotify(_KpiTight old) => old.tight != tight;
}

/// Responsive grid of [KpiTile] cards (supports [KpiTile.fullWidth] rows).
class KpiGrid extends StatelessWidget {
  const KpiGrid({super.key, required this.children});
  final List<Widget> children;

  static bool _isFullWidth(Widget w) => w is KpiTile && w.fullWidth;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final regularCount = children.where((w) => !_isFullWidth(w)).length;
        final cols = c.maxWidth >= 700
            ? math.max(1, math.min(4, regularCount))
            : (c.maxWidth >= 250 ? 2 : 1);

        final rowSpecs = <List<Widget>>[];
        var buffer = <Widget>[];
        for (final child in children) {
          if (_isFullWidth(child)) {
            if (buffer.isNotEmpty) {
              rowSpecs.add(buffer);
              buffer = <Widget>[];
            }
            rowSpecs.add([child]);
          } else {
            buffer.add(child);
            if (buffer.length == cols) {
              rowSpecs.add(buffer);
              buffer = <Widget>[];
            }
          }
        }
        if (buffer.isNotEmpty) {
          rowSpecs.add(buffer);
        }

        final rows = <Widget>[];
        for (var r = 0; r < rowSpecs.length; r++) {
          final group = rowSpecs[r];
          final isSingleFull = group.length == 1 && _isFullWidth(group.first);
          final bottomPad = r + 1 < rowSpecs.length ? 10.0 : 0.0;
          if (isSingleFull || cols == 1) {
            rows.add(
              Padding(
                padding: EdgeInsets.only(bottom: bottomPad),
                child: SizedBox(width: double.infinity, child: group.first),
              ),
            );
          } else {
            final cells = <Widget>[];
            for (var j = 0; j < cols; j++) {
              if (j > 0) cells.add(const SizedBox(width: 10));
              cells.add(
                Expanded(child: j < group.length ? group[j] : const SizedBox()),
              );
            }
            rows.add(
              Padding(
                padding: EdgeInsets.only(bottom: bottomPad),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: cells,
                  ),
                ),
              ),
            );
          }
        }
        final cellWidth = (c.maxWidth - 10 * (cols - 1)) / cols;
        return _KpiTight(
          tight: cellWidth < 150,
          child: Column(children: rows),
        );
      },
    );
  }
}

/// Card shell for a graph/section; [dragHandle] makes it movable.
class ReportCard extends StatelessWidget {
  const ReportCard({
    super.key,
    required this.title,
    required this.icon,
    required this.child,
    this.iconColor = RC.green,
    this.trailing,
    this.dragHandle,
    this.padding = const EdgeInsets.fromLTRB(16, 14, 16, 16),
  });
  final String title;
  final IconData icon;
  final Color iconColor;
  final Widget child;
  final Widget? trailing;
  final Widget? dragHandle;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: RC.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: RC.border),
        boxShadow: RC.shadow,
      ),
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: iconColor, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: RC.text,
                  ),
                ),
              ),
              if (trailing != null)
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: trailing!,
                  ),
                ),
              ?dragHandle,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.trailing, this.icon});
  final String title;
  final Widget? trailing;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6, bottom: 10),
    child: Row(
      children: [
        if (icon != null) ...[
          Icon(icon, color: RC.green, size: 21),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: RC.text,
            ),
          ),
        ),
        if (trailing != null)
          Flexible(
            child: Padding(
              padding: const EdgeInsets.only(left: 8),
              child: trailing!,
            ),
          ),
      ],
    ),
  );
}

/// Horizontal single-select chips (periods, metrics, sub-tabs).
class ChoiceStrip<T> extends StatelessWidget {
  const ChoiceStrip({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.keyPrefix = 'choice',
    this.expand = false,
  });
  final List<(T, String, IconData?)> options;
  final T selected;
  final ValueChanged<T> onSelected;
  final String keyPrefix;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    Widget chip((T, String, IconData?) o) {
      final on = o.$1 == selected;
      return Semantics(
        selected: on,
        button: true,
        child: Material(
          color: on ? RC.greenDark : RC.card,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            key: ValueKey('${keyPrefix}_${o.$1}'),
            borderRadius: BorderRadius.circular(14),
            onTap: () => onSelected(o.$1),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: on ? RC.greenDark : RC.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // No extra check icon when selected: chip widths stay
                  // fixed so selecting never reflows the page.
                  if (o.$3 != null)
                    Icon(o.$3, size: 17, color: on ? Colors.white : RC.muted),
                  if (o.$3 != null) const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      o.$2,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: on ? Colors.white : RC.text,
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

    if (expand) {
      return Row(
        children: [
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: chip(options[i])),
          ],
        ],
      );
    }
    // Wrap (not a sideways scroller) so every option is always visible.
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [for (final o in options) chip(o)],
    );
  }
}

class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.size = 40});
  final String name;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: const BoxDecoration(
      color: RC.greenSoft,
      shape: BoxShape.circle,
    ),
    alignment: Alignment.center,
    child: Text(
      name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase(),
      style: TextStyle(
        color: RC.greenDark,
        fontWeight: FontWeight.w800,
        fontSize: size * 0.4,
      ),
    ),
  );
}

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.color = RC.green});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        color: color,
      ),
    ),
  );
}

Color paymentModeColor(String mode) {
  final m = mode.toLowerCase();
  if (m.contains('upi') || m.contains('online')) return RC.blue;
  if (m.contains('card')) return const Color(0xFF8E5CD9);
  if (m.contains('bank') || m.contains('neft') || m.contains('transfer')) {
    return RC.teal;
  }
  return RC.green;
}

String fmtDate(dynamic raw, {String pattern = 'd MMM yyyy'}) {
  final d = parseDate(raw);
  return d == null ? '—' : DateFormat(pattern).format(d);
}

/// Max content width on wide (tablet / desktop) screens.
const double kReportsMaxWidth = 1100;

// ── Reorderable, persisted graph cards ───────────────────────────────────────

/// One movable card. [builder] gets the drag handle to place in the header.
class ReportCardSpec {
  const ReportCardSpec(this.id, this.builder);
  final String id;
  final Widget Function(BuildContext context, Widget dragHandle) builder;
}

/// Persists card order per tab in SharedPreferences.
class ReportLayoutStore {
  static String key(String layoutKey) => 'nutra_reports_layout_v1_$layoutKey';

  static Future<List<String>?> load(String layoutKey) async {
    final p = await SharedPreferences.getInstance();
    return p.getStringList(key(layoutKey));
  }

  static Future<void> save(String layoutKey, List<String> order) async {
    final p = await SharedPreferences.getInstance();
    await p.setStringList(key(layoutKey), order);
  }

  static Future<void> clear(String layoutKey) async {
    final p = await SharedPreferences.getInstance();
    await p.remove(key(layoutKey));
  }

  /// Saved order, dropping unknown ids and appending new ones.
  static List<String> merge(List<String>? saved, List<String> defaults) {
    if (saved == null) return List.of(defaults);
    final out = [
      for (final id in saved)
        if (defaults.contains(id)) id,
    ];
    for (final id in defaults) {
      if (!out.contains(id)) out.add(id);
    }
    return out;
  }
}

/// Tab body: [header] widgets, then the movable [cards], then [footer].
/// Cards are dragged by their handle (touch or mouse); order is saved and
/// restored. Moving cards never touches report data.
class ReorderableReportBody extends StatefulWidget {
  const ReorderableReportBody({
    super.key,
    required this.layoutKey,
    required this.onRefresh,
    this.header = const [],
    this.cards = const [],
    this.footer = const [],
  });
  final String layoutKey;
  final Future<void> Function() onRefresh;
  final List<Widget> header;
  final List<ReportCardSpec> cards;
  final List<Widget> footer;

  @override
  State<ReorderableReportBody> createState() => _ReorderableReportBodyState();
}

class _ReorderableReportBodyState extends State<ReorderableReportBody> {
  /// Raw saved/custom order. Merged with the current cards at build time,
  /// because cards often arrive after the order has loaded.
  List<String>? _order;

  List<String> get _defaults => [for (final c in widget.cards) c.id];

  @override
  void initState() {
    super.initState();
    ReportLayoutStore.load(widget.layoutKey).then((saved) {
      if (mounted && saved != null && _order == null) {
        setState(() => _order = saved);
      }
    });
  }

  List<ReportCardSpec> get _ordered {
    final order = ReportLayoutStore.merge(_order, _defaults);
    final byId = {for (final c in widget.cards) c.id: c};
    return [for (final id in order) byId[id]!];
  }

  bool get _customised {
    final o = ReportLayoutStore.merge(_order, _defaults);
    for (var i = 0; i < o.length; i++) {
      if (o[i] != _defaults[i]) return true;
    }
    return false;
  }

  void _move(int from, int to) {
    final order = ReportLayoutStore.merge(_order, _defaults);
    if (from < 0 || from >= order.length) return;
    final target = to.clamp(0, order.length - 1);
    final id = order.removeAt(from);
    order.insert(target, id);
    setState(() => _order = order);
    ReportLayoutStore.save(widget.layoutKey, order);
  }

  Future<void> _reset() async {
    await ReportLayoutStore.clear(widget.layoutKey);
    if (mounted) setState(() => _order = null);
  }

  @override
  Widget build(BuildContext context) {
    final cards = _ordered;
    return LayoutBuilder(
      builder: (context, box) => _build(context, cards, box.maxWidth),
    );
  }

  Widget _build(BuildContext context, List<ReportCardSpec> cards, double w) {
    // Centered column on tablets / desktop.
    final hp = math.max(16.0, (w - kReportsMaxWidth) / 2);
    return RefreshIndicator(
      color: RC.green,
      onRefresh: widget.onRefresh,
      child: CustomScrollView(
        key: PageStorageKey('reports_scroll_${widget.layoutKey}'),
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(hp, 16, hp, 0),
            sliver: SliverList(
              delegate: SliverChildListDelegate(widget.header),
            ),
          ),
          if (cards.isNotEmpty)
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: hp),
              sliver: SliverReorderableList(
                itemCount: cards.length,
                onReorderItem: _move,
                proxyDecorator: (child, index, anim) => AnimatedBuilder(
                  animation: anim,
                  builder: (_, c) => Transform.scale(
                    scale: 1 + 0.02 * Curves.easeOut.transform(anim.value),
                    child: Material(
                      color: Colors.transparent,
                      elevation: 8 * anim.value,
                      child: c,
                    ),
                  ),
                  child: child,
                ),
                itemBuilder: (context, i) {
                  final spec = cards[i];
                  final handle = ReorderableDragStartListener(
                    index: i,
                    child: Tooltip(
                      message: 'Drag to move',
                      child: Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: Icon(
                          Icons.drag_indicator_rounded,
                          key: ValueKey('drag_${spec.id}'),
                          color: RC.muted,
                          size: 22,
                        ),
                      ),
                    ),
                  );
                  return Semantics(
                    key: ValueKey('card_${spec.id}'),
                    customSemanticsActions: {
                      if (i > 0)
                        const CustomSemanticsAction(
                          label: 'Move card up',
                        ): () =>
                            _move(i, i - 1),
                      if (i < cards.length - 1)
                        const CustomSemanticsAction(
                          label: 'Move card down',
                        ): () =>
                            _move(i, i + 1),
                    },
                    child: CallbackShortcuts(
                      bindings: {
                        const SingleActivator(
                          LogicalKeyboardKey.arrowUp,
                          alt: true,
                        ): () =>
                            _move(i, i - 1),
                        const SingleActivator(
                          LogicalKeyboardKey.arrowDown,
                          alt: true,
                        ): () =>
                            _move(i, i + 1),
                      },
                      child: spec.builder(context, handle),
                    ),
                  );
                },
              ),
            ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(hp, 0, hp, 120),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                ...widget.footer,
                if (_customised)
                  Center(
                    child: TextButton.icon(
                      key: ValueKey('reset_layout_${widget.layoutKey}'),
                      onPressed: _reset,
                      style: TextButton.styleFrom(foregroundColor: RC.muted),
                      icon: const Icon(Icons.restart_alt_rounded, size: 18),
                      label: const Text('Reset card layout'),
                    ),
                  ),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Charts ─────────────────────────────────────────────────────────────────

/// Interactive doughnut with a tappable legend.
class DonutChart extends StatelessWidget {
  const DonutChart({
    super.key,
    required this.labels,
    required this.values,
    required this.centerTitle,
    required this.centerSubtitle,
    this.selected,
    this.onSelect,
    this.legendValue,
  });
  final List<String> labels;
  final List<num> values;
  final String centerTitle;
  final String centerSubtitle;
  final int? selected;
  final ValueChanged<int?>? onSelect;
  final String Function(int i)? legendValue;

  @override
  Widget build(BuildContext context) {
    final total = values.fold<num>(0, (s, v) => s + v);
    final chart = SizedBox(
      width: 150,
      height: 150,
      child: Stack(
        alignment: Alignment.center,
        children: [
          PieChart(
            PieChartData(
              sectionsSpace: 2,
              centerSpaceRadius: 46,
              startDegreeOffset: -90,
              pieTouchData: PieTouchData(
                touchCallback: (event, res) {
                  if (event is! FlTapUpEvent) return;
                  final i = res?.touchedSection?.touchedSectionIndex;
                  onSelect?.call(
                    i == null || i < 0 || i == selected ? null : i,
                  );
                },
              ),
              sections: [
                for (var i = 0; i < values.length; i++)
                  PieChartSectionData(
                    value: values[i] <= 0 ? 0.0001 : values[i].toDouble(),
                    color: RC
                        .chartAt(i)
                        .withValues(
                          alpha: selected == null || selected == i ? 1 : 0.35,
                        ),
                    radius: selected == i ? 28 : 22,
                    showTitle: false,
                  ),
              ],
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                centerTitle,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: RC.text,
                ),
              ),
              SizedBox(
                width: 80,
                child: Text(
                  centerSubtitle,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: RC.muted,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    final legend = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < labels.length; i++)
          InkWell(
            key: ValueKey('donut_legend_$i'),
            borderRadius: BorderRadius.circular(8),
            onTap: () => onSelect?.call(i == selected ? null : i),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
              child: Row(
                children: [
                  Container(
                    width: 11,
                    height: 11,
                    decoration: BoxDecoration(
                      color: RC.chartAt(i),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      labels[i],
                      softWrap: true,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: RC.text,
                        fontWeight: selected == i
                            ? FontWeight.w800
                            : FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    legendValue?.call(i) ??
                        '${values[i]} · ${total == 0 ? 0 : (values[i] / total * 100).toStringAsFixed(0)}%',
                    style: const TextStyle(
                      fontSize: 12,
                      color: RC.muted,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth < 330) {
          return Column(children: [chart, const SizedBox(height: 12), legend]);
        }
        return Row(
          children: [
            chart,
            const SizedBox(width: 14),
            Expanded(child: legend),
          ],
        );
      },
    );
  }
}

/// Wraps a chart that may be wider than the screen: drag/scroll sideways
/// (touch, mouse drag or wheel) with a visible scrollbar and a hint.
class _PannableChart extends StatefulWidget {
  const _PannableChart({required this.width, required this.child});
  final double width;
  final Widget child;
  @override
  State<_PannableChart> createState() => _PannableChartState();
}

class _PannableChartState extends State<_PannableChart> {
  final _ctrl = ScrollController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScrollConfiguration(
          // Let mouse & trackpad drag the chart like a finger does.
          behavior: ScrollConfiguration.of(context).copyWith(
            dragDevices: {
              PointerDeviceKind.touch,
              PointerDeviceKind.mouse,
              PointerDeviceKind.trackpad,
              PointerDeviceKind.stylus,
            },
          ),
          child: Scrollbar(
            controller: _ctrl,
            thumbVisibility: true,
            child: SingleChildScrollView(
              controller: _ctrl,
              scrollDirection: Axis.horizontal,
              reverse: true, // newest data on screen first
              padding: const EdgeInsets.only(bottom: 10),
              child: SizedBox(width: widget.width, child: widget.child),
            ),
          ),
        ),
        const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.swipe_rounded, size: 14, color: RC.muted),
            SizedBox(width: 4),
            Text(
              'Drag sideways to see earlier data',
              style: TextStyle(fontSize: 11, color: RC.muted),
            ),
          ],
        ),
      ],
    );
  }
}

/// Bar chart with tap/hover tooltips, touch highlight, grow-in animation and
/// sideways dragging when there are more bars than fit.
class TrendBarChart extends StatefulWidget {
  const TrendBarChart({
    super.key,
    required this.points,
    this.color = RC.lime,
    this.highlightIndex,
    this.highlightColor = RC.greenDark,
    this.valueLabel = formatInrCompact,
    this.tooltipLabel,
    this.height = 210,
    this.showTopLabels = true,
    this.onBarTap,
  });
  final List<TrendPoint> points;
  final Color color;
  final int? highlightIndex;
  final Color highlightColor;
  final String Function(num) valueLabel;
  final String Function(TrendPoint p, int index)? tooltipLabel;
  final double height;
  final bool showTopLabels;

  /// Called when a bar is tapped (e.g. open that month / plan).
  final ValueChanged<int>? onBarTap;

  @override
  State<TrendBarChart> createState() => _TrendBarChartState();
}

class _TrendBarChartState extends State<TrendBarChart> {
  int? _touched;

  String get _signature =>
      widget.points.map((p) => '${p.label}:${p.value}').join('|');

  @override
  Widget build(BuildContext context) {
    final points = widget.points;
    final maxV = points.fold<num>(0, (m, p) => math.max(m, p.value)).toDouble();
    final top = maxV <= 0 ? 10.0 : _niceCeil(maxV * 1.18);
    final labelsOnTop = widget.showTopLabels && points.length <= 8;
    return LayoutBuilder(
      builder: (context, c) {
        final perBar = points.length <= 6 ? 0.0 : 46.0;
        final width = math.max(c.maxWidth, points.length * perBar + 44);
        final chart = SizedBox(
          height: widget.height,
          child: TweenAnimationBuilder<double>(
            key: ValueKey(_signature),
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 650),
            curve: Curves.easeOutCubic,
            builder: (context, t, _) => BarChart(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
              BarChartData(
                maxY: top,
                minY: 0,
                alignment: BarChartAlignment.spaceAround,
                gridData: FlGridData(
                  drawVerticalLine: false,
                  horizontalInterval: top / 4,
                  getDrawingHorizontalLine: (_) =>
                      const FlLine(color: RC.border, strokeWidth: 1),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: labelsOnTop,
                      reservedSize: 20,
                      getTitlesWidget: (v, _) {
                        final i = v.toInt();
                        if (i < 0 ||
                            i >= points.length ||
                            points[i].value <= 0) {
                          return const SizedBox();
                        }
                        return Text(
                          widget.valueLabel(points[i].value),
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: RC.text,
                          ),
                        );
                      },
                    ),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 40,
                      interval: top / 4,
                      getTitlesWidget: (v, _) => Text(
                        widget.valueLabel(v).replaceAll('₹', ''),
                        style: const TextStyle(fontSize: 10, color: RC.muted),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 26,
                      getTitlesWidget: (v, _) {
                        final i = v.toInt();
                        if (i < 0 || i >= points.length) {
                          return const SizedBox();
                        }
                        final strong =
                            i == widget.highlightIndex || i == _touched;
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            points[i].label,
                            style: TextStyle(
                              fontSize: 10.5,
                              color: strong ? RC.text : RC.muted,
                              fontWeight: strong
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                barTouchData: BarTouchData(
                  handleBuiltInTouches: true,
                  touchCallback: (event, res) {
                    final i = res?.spot?.touchedBarGroupIndex;
                    // Hover / press highlight (mouse + touch).
                    if (event is FlPointerExitEvent ||
                        event is FlLongPressEnd ||
                        event is FlPanEndEvent) {
                      if (_touched != null) setState(() => _touched = null);
                    } else if (i != _touched &&
                        event.isInterestedForInteractions) {
                      setState(() => _touched = i);
                    }
                    if (event is FlTapUpEvent && i != null) {
                      widget.onBarTap?.call(i);
                    }
                  },
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => RC.text,
                    tooltipRoundedRadius: 10,
                    fitInsideHorizontally: true,
                    fitInsideVertically: true,
                    getTooltipItem: (g, _, rod, _) {
                      final p = points[g.x];
                      final tapHint = widget.onBarTap == null
                          ? ''
                          : '\nTap to open';
                      return BarTooltipItem(
                        (widget.tooltipLabel?.call(p, g.x) ??
                                '${p.label}\n${formatInr(p.value)}') +
                            tapHint,
                        const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      );
                    },
                  ),
                ),
                barGroups: [
                  for (var i = 0; i < points.length; i++)
                    BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: points[i].value.toDouble() * t,
                          width:
                              (points.length > 12 ? 14 : 26) +
                              (i == _touched ? 4 : 0),
                          color: i == _touched
                              ? widget.highlightColor.withValues(alpha: 0.85)
                              : (i == widget.highlightIndex
                                    ? widget.highlightColor
                                    : widget.color),
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(6),
                          ),
                          backDrawRodData: BackgroundBarChartRodData(
                            show: i == _touched,
                            toY: top,
                            color: widget.highlightColor.withValues(
                              alpha: 0.06,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        );
        if (width <= c.maxWidth) return chart;
        return _PannableChart(width: width, child: chart);
      },
    );
  }
}

/// Line chart for one metric over time, dates on X.
class MetricLineChart extends StatelessWidget {
  const MetricLineChart({
    super.key,
    required this.points,
    required this.unit,
    this.color = RC.green,
  });
  final List<TrendPoint> points;
  final String unit;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final values = points.map((p) => p.value.toDouble()).toList();
    final lo = values.reduce(math.min);
    final hi = values.reduce(math.max);
    final pad = math.max((hi - lo) * 0.2, 1.0);
    final minY = (lo - pad).floorToDouble();
    final maxY = (hi + pad).ceilToDouble();
    return LayoutBuilder(
      builder: (context, c) {
        final width = math.max(c.maxWidth, points.length * 56.0 + 40);
        final chart = Container(
          width: width,
          height: 200,
          padding: const EdgeInsets.only(right: 18, top: 6),
          child: TweenAnimationBuilder<double>(
            key: ValueKey(values.join('|')),
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 650),
            curve: Curves.easeOutCubic,
            builder: (context, t, _) => LineChart(
              duration: const Duration(milliseconds: 250),
              LineChartData(
                minY: minY,
                maxY: maxY,
                minX: 0,
                maxX: math.max(points.length - 1, 1).toDouble(),
                gridData: FlGridData(
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (_) =>
                      const FlLine(color: RC.border, strokeWidth: 1),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 36,
                      getTitlesWidget: (v, meta) {
                        if (v == meta.max || v == meta.min) {
                          return const SizedBox();
                        }
                        return Text(
                          formatMetric(v),
                          style: const TextStyle(fontSize: 10, color: RC.muted),
                        );
                      },
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: 1,
                      reservedSize: 28,
                      getTitlesWidget: (v, _) {
                        final i = v.toInt();
                        if (v != i.toDouble() || i < 0 || i >= points.length) {
                          return const SizedBox();
                        }
                        final d = points[i].date;
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            d == null
                                ? points[i].label
                                : DateFormat('d MMM').format(d),
                            style: const TextStyle(
                              fontSize: 10,
                              color: RC.muted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  handleBuiltInTouches: true,
                  getTouchedSpotIndicator: (bar, idx) => [
                    for (final _ in idx)
                      TouchedSpotIndicatorData(
                        FlLine(
                          color: color.withValues(alpha: 0.5),
                          strokeWidth: 2,
                          dashArray: const [4, 4],
                        ),
                        FlDotData(
                          getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                            radius: 7,
                            color: color,
                            strokeWidth: 3,
                            strokeColor: Colors.white,
                          ),
                        ),
                      ),
                  ],
                  touchTooltipData: LineTouchTooltipData(
                    fitInsideHorizontally: true,
                    fitInsideVertically: true,
                    getTooltipColor: (_) => RC.text,
                    tooltipRoundedRadius: 10,
                    getTooltipItems: (spots) => [
                      for (final s in spots)
                        LineTooltipItem(
                          '${formatMetric(values[s.x.toInt()])} $unit\n${points[s.x.toInt()].label}',
                          const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: [
                      for (var i = 0; i < points.length; i++)
                        FlSpot(i.toDouble(), minY + (values[i] - minY) * t),
                    ],
                    isCurved: points.length > 2,
                    preventCurveOverShooting: true,
                    color: color,
                    barWidth: 3,
                    dotData: FlDotData(
                      getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                        radius: 4.5,
                        color: Colors.white,
                        strokeWidth: 2.5,
                        strokeColor: color,
                      ),
                    ),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          color.withValues(alpha: 0.22),
                          color.withValues(alpha: 0.02),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        if (width <= c.maxWidth) return chart;
        return _PannableChart(width: width, child: chart);
      },
    );
  }
}

double _niceCeil(double v) {
  if (v <= 0) return 10;
  final mag = math.pow(10, (math.log(v) / math.ln10).floor()).toDouble();
  final n = v / mag;
  final step = n <= 1 ? 1 : (n <= 2 ? 2 : (n <= 2.5 ? 2.5 : (n <= 5 ? 5 : 10)));
  return step * mag;
}

/// Horizontal progress bar with label & value (plan breakdowns, splits).
class LabeledBar extends StatelessWidget {
  const LabeledBar({
    super.key,
    required this.label,
    required this.value,
    required this.fraction,
    required this.color,
    this.subtitle,
    this.onTap,
  });
  final String label;
  final String value;
  final double fraction;
  final Color color;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    label,
                    softWrap: true,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: RC.text,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: RC.text,
                  ),
                ),
              ],
            ),
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Text(
                  subtitle!,
                  style: const TextStyle(fontSize: 11.5, color: RC.muted),
                ),
              ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: fraction.clamp(0.0, 1.0),
                minHeight: 8,
                color: color,
                backgroundColor: color.withValues(alpha: 0.12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Pickers ────────────────────────────────────────────────────────────────

/// Month + year grid picker; returns the first day of the chosen month.
Future<DateTime?> showMonthPickerSheet(
  BuildContext context, {
  required DateTime initial,
  required DateTime first,
  required DateTime last,
}) {
  return showModalBottomSheet<DateTime>(
    context: context,
    backgroundColor: RC.bg,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) {
      var year = initial.year;
      return StatefulBuilder(
        builder: (ctx, setSheet) {
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      IconButton(
                        key: const ValueKey('month_sheet_prev_year'),
                        onPressed: year > first.year
                            ? () => setSheet(() => year--)
                            : null,
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
                      Expanded(
                        child: Text(
                          '$year',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: RC.text,
                          ),
                        ),
                      ),
                      IconButton(
                        key: const ValueKey('month_sheet_next_year'),
                        onPressed: year < last.year
                            ? () => setSheet(() => year++)
                            : null,
                        icon: const Icon(Icons.chevron_right_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  GridView.count(
                    crossAxisCount: 4,
                    shrinkWrap: true,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 1.7,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      for (var m = 1; m <= 12; m++)
                        Builder(
                          builder: (_) {
                            final d = DateTime(year, m);
                            final enabled =
                                !d.isBefore(
                                  DateTime(first.year, first.month),
                                ) &&
                                !d.isAfter(DateTime(last.year, last.month));
                            final on =
                                d.year == initial.year &&
                                d.month == initial.month;
                            return Material(
                              color: on
                                  ? RC.greenDark
                                  : (enabled ? RC.card : RC.bg),
                              borderRadius: BorderRadius.circular(12),
                              child: InkWell(
                                key: ValueKey('month_sheet_${year}_$m'),
                                borderRadius: BorderRadius.circular(12),
                                onTap: enabled
                                    ? () => Navigator.pop(ctx, d)
                                    : null,
                                child: Container(
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: on ? RC.greenDark : RC.border,
                                    ),
                                  ),
                                  child: Text(
                                    DateFormat('MMM').format(d),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: on
                                          ? Colors.white
                                          : (enabled
                                                ? RC.text
                                                : RC.muted.withValues(
                                                    alpha: 0.5,
                                                  )),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

Future<bool> confirmDestructive(
  BuildContext context, {
  required String title,
  required String message,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: RC.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(
        title,
        style: const TextStyle(fontWeight: FontWeight.w800, color: RC.text),
      ),
      content: Text(message, style: const TextStyle(color: RC.muted)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: ElevatedButton.styleFrom(
            backgroundColor: RC.red,
            foregroundColor: Colors.white,
            elevation: 0,
          ),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return ok == true;
}

void showReportSnack(
  BuildContext context,
  String message, {
  bool error = false,
  SnackBarAction? action,
}) {
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: error ? RC.red : RC.greenDark,
      behavior: SnackBarBehavior.floating,
      action: action,
    ),
  );
}

// ── Drill-down sheets ─────────────────────────────────────────────────────────

/// A filter chip set for [ReportListSheet]: value, label, predicate.
typedef ReportListFilter<T> = (String, String, bool Function(T item));

/// Searchable, filterable list shown when a card is tapped (members on a
/// plan, active members, new signups, renewals, transactions…).
class ReportListSheet<T> extends StatefulWidget {
  const ReportListSheet({
    super.key,
    required this.title,
    required this.items,
    required this.itemBuilder,
    required this.matches,
    this.subtitle,
    this.keyPrefix = 'list_sheet',
    this.searchHint = 'Search…',
    this.emptyMessage = 'No records to show.',
    this.filters = const [],
    this.initialFilter,
    this.summary,
  });
  final String title;
  final String? subtitle;
  final List<T> items;
  final Widget Function(BuildContext context, T item) itemBuilder;
  final bool Function(T item, String query) matches;
  final String keyPrefix;
  final String searchHint;
  final String emptyMessage;
  final List<ReportListFilter<T>> filters;
  final String? initialFilter;

  /// Optional block above the search (totals, split…).
  final Widget? summary;

  @override
  State<ReportListSheet<T>> createState() => _ReportListSheetState<T>();
}

class _ReportListSheetState<T> extends State<ReportListSheet<T>> {
  String _q = '';
  late String _filter =
      widget.initialFilter ??
      (widget.filters.isEmpty ? '' : widget.filters.first.$1);
  int _visible = 30;

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final f = widget.filters.where((e) => e.$1 == _filter).toList();
    final list = widget.items.where((it) {
      if (f.isNotEmpty && !f.first.$3(it)) return false;
      return q.isEmpty || widget.matches(it, q);
    }).toList();
    final shown = list.take(_visible).toList();
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.88,
            maxWidth: 760,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 10),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: RC.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 6, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.title,
                        key: ValueKey('${widget.keyPrefix}_title'),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: RC.text,
                        ),
                      ),
                    ),
                    IconButton(
                      key: ValueKey('${widget.keyPrefix}_close'),
                      tooltip: 'Back',
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.close_rounded, color: RC.muted),
                    ),
                  ],
                ),
              ),
              if (widget.subtitle != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Text(
                    widget.subtitle!,
                    style: const TextStyle(color: RC.muted, fontSize: 13),
                  ),
                ),
              if (widget.summary != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: widget.summary!,
                ),
              if (widget.items.length > 3)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: TextField(
                    key: ValueKey('${widget.keyPrefix}_search'),
                    onChanged: (v) => setState(() {
                      _q = v;
                      _visible = 30;
                    }),
                    decoration: RC.input(
                      widget.searchHint,
                      icon: Icons.search_rounded,
                    ),
                  ),
                ),
              if (widget.filters.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: ChoiceStrip<String>(
                    keyPrefix: '${widget.keyPrefix}_status',
                    expand: widget.filters.length <= 3,
                    options: [
                      for (final f in widget.filters)
                        (
                          f.$1,
                          '${f.$2} (${widget.items.where(f.$3).length})',
                          null,
                        ),
                    ],
                    selected: _filter,
                    onSelected: (v) => setState(() {
                      _filter = v;
                      _visible = 30;
                    }),
                  ),
                ),
              const SizedBox(height: 8),
              Flexible(
                child: list.isEmpty
                    ? SingleChildScrollView(
                        child: ReportEmpty(
                          message: widget.items.isEmpty
                              ? widget.emptyMessage
                              : 'No records match these filters.',
                          icon: widget.items.isEmpty
                              ? Icons.inbox_outlined
                              : Icons.search_off_rounded,
                        ),
                      )
                    : ListView.separated(
                        key: ValueKey('${widget.keyPrefix}_list'),
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                        itemCount:
                            shown.length + (list.length > shown.length ? 1 : 0),
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (ctx, i) {
                          if (i == shown.length) {
                            return Center(
                              child: TextButton.icon(
                                key: ValueKey('${widget.keyPrefix}_more'),
                                onPressed: () => setState(() => _visible += 30),
                                icon: const Icon(Icons.expand_more_rounded),
                                label: Text(
                                  'Show more (${list.length - shown.length} remaining)',
                                ),
                              ),
                            );
                          }
                          return widget.itemBuilder(ctx, shown[i]);
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showReportListSheet<T>(
  BuildContext context,
  ReportListSheet<T> sheet,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: false,
    backgroundColor: RC.bg,
    constraints: const BoxConstraints(maxWidth: 760),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (_) => sheet,
  );
}

/// Member row used in drill-down lists. [onTap] opens the member's profile.
class ReportMemberRow extends StatelessWidget {
  const ReportMemberRow({
    super.key,
    required this.name,
    this.lines = const [],
    this.amount,
    this.amountColor = RC.text,
    this.badge,
    this.badgeColor = RC.green,
    this.onTap,
  });
  final String name;
  final List<String> lines;
  final String? amount;
  final Color amountColor;
  final String? badge;
  final Color badgeColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: RC.card,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        hoverColor: RC.greenSoft.withValues(alpha: 0.6),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: RC.border),
          ),
          child: Row(
            children: [
              Avatar(name),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: RC.text,
                        fontSize: 14,
                      ),
                    ),
                    for (final l in lines)
                      if (l.trim().isNotEmpty)
                        Text(
                          l,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: RC.muted),
                        ),
                  ],
                ),
              ),
              if (amount != null || badge != null) const SizedBox(width: 8),
              if (amount != null || badge != null)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (amount != null)
                      Text(
                        amount!,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: amountColor,
                        ),
                      ),
                    if (badge != null) ...[
                      const SizedBox(height: 3),
                      Pill(badge!, color: badgeColor),
                    ],
                  ],
                ),
              if (onTap != null)
                const Padding(
                  padding: EdgeInsets.only(left: 2),
                  child: Icon(Icons.chevron_right_rounded, color: RC.muted),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Label/value rows in a card (details sheets).
class ReportDetailRows extends StatelessWidget {
  const ReportDetailRows(this.rows, {super.key, this.highlight});
  final List<(String, String)> rows;
  final bool Function(String label)? highlight;
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: RC.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: RC.border),
      ),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                border: i == rows.length - 1
                    ? null
                    : const Border(bottom: BorderSide(color: RC.border)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      rows[i].$1,
                      style: const TextStyle(color: RC.muted, fontSize: 13),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    flex: 2,
                    child: Text(
                      rows[i].$2,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: highlight?.call(rows[i].$1) == true
                            ? RC.red
                            : RC.text,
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
}

// ── Date range dialog ─────────────────────────────────────────────────────────

/// Centered dialog with Start / End date fields and Cancel / Apply.
/// Never reflows the page behind it; returns null when cancelled.
Future<DateTimeRange?> showReportDateRangeDialog(
  BuildContext context, {
  DateTimeRange? initial,
  required DateTime first,
  required DateTime last,
}) {
  return showDialog<DateTimeRange>(
    context: context,
    builder: (_) =>
        _DateRangeDialog(initial: initial, first: first, last: last),
  );
}

class _DateRangeDialog extends StatefulWidget {
  const _DateRangeDialog({
    required this.initial,
    required this.first,
    required this.last,
  });
  final DateTimeRange? initial;
  final DateTime first;
  final DateTime last;
  @override
  State<_DateRangeDialog> createState() => _DateRangeDialogState();
}

class _DateRangeDialogState extends State<_DateRangeDialog> {
  late DateTime? _start = widget.initial?.start;
  late DateTime? _end = widget.initial?.end;
  String? _error;

  static final _fmt = DateFormat('d MMM yyyy');

  Future<void> _pick(bool start) async {
    final current = start ? _start : _end;
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? (start ? (_end ?? widget.last) : widget.last),
      firstDate: widget.first,
      lastDate: widget.last,
      initialEntryMode: DatePickerEntryMode.calendarOnly,
      helpText: start ? 'Start date' : 'End date',
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.light(
            primary: RC.greenDark,
            onPrimary: Colors.white,
          ),
          datePickerTheme: const DatePickerThemeData(
            headerBackgroundColor: RC.header,
            headerForegroundColor: Colors.white,
          ),
        ),
        child: child!,
      ),
    );
    if (picked == null) return;
    setState(() {
      if (start) {
        _start = picked;
      } else {
        _end = picked;
      }
      _error = null;
    });
  }

  void _apply() {
    if (_start == null || _end == null) {
      setState(() => _error = 'Select both a start and an end date.');
      return;
    }
    if (_end!.isBefore(_start!)) {
      setState(() => _error = 'End date must be on or after the start date.');
      return;
    }
    Navigator.pop(context, DateTimeRange(start: _start!, end: _end!));
  }

  Widget _field(String label, DateTime? value, bool start) {
    return Material(
      color: RC.card,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: ValueKey(start ? 'range_start' : 'range_end'),
        borderRadius: BorderRadius.circular(14),
        onTap: () => _pick(start),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: value == null ? RC.border : RC.green),
          ),
          child: Row(
            children: [
              const Icon(Icons.event_rounded, size: 19, color: RC.greenDark),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(fontSize: 11.5, color: RC.muted),
                    ),
                    Text(
                      value == null ? 'Select date' : _fmt.format(value),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: value == null ? RC.muted : RC.text,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.keyboard_arrow_down_rounded, color: RC.muted),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: RC.bg,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text(
        'Custom date range',
        style: TextStyle(fontWeight: FontWeight.w800, color: RC.text),
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _field('Start date', _start, true),
            const SizedBox(height: 10),
            _field('End date', _end, false),
            if (_start != null && _end != null && !_end!.isBefore(_start!))
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  '${_end!.difference(_start!).inDays + 1} days selected',
                  style: const TextStyle(color: RC.muted, fontSize: 12.5),
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  _error!,
                  key: const ValueKey('range_error'),
                  style: const TextStyle(
                    color: RC.red,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('range_cancel'),
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(foregroundColor: RC.muted),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          key: const ValueKey('range_apply'),
          onPressed: _apply,
          style: RC.primaryButton(compact: true),
          child: const Text('Apply'),
        ),
      ],
    );
  }
}

// ── Cross-tab navigation ─────────────────────────────────────────────────────

/// Provided by the Reports screen so cards can jump to another tab or open
/// a member's Patient Profile.
class ReportsNav extends InheritedWidget {
  const ReportsNav({
    super.key,
    required this.openTab,
    required this.openMemberProfile,
    required super.child,
  });
  final void Function(int tab) openTab;
  final void Function(String memberId) openMemberProfile;

  static ReportsNav? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ReportsNav>();

  @override
  bool updateShouldNotify(ReportsNav oldWidget) => false;
}

/// Member id from a `/admin/members` record.
String reportMemberId(Map m) => (m['_id'] ?? m['id'] ?? '').toString().trim();

/// Finds the `/admin/members` record matching an analytics row (which only
/// carries name/email/mobile), so rows can open the right Patient Profile.
Map<String, dynamic>? matchDirectoryMember(
  List<Map<String, dynamic>>? directory,
  Map row,
) {
  if (directory == null || directory.isEmpty) return null;
  String norm(dynamic v) {
    final s = (v ?? '').toString().trim().toLowerCase();
    return s == 'n/a' ? '' : s;
  }

  final id = norm(row['memberId'] ?? row['_id'] ?? row['id']);
  if (id.isNotEmpty) {
    for (final m in directory) {
      if (norm(reportMemberId(m)) == id) return m;
    }
  }
  final email = norm(row['email']);
  if (email.isNotEmpty) {
    for (final m in directory) {
      if (norm(m['email']) == email) return m;
    }
  }
  final phone = norm(
    row['mobile'] ?? row['phone'],
  ).replaceAll(RegExp(r'\D'), '');
  if (phone.length >= 6) {
    for (final m in directory) {
      final p = norm(
        m['phone'] ?? m['mobileNumber'],
      ).replaceAll(RegExp(r'\D'), '');
      if (p == phone) return m;
    }
  }
  // Last resort: a unique exact name (renewal rows only carry a name).
  final name = norm(row['name']);
  if (name.isNotEmpty && name != 'member') {
    final hits = [
      for (final m in directory)
        if (norm(m['name'] ?? m['fullName']) == name) m,
    ];
    if (hits.length == 1) return hits.first;
  }
  return null;
}
