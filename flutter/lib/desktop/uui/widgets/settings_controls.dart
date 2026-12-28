import 'package:dropdown_button2/dropdown_button2.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/desktop/uui/theme.dart';

import '../../../common.dart';

/// Full-width select built on the popular `dropdown_button2` package.
/// Used for desktop settings so dropdowns render as full-width vertical menu
/// panels and never clip inside cards.
class UuiSelect extends StatelessWidget {
  final List<String> keys;
  final List<String> values;
  final String initialKey;
  final ValueChanged<String>? onChanged;
  final bool enabled;
  final String? hint;

  const UuiSelect({
    Key? key,
    required this.keys,
    required this.values,
    required this.initialKey,
    required this.onChanged,
    this.enabled = true,
    this.hint,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final theme = UuiTheme.of(context);
    var index = keys.indexOf(initialKey);
    if (index < 0 || index >= values.length) index = 0;
    final current = values.isEmpty ? null : values[index];
    final usable = enabled && onChanged != null && values.isNotEmpty;
    final items = values
        .map<DropdownMenuItem<String>>(
          (v) => DropdownMenuItem<String>(
            value: v,
            child: Text(
              v,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                color: usable ? theme.text : theme.muted,
              ),
            ),
          ),
        )
        .toList();
    return DropdownButton2<String>(
      isExpanded: true,
      value: current,
      hint: hint == null
          ? null
          : Text(hint!, style: TextStyle(fontSize: 13.5, color: theme.muted)),
      items: items,
      onChanged: usable
          ? (value) {
              if (value == null || value == current) return;
              final newKey = keys[values.indexOf(value)];
              onChanged!(newKey);
            }
          : null,
      buttonStyleData: ButtonStyleData(
        height: 42,
        padding: const EdgeInsets.only(left: 14, right: 10),
        elevation: 0,
        decoration: BoxDecoration(
          color: theme.panelBg,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: usable ? theme.borderStrong : theme.border),
        ),
      ),
      iconStyleData: IconStyleData(
        iconSize: 20,
        iconEnabledColor: theme.muted,
        iconDisabledColor: theme.muted,
        icon: const Icon(Icons.keyboard_arrow_down_rounded),
      ),
      dropdownStyleData: DropdownStyleData(
        maxHeight: 320,
        elevation: 12,
        offset: const Offset(0, 6),
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: theme.panelBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: theme.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(
                  Theme.of(context).brightness == Brightness.dark
                      ? 0.5
                      : 0.14),
              blurRadius: 28,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        scrollbarTheme: ScrollbarThemeData(
          thumbVisibility: const MaterialStatePropertyAll(true),
          thickness: const MaterialStatePropertyAll(6),
          radius: const Radius.circular(3),
          thumbColor: MaterialStatePropertyAll(theme.borderStrong),
        ),
      ),
      menuItemStyleData: MenuItemStyleData(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        overlayColor: MaterialStateProperty.all(theme.hover),
      ),
    );
  }
}

/// Full-width toggle control: a tappable state tile wrapping Flutter's
/// Material [Switch]. Kept vertical below its field title/description.
class UuiToggleTile extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? onLabel;
  final String? offLabel;

  const UuiToggleTile({
    Key? key,
    required this.value,
    required this.onChanged,
    this.onLabel,
    this.offLabel,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final theme = UuiTheme.of(context);
    final enabled = onChanged != null;
    final stateText =
        value ? (onLabel ?? translate('On')) : (offLabel ?? translate('Off'));
    final stateColor = !enabled
        ? theme.muted
        : value
            ? theme.accent
            : theme.secondary;
    return Material(
      color: value ? theme.accentSoft : theme.canvas,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: enabled ? () => onChanged!(!value) : null,
        child: Container(
          height: 46,
          padding: const EdgeInsets.only(left: 15, right: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color:
                  value ? theme.accent.withOpacity(0.32) : theme.border,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  stateText,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: stateColor,
                  ),
                ),
              ),
              Transform.scale(
                scale: 0.82,
                child: Switch(
                  value: value,
                  onChanged: onChanged,
                  activeColor: Colors.white,
                  activeTrackColor: theme.accent,
                  inactiveThumbColor: Colors.white,
                  inactiveTrackColor: theme.switchOff,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Vertical field block: title (optional) -> description (optional) -> control.
/// Adds consistent vertical padding and a subtle bottom divider so every
/// setting stacks top-to-bottom inside a card.
class UuiField extends StatelessWidget {
  final String? title;
  final String? description;
  final Widget? trailing;
  final Widget child;
  final bool divider;
  final EdgeInsetsGeometry padding;

  const UuiField({
    Key? key,
    this.title,
    this.description,
    this.trailing,
    required this.child,
    this.divider = true,
    this.padding = const EdgeInsets.symmetric(vertical: 14),
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final theme = UuiTheme.of(context);
    final hasHeader = (title != null && title!.isNotEmpty) ||
        (description != null && description!.isNotEmpty);
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: divider
          ? BoxDecoration(
              border: Border(bottom: BorderSide(color: theme.border)),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasHeader) ...[
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 2,
              children: [
                if (title != null && title!.isNotEmpty)
                  Text(
                    translate(title!),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: theme.text,
                      height: 1.4,
                    ),
                  ),
                if (trailing != null) trailing!,
              ],
            ),
            if (description != null && description!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  translate(description!),
                  style: TextStyle(
                    fontSize: 12.5,
                    color: theme.muted,
                    height: 1.55,
                  ),
                ),
              ),
            const SizedBox(height: 11),
          ],
          child,
        ],
      ),
    );
  }
}

/// Convenience: title + description + full-width toggle tile.
class UuiToggleField extends StatelessWidget {
  final String title;
  final String? description;
  final Widget? trailing;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool divider;

  const UuiToggleField({
    Key? key,
    required this.title,
    this.description,
    this.trailing,
    required this.value,
    required this.onChanged,
    this.divider = true,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return UuiField(
      title: title,
      description: description,
      trailing: trailing,
      divider: divider,
      child: UuiToggleTile(
        value: value,
        onChanged: onChanged,
      ),
    );
  }
}

/// Full-width action tile (vertical select-like button) for navigation rows
/// such as "ID/Relay Server", "Socks5 Proxy" or "Trusted devices".
class UuiActionTile extends StatelessWidget {
  final String? label;
  final String? valueText;
  final VoidCallback? onTap;
  final IconData? leading;
  final IconData trailingIcon;
  final bool enabled;

  const UuiActionTile({
    Key? key,
    this.label,
    this.valueText,
    this.onTap,
    this.leading,
    this.trailingIcon = Icons.chevron_right_rounded,
    this.enabled = true,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final theme = UuiTheme.of(context);
    return Material(
      color: theme.panelBg,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: enabled ? onTap : null,
        child: Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border:
                Border.all(color: enabled ? theme.borderStrong : theme.border),
          ),
          child: Row(
            children: [
              if (leading != null) ...[
                Icon(leading,
                    size: 17, color: enabled ? theme.accent : theme.muted),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Text(
                  label ?? valueText ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: enabled ? theme.text : theme.muted,
                  ),
                ),
              ),
              if (label != null && valueText != null) ...[
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    valueText!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: theme.muted),
                  ),
                ),
              ],
              const SizedBox(width: 4),
              Icon(trailingIcon, size: 18, color: theme.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Read-only value box used for info rows (version, ID, fingerprint, etc.).
class UuiValueBox extends StatelessWidget {
  final String text;
  final bool mono;
  final Widget? trailing;

  const UuiValueBox({
    Key? key,
    required this.text,
    this.mono = false,
    this.trailing,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final theme = UuiTheme.of(context);
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 42),
      padding: EdgeInsets.fromLTRB(14, 9, trailing == null ? 14 : 6, 9),
      decoration: BoxDecoration(
        color: theme.canvas,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: theme.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: SelectableText(
              text,
              style: TextStyle(
                fontSize: mono ? 13 : 13.5,
                fontWeight: FontWeight.w500,
                color: theme.text,
                height: 1.4,
                fontFamily: mono ? 'monospace' : null,
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Full-width primary/secondary button style for settings actions.
ButtonStyle uuiBlockButtonStyle(BuildContext context, {bool danger = false}) {
  final theme = UuiTheme.of(context);
  return ElevatedButton.styleFrom(
    minimumSize: const Size.fromHeight(42),
    elevation: 0,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
    backgroundColor: danger ? theme.red.withOpacity(0.10) : theme.canvas,
    foregroundColor: danger ? theme.red : theme.text,
    disabledBackgroundColor: theme.canvas,
    disabledForegroundColor: theme.muted,
    side: BorderSide(color: theme.borderStrong),
    textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
  );
}

/// Vertical stack of settings cards with 12px spacing, skipping hidden
/// placeholders (Offstage / zero-size SizedBox) so no holes are left behind.
class UuiSettingsColumn extends StatelessWidget {
  final List<Widget> children;

  const UuiSettingsColumn({Key? key, required this.children}) : super(key: key);

  static bool _isHidden(Widget child) {
    if (child is Offstage) return child.offstage;
    if (child is SizedBox) {
      final width = child.width ?? 1;
      final height = child.height ?? 1;
      return width == 0 || height == 0;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final items = children.where((child) => !_isHidden(child)).toList();
    if (items.isEmpty) return const SizedBox.shrink();
    final result = <Widget>[];
    for (var i = 0; i < items.length; i++) {
      if (i > 0) result.add(const SizedBox(height: 12));
      result.add(items[i]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: result,
    );
  }
}

/// Centered scrollable single-column container used by every desktop
/// settings category.
class UuiSettingsScroll extends StatelessWidget {
  final List<Widget> children;

  const UuiSettingsScroll({Key? key, required this.children}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 32),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: UuiSettingsColumn(children: children),
        ),
      ),
    );
  }
}

/// Card wrapper for a settings group: vertical header + stacked field blocks.
class UuiSettingsCard extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const UuiSettingsCard({
    Key? key,
    required this.title,
    required this.children,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final palette = UuiTheme.of(context);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: palette.panelBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 2),
              child: Text(
                translate(title),
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  height: 1.35,
                  color: palette.text,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: children,
            ),
          ),
        ],
      ),
    );
  }
}
