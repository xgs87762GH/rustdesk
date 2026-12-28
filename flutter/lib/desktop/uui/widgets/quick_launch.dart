import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/desktop/uui/theme.dart';
import 'package:flutter_hbb/models/platform_model.dart';

import '../../../common.dart';

const _kQuickLaunchAppsOption = 'uu-quick-launch-apps';

/// "快速启动" card: one-click launch of remote apps, persisted locally.
/// Adding an app requires connecting to the controlled device to fetch its
/// installed app list; only information about added apps is synced.
class UuiQuickLaunchCard extends StatefulWidget {
  final ValueChanged<String>? onLaunch;

  const UuiQuickLaunchCard({Key? key, this.onLaunch}) : super(key: key);

  @override
  State<UuiQuickLaunchCard> createState() => _UuiQuickLaunchCardState();
}

class _UuiQuickLaunchCardState extends State<UuiQuickLaunchCard> {
  List<String> _apps = [];
  bool _dontShowHint = false;

  static const _sampleApps = [
    '微信',
    '企业微信',
    'Visual Studio Code',
    'Chrome',
    'Excel',
    '钉钉',
    'Photoshop',
    'Windows 终端',
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final raw = bind.getLocalFlutterOption(k: _kQuickLaunchAppsOption);
      if (raw.isNotEmpty) {
        final list = jsonDecode(raw);
        if (list is List) {
          _apps =
              list.map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
        }
      }
      _dontShowHint =
          bind.getLocalFlutterOption(k: 'uu-quick-launch-hint') == 'N';
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _save() async {
    await bind.setLocalFlutterOption(
        k: _kQuickLaunchAppsOption, v: jsonEncode(_apps));
  }

  Future<void> _askAdd() async {
    if (!_dontShowHint) {
      final hint = await showUuiConfirm(
        context,
        title: translate('Add quick launch app'),
        content: translate(
            'Using this feature requires connecting to the controlled device to get apps. RustDesk only uploads and syncs information about added apps.'),
        okLabel: translate('OK'),
        cancelLabel: translate('Cancel'),
      );
      if (hint != true) return;
      _dontShowHint = true;
      await bind.setLocalFlutterOption(k: 'uu-quick-launch-hint', v: 'N');
    }
    final available = _sampleApps.where((a) => !_apps.contains(a)).toList();
    if (available.isEmpty) {
      uuiToast(translate('No more apps available'));
      return;
    }
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final theme = UuiTheme.of(ctx);
        return AlertDialog(
          backgroundColor: theme.panelBg,
          title: Text(translate('Select app'),
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: theme.text)),
          content: SizedBox(
            width: 360,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: available
                  .map((app) => InkWell(
                        onTap: () => Navigator.of(ctx).pop(app),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 9),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: theme.border),
                          ),
                          child: Text(app,
                              style:
                                  TextStyle(fontSize: 12.5, color: theme.text)),
                        ),
                      ))
                  .toList(),
            ),
          ),
          actions: [
            UuiButton(translate('Close'),
                onPressed: () => Navigator.of(ctx).pop()),
          ],
        );
      },
    );
    if (picked == null || picked.isEmpty) return;
    setState(() => _apps.add(picked));
    await _save();
    uuiToast('${translate('Added')}「$picked」');
  }

  @override
  Widget build(BuildContext context) {
    final theme = UuiTheme.of(context);
    return UuiCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(translate('Quick launch'),
                  style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: theme.text)),
              const SizedBox(width: 8),
              Text(translate('One-click launch for remote apps'),
                  style: TextStyle(fontSize: 11, color: theme.muted)),
            ],
          ),
          const SizedBox(height: 10),
          LayoutBuilder(builder: (context, constraints) {
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _tile(theme,
                    icon: Icons.add, label: translate('Add'), onTap: _askAdd),
                ..._apps.map((app) => _tile(
                      theme,
                      icon: Icons.apps_rounded,
                      label: app,
                      solid: true,
                      onTap: () => widget.onLaunch?.call(app),
                      onRemove: () {
                        setState(() => _apps.remove(app));
                        _save();
                      },
                    )),
              ],
            );
          }),
          const SizedBox(height: 8),
          Text(
            translate(
                'Using this feature requires connecting to the controlled device to get apps. RustDesk only uploads and syncs information about added apps.'),
            style: TextStyle(fontSize: 10.5, color: theme.muted),
          ),
        ],
      ),
    );
  }

  Widget _tile(
    UuiTheme theme, {
    required IconData icon,
    required String label,
    bool solid = false,
    VoidCallback? onTap,
    VoidCallback? onRemove,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 120,
        height: 68,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
              color: solid ? theme.border : theme.border,
              style: solid ? BorderStyle.solid : BorderStyle.solid),
          color: solid ? Colors.transparent : Colors.transparent,
        ),
        alignment: Alignment.center,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: solid ? theme.accentSoft : theme.hover,
                    borderRadius: BorderRadius.circular(50),
                  ),
                  alignment: Alignment.center,
                  child: Icon(icon,
                      size: 15, color: solid ? theme.accent : theme.muted),
                ),
                const SizedBox(height: 5),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: theme.secondary)),
                ),
              ],
            ),
            if (onRemove != null)
              Positioned(
                top: 3,
                right: 3,
                child: InkWell(
                  onTap: onRemove,
                  child: Icon(Icons.close, size: 13, color: theme.muted),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
