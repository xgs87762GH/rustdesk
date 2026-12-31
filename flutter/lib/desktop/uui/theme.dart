import 'package:flutter/material.dart';

import '../../common.dart';

/// Visual tokens for the desktop UI, aligned with UU Remote prototype.
/// Desktop-only: never imports or shares mobile navigation patterns.
class UuiTheme {
  final Color sidebarBg;
  final Color panelBg;
  final Color titleBarBg;
  final Color border;
  final Color borderStrong;
  final Color canvas;
  final Color text;
  final Color secondary;
  final Color muted;
  final Color hover;
  final Color selected;
  final Color accent;
  final Color accentSoft;
  final Color accentHover;
  final Color green;
  final Color greenSoft;
  final Color orange;
  final Color red;
  final Color switchOff;

  const UuiTheme({
    required this.sidebarBg,
    required this.panelBg,
    required this.titleBarBg,
    required this.border,
    required this.borderStrong,
    required this.canvas,
    required this.text,
    required this.secondary,
    required this.muted,
    required this.hover,
    required this.selected,
    required this.accent,
    required this.accentSoft,
    required this.accentHover,
    required this.green,
    required this.greenSoft,
    required this.orange,
    required this.red,
    required this.switchOff,
  });

  static const accentColor = Color(0xFF2B6FF7);

  static UuiTheme of(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (dark) {
      return const UuiTheme(
        sidebarBg: Color(0xFF1B1D22),
        panelBg: Color(0xFF23262C),
        titleBarBg: Color(0xFF1E2126),
        border: Color(0xFF32363E),
        borderStrong: Color(0xFF3D424C),
        canvas: Color(0xFF1B1E24),
        text: Color(0xFFE8EAED),
        secondary: Color(0xFFB2B8C2),
        muted: Color(0xFF8A9099),
        hover: Color(0x14FFFFFF),
        selected: Color(0x1FFFFFFF),
        accent: accentColor,
        accentSoft: Color(0xFF1E3358),
        accentHover: Color(0xFF1B5FE6),
        green: Color(0xFF22B573),
        greenSoft: Color(0xFF163B2C),
        orange: Color(0xFFF59E0B),
        red: Color(0xFFE5484D),
        switchOff: Color(0xFF4A4F58),
      );
    }
    return const UuiTheme(
      sidebarBg: Color(0xFFF6F7F9),
      panelBg: Colors.white,
      titleBarBg: Color(0xFFF7F8FA),
      border: Color(0xFFE8EAEE),
      borderStrong: Color(0xFFD8DDE5),
      canvas: Color(0xFFF7F8FA),
      text: Color(0xFF1A1D23),
      secondary: Color(0xFF5F6672),
      muted: Color(0xFF8A9099),
      hover: Color(0xFFEFF1F5),
      selected: Color(0xFFE7EAEF),
      accent: accentColor,
      accentSoft: Color(0xFFEAF1FF),
      accentHover: Color(0xFF1B5FE6),
      green: Color(0xFF22B573),
      greenSoft: Color(0xFFE8F8F0),
      orange: Color(0xFFF59E0B),
      red: Color(0xFFE5484D),
      switchOff: Color(0xFFD9DCE2),
    );
  }
}

/// Shared input decoration for all desktop UUI input fields.
/// Produces a consistent ~42px tall field with 11px radius and focus ring.
InputDecoration uuiInputDecoration(
  BuildContext context, {
  String? hintText,
  String? errorText,
  bool enabled = true,
}) {
  final theme = UuiTheme.of(context);
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(11),
    borderSide: BorderSide(color: theme.borderStrong),
  );
  return InputDecoration(
    hintText: hintText,
    errorText: errorText,
    enabled: enabled,
    filled: true,
    fillColor: enabled ? theme.panelBg : theme.canvas,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
    border: border,
    enabledBorder: border,
    disabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(11),
      borderSide: BorderSide(color: theme.border),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(11),
      borderSide: BorderSide(color: theme.accent, width: 1.4),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(11),
      borderSide: BorderSide(color: theme.red),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(11),
      borderSide: BorderSide(color: theme.red, width: 1.4),
    ),
    hintStyle: TextStyle(fontSize: 13.5, color: theme.muted),
  );
}

/// Shared text style for desktop UUI input fields.
TextStyle uuiInputTextStyle(BuildContext context) {
  final theme = UuiTheme.of(context);
  return TextStyle(fontSize: 13.5, color: theme.text, height: 1.2);
}

/// Shared primitive widgets for desktop UU-styled surfaces.
class UuiCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final BorderRadius? borderRadius;

  const UuiCard({
    Key? key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.color,
    this.borderRadius,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final theme = UuiTheme.of(context);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? theme.panelBg,
        borderRadius: borderRadius ?? BorderRadius.circular(12),
        border: Border.all(color: theme.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );
  }
}

class UuiButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool primary;
  final bool danger;
  final bool small;
  final IconData? icon;

  const UuiButton(
    this.label, {
    Key? key,
    this.onPressed,
    this.primary = false,
    this.danger = false,
    this.small = false,
    this.icon,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final theme = UuiTheme.of(context);
    final disabled = onPressed == null;
    final bg = disabled
        ? theme.hover
        : primary
            ? theme.accent
            : danger
                ? theme.red.withOpacity(0.12)
                : theme.panelBg;
    final fg = disabled
        ? theme.muted
        : primary
            ? Colors.white
            : danger
                ? theme.red
                : theme.secondary;
    final radius = BorderRadius.circular(small ? 8 : 10);
    return Material(
      color: bg,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: onPressed,
        child: Container(
          height: small ? 30 : 40,
          padding: EdgeInsets.symmetric(horizontal: small ? 12 : 16),
          decoration: BoxDecoration(
            borderRadius: radius,
            border: primary
                ? null
                : Border.all(
                    color: danger ? Colors.transparent : theme.border,
                  ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: small ? 15 : 17, color: fg),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: small ? 12 : 13,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class UuiPill extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool active;

  const UuiPill(this.label, {Key? key, this.onTap, this.active = false})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    final theme = UuiTheme.of(context);
    final radius = BorderRadius.circular(9);
    // Material + InkWell (instead of an opaque Container inside InkWell) so the
    // ripple/hover highlight stays visible on top of the pill background.
    return Material(
      color: active ? theme.accentSoft : theme.panelBg,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: active ? theme.accent : theme.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: active ? FontWeight.w600 : FontWeight.w400,
              color: active ? theme.accent : theme.secondary,
            ),
          ),
        ),
      ),
    );
  }
}

/// A compact status dot + text chip.
class UuiStatusTag extends StatelessWidget {
  final String label;
  final bool online;

  const UuiStatusTag(this.label, {Key? key, this.online = true})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    final theme = UuiTheme.of(context);
    final color = online ? theme.green : theme.muted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: online ? theme.greenSoft : theme.hover,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(label, style: TextStyle(fontSize: 10.5, color: color)),
        ],
      ),
    );
  }
}

/// Shows a lightweight bottom toast using bot_toast.
void uuiToast(String message) {
  showToast(message);
}

/// Simple popover menu anchored to a tap position, matching the prototype's `.pop`.
Future<T?> showUuiPopup<T>(
  BuildContext context,
  Offset anchor,
  List<UuiMenuItem> items,
) {
  return _showUuiMenu<T>(
    context,
    RelativeRect.fromLTRB(anchor.dx, anchor.dy, anchor.dx, anchor.dy),
    items,
  );
}

/// Popover anchored below the widget behind [anchorContext], so the menu
/// follows the trigger button on window resize / scroll instead of relying on
/// hard-coded offsets.
Future<T?> showUuiPopupAt<T>(
  BuildContext anchorContext,
  List<UuiMenuItem> items,
) {
  final box = anchorContext.findRenderObject() as RenderBox?;
  final overlay =
      Overlay.maybeOf(anchorContext)?.context.findRenderObject() as RenderBox?;
  if (box == null || overlay == null || !box.hasSize) {
    return Future<T?>.value(null);
  }
  final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
  final bottomRight =
      box.localToGlobal(box.size.bottomRight(Offset.zero), ancestor: overlay);
  final position =
      RelativeRect.fromLTRB(topLeft.dx, bottomRight.dy, 0, 0);
  return _showUuiMenu<T>(anchorContext, position, items);
}

Future<T?> _showUuiMenu<T>(
  BuildContext context,
  RelativeRect position,
  List<UuiMenuItem> items,
) {
  return showMenu<T>(
    context: context,
    position: position,
    color: UuiTheme.of(context).panelBg,
    elevation: 8,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
      side: BorderSide(color: UuiTheme.of(context).border),
    ),
    items: items
        .map(
          (item) => item.separator
              ? PopupMenuItem<T>(
                  enabled: false, child: const SizedBox(height: 1))
              : PopupMenuItem<T>(
                  value: item.value,
                  height: 34,
                  child: Row(
                    children: [
                      if (item.icon != null) ...[
                        Icon(item.icon,
                            size: 15,
                            color: item.danger
                                ? UuiTheme.of(context).red
                                : UuiTheme.of(context).accent),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Text(
                          item.label,
                          style: TextStyle(
                            fontSize: 12,
                            color: item.danger
                                ? UuiTheme.of(context).red
                                : UuiTheme.of(context).text,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
        )
        .toList(),
  );
}

class UuiMenuItem<T> {
  final String label;
  final IconData? icon;
  final T? value;
  final bool danger;
  final bool separator;

  const UuiMenuItem(this.label,
      {this.icon, this.value, this.danger = false, this.separator = false});

  const UuiMenuItem.sep()
      : label = '',
        icon = null,
        value = null,
        danger = false,
        separator = true;
}

/// Confirmation dialog matching the prototype's `.modal`.
Future<bool> showUuiConfirm(
  BuildContext context, {
  required String title,
  required String content,
  String? okLabel,
  String? cancelLabel,
}) async {
  final theme = UuiTheme.of(context);
  // Default parameter values must be const, so the localized fallbacks are
  // resolved here instead of in the signature.
  final okText = okLabel ?? translate('OK');
  final cancelText = cancelLabel ?? translate('Cancel');
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: theme.panelBg,
      title: Text(title,
          style: TextStyle(
              fontSize: 16, fontWeight: FontWeight.w700, color: theme.text)),
      content: Text(content,
          style:
              TextStyle(fontSize: 12.5, color: theme.secondary, height: 1.6)),
      actions: [
        UuiButton(cancelText, onPressed: () => Navigator.of(ctx).pop(false)),
        const SizedBox(width: 8),
        UuiButton(okText,
            primary: true, onPressed: () => Navigator.of(ctx).pop(true)),
      ],
    ),
  );
  return result ?? false;
}
