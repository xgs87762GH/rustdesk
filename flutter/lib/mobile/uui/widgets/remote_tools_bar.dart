import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';

/// Right-side vertical toolbar on the mobile remote screen, matching the
/// prototype's remote layout: 操作 / 键盘 / 显示桌面 / 展示所有窗口.
class RemoteToolsBar extends StatelessWidget {
  const RemoteToolsBar({
    Key? key,
    required this.operationActive,
    required this.onOperation,
    required this.onKeyboard,
    required this.onShowDesktop,
    required this.onTaskView,
    this.showKeyboard = true,
    this.showDesktopActions = true,
  }) : super(key: key);

  final bool operationActive;
  final VoidCallback onOperation;
  final VoidCallback onKeyboard;
  final VoidCallback onShowDesktop;
  final VoidCallback onTaskView;
  final bool showKeyboard;
  final bool showDesktopActions;

  static const double width = 54;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      color: const Color(0x99000000),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _tool(
              translate('Operation'),
              Icons.tune,
              active: operationActive,
              onTap: onOperation,
            ),
            if (showKeyboard)
              _tool(
                translate('Keyboard'),
                Icons.keyboard,
                onTap: onKeyboard,
              ),
            // Win+D / Win+Tab (Alt+Tab on Linux) do not apply to Android peers.
            if (showDesktopActions) ...[
              _tool(
                translate('Show desktop'),
                Icons.desktop_windows,
                onTap: onShowDesktop,
              ),
              _tool(
                translate('Show all windows'),
                Icons.apps,
                onTap: onTaskView,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _tool(
    String label,
    IconData icon, {
    bool active = false,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Container(
        width: width,
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        color: active ? MyTheme.accent80 : Colors.transparent,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22, color: Colors.white),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  color: Colors.white, fontSize: 10, height: 1.1),
            ),
          ],
        ),
      ),
    );
  }
}
