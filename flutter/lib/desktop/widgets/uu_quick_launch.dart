import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/desktop/widgets/uu_home_widgets.dart';
import 'package:flutter_hbb/models/platform_model.dart';

const _kOptionQuickLaunchApps = 'uu-quick-launch-apps';

/// "快速启动" card: one-click launch for remote apps, persisted locally.
class UuQuickLaunchCard extends StatefulWidget {
  final ValueChanged<String>? onLaunch;
  final VoidCallback? onAddWithoutDevice;

  const UuQuickLaunchCard({Key? key, this.onLaunch, this.onAddWithoutDevice})
      : super(key: key);

  @override
  State<UuQuickLaunchCard> createState() => _UuQuickLaunchCardState();
}

class _UuQuickLaunchCardState extends State<UuQuickLaunchCard> {
  List<String> _apps = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final raw = bind.getLocalFlutterOption(k: _kOptionQuickLaunchApps);
      if (raw.isNotEmpty) {
        final list = jsonDecode(raw);
        if (list is List) {
          _apps = list
              .map((e) => e.toString())
              .where((e) => e.isNotEmpty)
              .toList();
        }
      }
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _save() async {
    await bind.setLocalFlutterOption(
        k: _kOptionQuickLaunchApps, v: jsonEncode(_apps));
  }

  Future<void> _addApp() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(translate('Add quick launch app')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(translate(
                'Using this feature requires connecting to the controlled device to get apps. RustDesk only uploads and syncs information about added apps.')),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              decoration: InputDecoration(
                hintText: translate('App name'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(translate('Cancel'))),
          TextButton(
            onPressed: () {
              final name = controller.text.trim();
              Navigator.of(ctx)
                  .pop(name.isEmpty ? translate('Browser') : name);
            },
            child: Text(translate('Connect and fetch')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty) return;
    if (_apps.contains(name)) return;
    setState(() => _apps.add(name));
    await _save();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textColor = theme.textTheme.titleLarge?.color;
    return UuCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                translate('Quick launch'),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: textColor,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                translate('One-click launch for remote apps'),
                style: TextStyle(
                  fontSize: 11,
                  color: textColor?.withOpacity(0.55),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _tile(
                context,
                icon: Icons.add,
                label: translate('Add'),
                square: true,
                onTap: _addApp,
              ),
              ..._apps.map((app) => _tile(
                    context,
                    icon: Icons.apps_rounded,
                    label: app,
                    square: true,
                    onTap: () => widget.onLaunch?.call(app),
                    onRemove: () {
                      setState(() => _apps.remove(app));
                      _save();
                    },
                  )),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            translate(
                'Using this feature requires connecting to the controlled device to get apps. RustDesk only uploads and syncs information about added apps.'),
            style: TextStyle(
              fontSize: 11,
              color: textColor?.withOpacity(0.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(
    BuildContext context, {
    required IconData icon,
    required String label,
    bool square = false,
    VoidCallback? onTap,
    VoidCallback? onRemove,
  }) {
    final theme = Theme.of(context);
    final textColor = theme.textTheme.titleLarge?.color;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        width: square ? 128 : null,
        height: square ? 88 : null,
        padding: square
            ? const EdgeInsets.symmetric(horizontal: 10, vertical: 10)
            : const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: theme.dividerColor.withOpacity(0.4)),
        ),
        child: square
            ? Stack(
                alignment: Alignment.center,
                children: [
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: theme.dividerColor.withOpacity(0.25),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        alignment: Alignment.center,
                        child: Icon(icon,
                            size: 17, color: textColor?.withOpacity(0.7)),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 13,
                            color: textColor?.withOpacity(0.85)),
                      ),
                    ],
                  ),
                  if (onRemove != null)
                    Positioned(
                      top: 0,
                      right: 0,
                      child: InkWell(
                        onTap: onRemove,
                        child: Icon(Icons.close,
                            size: 14, color: textColor?.withOpacity(0.5)),
                      ),
                    ),
                ],
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 18, color: textColor?.withOpacity(0.7)),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: TextStyle(
                        fontSize: 13, color: textColor?.withOpacity(0.85)),
                  ),
                  if (onRemove != null) ...[
                    const SizedBox(width: 6),
                    InkWell(
                      onTap: onRemove,
                      child: Icon(Icons.close,
                          size: 14, color: textColor?.withOpacity(0.5)),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}
