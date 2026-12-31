import 'package:flutter/material.dart';

import '../../common.dart';

/// Visual tokens for the mobile UU Remote prototype (independent from desktop).
class UuiMobileTheme {
  final Color bg;
  final Color panel;
  final Color text;
  final Color secondary;
  final Color muted;
  final Color line;
  final Color accent;
  final Color accentSoft;
  final Color green;
  final Color greenSoft;
  final Color amber;
  final Color amberSoft;
  final Color red;

  const UuiMobileTheme({
    required this.bg,
    required this.panel,
    required this.text,
    required this.secondary,
    required this.muted,
    required this.line,
    required this.accent,
    required this.accentSoft,
    required this.green,
    required this.greenSoft,
    required this.amber,
    required this.amberSoft,
    required this.red,
  });

  static const accentColor = Color(0xFF2B6FF7);

  static UuiMobileTheme of(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (dark) {
      return const UuiMobileTheme(
        bg: Color(0xFF15181E),
        panel: Color(0xFF1F232B),
        text: Color(0xFFEDF0F5),
        secondary: Color(0xFFAEB6C4),
        muted: Color(0xFF7C8594),
        line: Color(0xFF303640),
        accent: accentColor,
        accentSoft: Color(0xFF1E3358),
        green: Color(0xFF22B573),
        greenSoft: Color(0xFF163B2C),
        amber: Color(0xFFF59E0B),
        amberSoft: Color(0xFF3E2B14),
        red: Color(0xFFE5484D),
      );
    }
    return const UuiMobileTheme(
      bg: Color(0xFFF2F4F8),
      panel: Colors.white,
      text: Color(0xFF141923),
      secondary: Color(0xFF626B7A),
      muted: Color(0xFF98A1B0),
      line: Color(0xFFE7EBF1),
      accent: accentColor,
      accentSoft: Color(0xFFEAF1FF),
      green: Color(0xFF12A150),
      greenSoft: Color(0xFFE6F7EE),
      amber: Color(0xFFE37324),
      amberSoft: Color(0xFFFFF1E0),
      red: Color(0xFFE24B4B),
    );
  }
}

class UuiMobileCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  const UuiMobileCard({
    Key? key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.onTap,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final theme = UuiMobileTheme.of(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: theme.line),
    );
    final content = Container(padding: padding, child: child);
    // Material + InkWell (instead of a decorated Container) so the ink ripple
    // is painted on top of the card background rather than hidden under it.
    if (onTap == null) {
      return Material(color: theme.panel, shape: shape, child: content);
    }
    return Material(
      color: theme.panel,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: content),
    );
  }
}

class UuiMobileCta extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool enabled;
  final IconData? icon;

  const UuiMobileCta(
    this.label, {
    Key? key,
    this.onTap,
    this.enabled = true,
    this.icon,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final theme = UuiMobileTheme.of(context);
    final bg = enabled ? theme.accent : theme.accent.withOpacity(0.45);
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 46,
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: Colors.white),
                const SizedBox(width: 6),
              ],
              Text(label,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}

void uuiMobileToast(String message) => showToast(message);

/// Bottom action sheet matching the prototype's `.asheet`.
Future<T?> uuiMobileOptionSheet<T>(
  BuildContext context, {
  required String title,
  String? note,
  required List<UuiMobileOption<T>> options,
}) {
  final theme = UuiMobileTheme.of(context);
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: theme.panel,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(title,
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: theme.text)),
                ),
                IconButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  icon: Icon(Icons.close, size: 20, color: theme.muted),
                ),
              ],
            ),
          ),
          if (note != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Text(note,
                  style: TextStyle(fontSize: 12, color: theme.muted)),
            ),
          ...options.map(
            (opt) => InkWell(
              onTap: () => Navigator.of(ctx).pop(opt.value),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    if (opt.icon != null) ...[
                      Icon(opt.icon,
                          size: 20,
                          color: opt.danger ? theme.red : theme.secondary),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(opt.label,
                              style: TextStyle(
                                  fontSize: 14,
                                  color: opt.danger ? theme.red : theme.text)),
                          if (opt.sub != null)
                            Text(opt.sub!,
                                style: TextStyle(
                                    fontSize: 11.5, color: theme.muted)),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right, size: 18, color: theme.muted),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
        ],
      ),
    ),
  );
}

class UuiMobileOption<T> {
  final String label;
  final String? sub;
  final IconData? icon;
  final T? value;
  final bool danger;

  const UuiMobileOption(this.label,
      {this.sub, this.icon, this.value, this.danger = false});
}

Future<String?> uuiMobileInputDialog(
  BuildContext context, {
  required String title,
  required String label,
  String hint = '',
  String? okLabel,
}) {
  return showDialog<String>(
    context: context,
    builder: (ctx) => _UuiInputDialog(
      title: title,
      label: label,
      hint: hint,
      okLabel: okLabel ?? translate('OK'),
    ),
  );
}

/// Owns the [TextEditingController] for its whole lifetime: disposing it right
/// after `showDialog` completes would race with the dialog's pop animation.
class _UuiInputDialog extends StatefulWidget {
  final String title;
  final String label;
  final String hint;
  final String okLabel;

  const _UuiInputDialog({
    Key? key,
    required this.title,
    required this.label,
    required this.hint,
    required this.okLabel,
  }) : super(key: key);

  @override
  State<_UuiInputDialog> createState() => _UuiInputDialogState();
}

class _UuiInputDialogState extends State<_UuiInputDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = UuiMobileTheme.of(context);
    return AlertDialog(
      backgroundColor: theme.panel,
      title: Text(widget.title,
          style: TextStyle(
              fontSize: 16, fontWeight: FontWeight.w700, color: theme.text)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.label,
              style: TextStyle(fontSize: 12, color: theme.secondary)),
          const SizedBox(height: 8),
          TextField(
            controller: _controller,
            autofocus: true,
            decoration: InputDecoration(
              hintText: widget.hint,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: theme.line),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: theme.accent),
              ),
              isDense: true,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(translate('Cancel'))),
        TextButton(
            onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
            child: Text(widget.okLabel)),
      ],
    );
  }
}

Future<bool> uuiMobileConfirm(
  BuildContext context, {
  required String title,
  required String content,
  String? okLabel,
}) async {
  final theme = UuiMobileTheme.of(context);
  // Default parameter values must be const, so the localized fallback is
  // resolved here instead of in the signature.
  final okText = okLabel ?? translate('OK');
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: theme.panel,
      title: Text(title,
          style: TextStyle(
              fontSize: 16, fontWeight: FontWeight.w700, color: theme.text)),
      content: Text(content,
          style: TextStyle(fontSize: 13, color: theme.secondary, height: 1.6)),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(translate('Cancel'))),
        TextButton(
            onPressed: () => Navigator.of(ctx).pop(true), child: Text(okText)),
      ],
    ),
  );
  return result ?? false;
}
