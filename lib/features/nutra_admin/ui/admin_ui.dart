import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';

/// Nutricare Clinic admin design tokens — one palette for every admin module
/// (Reports, Activity Log, Monitoring, Payments, Classes).
class AdminTokens {
  AdminTokens._();

  /// Matches the main admin screens (Patients, Attendance, Dashboard):
  /// solid forest-green header, forest-green primary, sage surfaces.
  static const Color headerStart = Color(BrandHex.primary);
  static const Color headerEnd = Color(BrandHex.primary);
  static const List<Color> headerGradient = [headerStart, headerEnd];

  /// Active states (selected toggles, active chips).
  static const Color olive = Color(BrandHex.primary);
  static const Color oliveSoft = Color(BrandHex.tint1);
  static const Color oliveSoftText = Color(BrandHex.primary);
  static const Color tabInactive = Color(0xFFB9D0BF);

  /// Primary action colour (buttons, icons, focus) — forest green.
  static const Color teal = Color(BrandHex.primary);
  static const Color tealSoft = Color(BrandHex.tint1);

  static const Color background = Color(0xFFF7F7F2);
  static const Color card = Colors.white;
  static const Color border = Color(BrandHex.tint3);
  static const Color text = Color(BrandHex.ink);
  static const Color muted = Color(0xFF7D8C83);

  /// Slightly darker secondary text for small sizes (legibility).
  static const Color sub = Color(BrandHex.inkSubtle);

  static const Color success = Color(BrandHex.primaryMid);
  static const Color successSoft = Color(BrandHex.tint1);
  static const Color warning = Color(0xFFD97706);
  static const Color warningSoft = Color(0xFFFDF1E1);
  static const Color error = Color(0xFFB42318);
  static const Color errorSoft = Color(0xFFFDECEA);

  static const double radius = 14;
  static const double fieldRadius = 10;
  static const double buttonHeight = 44;

  static List<BoxShadow> get shadow => [
    BoxShadow(
      color: olive.withValues(alpha: 0.05),
      blurRadius: 10,
      offset: const Offset(0, 3),
    ),
  ];

  static BoxDecoration cardDecoration({double radius = AdminTokens.radius}) =>
      BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: border),
        boxShadow: shadow,
      );
}

bool adminReduceMotion(BuildContext c) => MediaQuery.disableAnimationsOf(c);

Duration adminDuration(BuildContext c, [int ms = 220]) =>
    adminReduceMotion(c) ? Duration.zero : Duration(milliseconds: ms);

/// Shared admin header: gradient, menu (opens the drawer), title, refresh and
/// optional tabs with a white underline. Use as `Scaffold.appBar`.
class AdminHeader extends StatelessWidget implements PreferredSizeWidget {
  const AdminHeader({
    super.key,
    required this.title,
    this.onRefresh,
    this.refreshKey,
    this.refreshTooltip = 'Refresh',
    this.tabs,
  });

  final String title;
  final VoidCallback? onRefresh;
  final Key? refreshKey;
  final String refreshTooltip;

  /// Usually an [adminTabBar].
  final PreferredSizeWidget? tabs;

  @override
  Size get preferredSize =>
      Size.fromHeight(kToolbarHeight + (tabs?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: AdminTokens.headerGradient,
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: kToolbarHeight,
              child: Row(
                children: [
                  Builder(
                    builder: (ctx) => IconButton(
                      tooltip: 'Menu',
                      icon: const Icon(Icons.menu_rounded, color: Colors.white),
                      onPressed: () => Scaffold.maybeOf(ctx)?.openDrawer(),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (onRefresh != null)
                    IconButton(
                      key: refreshKey,
                      tooltip: refreshTooltip,
                      icon: const Icon(Icons.refresh_rounded, color: Colors.white),
                      onPressed: onRefresh,
                    ),
                ],
              ),
            ),
            ?tabs,
          ],
        ),
      ),
    );
  }
}

/// Header tabs: white text + white underline when active, muted light green
/// otherwise.
TabBar adminTabBar({
  required TabController controller,
  required List<Widget> tabs,
  bool scrollable = false,
}) => TabBar(
  controller: controller,
  isScrollable: scrollable,
  tabAlignment: scrollable ? TabAlignment.start : null,
  padding: scrollable ? const EdgeInsets.symmetric(horizontal: 8) : null,
  labelPadding: scrollable ? const EdgeInsets.symmetric(horizontal: 12) : null,
  dividerColor: Colors.transparent,
  indicatorSize: TabBarIndicatorSize.label,
  indicator: const UnderlineTabIndicator(
    borderSide: BorderSide(color: Colors.white, width: 3),
    borderRadius: BorderRadius.all(Radius.circular(3)),
  ),
  labelColor: Colors.white,
  unselectedLabelColor: AdminTokens.tabInactive,
  labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
  unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
  overlayColor: WidgetStateProperty.all(Colors.white10),
  tabs: tabs,
);

/// Standard input decoration (white/off-white fill, pale-green border, teal
/// focus).
InputDecoration adminInput({
  String? hint,
  IconData? icon,
  String? error,
  Widget? suffix,
  Color fill = Colors.white,
}) {
  OutlineInputBorder b(Color c, [double w = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(AdminTokens.fieldRadius),
    borderSide: BorderSide(color: c, width: w),
  );
  return InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: AdminTokens.muted, fontSize: 13.5),
    errorText: error,
    prefixIcon: icon == null ? null : Icon(icon, color: AdminTokens.teal, size: 20),
    suffixIcon: suffix,
    isDense: true,
    filled: true,
    fillColor: fill,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
    border: b(AdminTokens.border),
    enabledBorder: b(AdminTokens.border),
    disabledBorder: b(AdminTokens.border),
    focusedBorder: b(AdminTokens.teal, 1.5),
    errorBorder: b(AdminTokens.error),
    focusedErrorBorder: b(AdminTokens.error, 1.5),
  );
}

/// One option of an [AdminSelectField].
class AdminOption<T> {
  const AdminOption(this.value, this.label, {this.icon});
  final T value;
  final String label;
  final IconData? icon;
}

/// Themed dropdown: looks like an [adminInput] field and opens a white menu
/// with a pale-green border, a soft selected row and a teal check.
class AdminSelectField<T> extends StatelessWidget {
  const AdminSelectField({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.hint = 'Select',
    this.icon,
    this.error,
    this.fill = Colors.white,
    this.dense = false,
  });

  final T? value;
  final List<AdminOption<T>> options;
  final ValueChanged<T>? onChanged;
  final String hint;
  final IconData? icon;
  final String? error;
  final Color fill;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final selected = options.where((o) => o.value == value).firstOrNull;
    final enabled = onChanged != null && options.isNotEmpty;
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth.isFinite ? box.maxWidth : 240.0;
        return PopupMenuButton<T>(
          enabled: enabled,
          tooltip: '',
          position: PopupMenuPosition.under,
          offset: const Offset(0, 4),
          color: Colors.white,
          surfaceTintColor: Colors.white,
          elevation: 3,
          shadowColor: AdminTokens.olive.withValues(alpha: 0.18),
          constraints: BoxConstraints(minWidth: width, maxWidth: width < 180 ? 220 : width),
          popUpAnimationStyle: adminReduceMotion(context)
              ? AnimationStyle.noAnimation
              : null,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: AdminTokens.border),
          ),
          initialValue: value,
          onSelected: (v) => onChanged?.call(v),
          itemBuilder: (_) => [
            for (final o in options)
              PopupMenuItem<T>(
                value: o.value,
                height: 44,
                padding: EdgeInsets.zero,
                child: _OptionRow(option: o, selected: o.value == value),
              ),
          ],
          child: InputDecorator(
            isEmpty: selected == null,
            decoration: adminInput(
              hint: hint,
              icon: icon,
              error: error,
              fill: fill,
              suffix: Icon(
                Icons.keyboard_arrow_down_rounded,
                color: enabled ? AdminTokens.sub : AdminTokens.muted,
              ),
            ).copyWith(
              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: dense ? 10 : 13),
            ),
            child: Text(
              selected?.label ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: dense ? 13 : 14,
                fontWeight: FontWeight.w600,
                color: AdminTokens.text,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({required this.option, required this.selected});
  final AdminOption option;
  final bool selected;

  @override
  Widget build(BuildContext context) => Container(
    height: 44,
    margin: const EdgeInsets.symmetric(horizontal: 6),
    padding: const EdgeInsets.symmetric(horizontal: 10),
    decoration: BoxDecoration(
      color: selected ? AdminTokens.tealSoft : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      children: [
        if (option.icon != null) ...[
          Icon(option.icon, size: 18, color: selected ? AdminTokens.teal : AdminTokens.sub),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Text(
            option.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: AdminTokens.text,
            ),
          ),
        ),
        if (selected) const Icon(Icons.check_rounded, size: 18, color: AdminTokens.teal),
      ],
    ),
  );
}

/// Field label with an optional red asterisk.
class AdminFieldLabel extends StatelessWidget {
  const AdminFieldLabel(this.text, {super.key, this.required = false});
  final String text;
  final bool required;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text.rich(
      TextSpan(
        text: text,
        children: [
          if (required) const TextSpan(text: ' *', style: TextStyle(color: AdminTokens.error)),
        ],
      ),
      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AdminTokens.text),
    ),
  );
}

/// Primary (teal) and secondary (white + pale-green border) button styles.
ButtonStyle adminPrimaryButtonStyle() => FilledButton.styleFrom(
  backgroundColor: AdminTokens.teal,
  foregroundColor: Colors.white,
  disabledBackgroundColor: AdminTokens.teal.withValues(alpha: 0.4),
  disabledForegroundColor: Colors.white,
  minimumSize: const Size(0, AdminTokens.buttonHeight),
  padding: const EdgeInsets.symmetric(horizontal: 18),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AdminTokens.fieldRadius)),
  textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
);

ButtonStyle adminSecondaryButtonStyle({Color foreground = AdminTokens.text}) => OutlinedButton.styleFrom(
  foregroundColor: foreground,
  backgroundColor: Colors.white,
  side: const BorderSide(color: AdminTokens.border),
  minimumSize: const Size(0, AdminTokens.buttonHeight),
  padding: const EdgeInsets.symmetric(horizontal: 14),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AdminTokens.fieldRadius)),
  textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
);

/// [AnimatedSize] that respects reduced motion (no animation at all then;
/// a zero-duration AnimatedSize is unstable).
class AdminAnimatedSize extends StatelessWidget {
  const AdminAnimatedSize({super.key, required this.child, this.ms = 220});
  final Widget child;
  final int ms;

  @override
  Widget build(BuildContext context) {
    if (adminReduceMotion(context)) return child;
    return AnimatedSize(
      duration: Duration(milliseconds: ms),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: child,
    );
  }
}
