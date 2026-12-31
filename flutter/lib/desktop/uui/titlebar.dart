import 'package:flutter/material.dart';
import 'package:flutter_hbb/desktop/uui/navigation.dart';
import 'package:flutter_hbb/desktop/uui/theme.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:window_manager/window_manager.dart';

import '../../common.dart';

/// Width reserved on macOS for the native traffic-light buttons. The window
/// uses [TitleBarStyle.hidden] so the red/yellow/green buttons are drawn by
/// the system on top of the Flutter content at the top-left corner.
const double _kMacTrafficLightsWidth = 78;

/// Compact 34px desktop titlebar matching the UU prototype:
/// brand-mini on the left, service status / help / more / window controls on
/// the right.
///
/// Platform differences:
///  * macOS keeps its native traffic lights (top-left) and native window
///    dragging; we only reserve space for them and hide the custom window
///    buttons, otherwise the brand overlaps the traffic lights and the window
///    shows two sets of controls.
///  * Windows / Linux draw their own minimize / maximize / close buttons and
///    the empty titlebar area drags the window (double-click maximizes).
///  * Windows 7 compatible mode keeps the native titlebar
///    (`TitleBarStyle.normal` in `getHiddenTitleBarWindowOptions`), so the
///    custom bar is omitted entirely to avoid a double titlebar.
class UuiTitleBar extends StatelessWidget {
  final String title;
  final void Function(BuildContext anchorContext)? onMore;

  const UuiTitleBar({
    Key? key,
    required this.title,
    this.onMore,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    if (kUseCompatibleUiMode) {
      return const SizedBox.shrink();
    }
    final theme = UuiTheme.of(context);
    return Container(
      height: 34,
      color: theme.titleBarBg,
      child: Row(
        children: [
          // Leave room for the macOS traffic lights.
          if (isMacOS) const SizedBox(width: _kMacTrafficLightsWidth),
          _brand(theme),
          // Draggable empty area between the brand and the right-side icons.
          // Only start the native drag on pan start (same as the legacy tab
          // bar): calling startDragging on every pan update restarts the
          // native move loop each frame.
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (_) => windowManager.startDragging(),
              onDoubleTap: () => _toggleMaximize(),
              child: const SizedBox.expand(),
            ),
          ),
          // Service status green dot
          Obx(() {
            final ready = stateGlobal.svcStatus.value == SvcStatus.ready;
            return Tooltip(
              message:
                  ready ? translate('Ready') : translate('connecting_status'),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: ready ? theme.green : theme.orange,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            );
          }),
          _icon(context, Icons.headset_mic_outlined, translate('Help'),
              () => _openHelp()),
          if (onMore != null)
            Builder(
              builder: (btnCtx) => _icon(btnCtx, Icons.menu_rounded,
                  translate('More'), () => onMore?.call(btnCtx)),
            )
          else
            _icon(context, Icons.menu_rounded, translate('More'), null),
          const SizedBox(width: 4),
          // macOS uses its native traffic lights instead of custom buttons.
          if (!isMacOS) ...[
            _windowButton(context, Icons.remove, translate('Minimize'),
                () => windowManager.minimize()),
            _windowButton(
                context, Icons.crop_square_rounded, translate('Maximize'),
                () async {
              if (await windowManager.isMaximized()) {
                await windowManager.unmaximize();
              } else {
                await windowManager.maximize();
              }
            }),
            _windowButton(context, Icons.close_rounded, translate('Close'),
                () => windowManager.close(),
                danger: true),
          ],
        ],
      ),
    );
  }

  Widget _brand(UuiTheme theme) {
    final brand = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              color: theme.accent,
              borderRadius: BorderRadius.circular(5),
            ),
            alignment: Alignment.center,
            child: const Text('R',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 7),
          Text(
            'RustDesk · $title',
            style: TextStyle(fontSize: 11, color: theme.muted),
          ),
        ],
      ),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: (_) => windowManager.startDragging(),
      onDoubleTap: () => _toggleMaximize(),
      child: brand,
    );
  }

  Future<void> _openHelp() async {
    try {
      final ok = await launchUrl(Uri.parse('https://rustdesk.com/docs/'),
          mode: LaunchMode.externalApplication);
      if (!ok) uuiToast(translate('Failed'));
    } catch (_) {
      uuiToast(translate('Failed'));
    }
  }

  Future<void> _toggleMaximize() async {
    if (await windowManager.isMaximized()) {
      await windowManager.unmaximize();
    } else {
      await windowManager.maximize();
    }
  }

  Widget _icon(BuildContext context, IconData icon, String tooltip,
      VoidCallback? onTap) {
    final theme = UuiTheme.of(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        hoverColor: theme.hover,
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Icon(icon, size: 14, color: theme.secondary),
        ),
      ),
    );
  }

  Widget _windowButton(
      BuildContext context, IconData icon, String tooltip, VoidCallback onTap,
      {bool danger = false}) {
    final theme = UuiTheme.of(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        hoverColor: danger ? theme.red : theme.hover,
        child: SizedBox(
          width: 28,
          height: 26,
          child: Icon(icon,
              size: 14, color: danger ? theme.muted : theme.secondary),
        ),
      ),
    );
  }
}

/// Window control info used by the desktop shell to report the current view.
String uuiDesktopViewTitle(UuiDesktopView view) {
  switch (view) {
    case UuiDesktopView.home:
      return translate('My Devices');
    case UuiDesktopView.assist:
      return translate('Start assist');
    case UuiDesktopView.recent:
      return translate('Recent sessions');
    case UuiDesktopView.favorites:
      return translate('Favorite devices');
    case UuiDesktopView.discovered:
      return translate('Discovered');
    case UuiDesktopView.addressBook:
      return translate('Address book');
    case UuiDesktopView.accessible:
      return translate('Accessible devices');
    case UuiDesktopView.allDevices:
      return translate('All devices');
    case UuiDesktopView.settings:
      return translate('Settings');
  }
}
