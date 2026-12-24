import 'package:flutter/material.dart';
import 'package:flutter_hbb/desktop/widgets/resolution_adaptor.dart';

/// A single entry of the UU-style 控制中心 (Control Center).
///
/// The control center is a flat, predictable list of session-level actions,
/// mirroring UU Remote's popup: 虚拟屏 / 切换屏幕 / 画质 / 窗口与自适应 / 声音 /
/// 安全 / 外设 / 工具 / 更多 / 全屏 / 退出远控.
class ControlCenterEntry {
  final String id;
  final String label;
  final IconData icon;
  final String? shortcut;
  final bool danger;
  final bool hasSubmenu;

  const ControlCenterEntry({
    required this.id,
    required this.label,
    required this.icon,
    this.shortcut,
    this.danger = false,
    this.hasSubmenu = false,
  });
}

/// Pure description of what the control center should show for a session,
/// kept free of Flutter/FFI so the menu structure can be unit tested.
class ControlCenterSpec {
  final bool hasMultipleDisplays;
  final bool hasVirtualDisplay;
  final bool isDefaultConnection;
  final bool isFullscreen;

  const ControlCenterSpec({
    required this.hasMultipleDisplays,
    required this.hasVirtualDisplay,
    required this.isDefaultConnection,
    required this.isFullscreen,
  });

  /// Ordered entries, with the ones irrelevant to this session filtered out.
  List<ControlCenterEntry> entries() {
    final list = <ControlCenterEntry>[
      if (hasVirtualDisplay)
        const ControlCenterEntry(
          id: 'virtual_display',
          label: 'Virtual display',
          icon: Icons.desktop_windows_outlined,
          hasSubmenu: true,
        ),
      if (hasMultipleDisplays)
        const ControlCenterEntry(
          id: 'next_display',
          label: 'Switch display',
          icon: Icons.switch_video_outlined,
        ),
      if (isDefaultConnection) ...[
        const ControlCenterEntry(
          id: 'quality',
          label: 'Image Quality',
          icon: Icons.auto_graph_outlined,
          hasSubmenu: true,
        ),
        const ControlCenterEntry(
          id: 'window_adaptive',
          label: 'Window & adaptive',
          icon: Icons.aspect_ratio_outlined,
          hasSubmenu: true,
        ),
      ],
      ControlCenterEntry(
        id: 'fullscreen',
        label: isFullscreen ? 'Exit fullscreen' : 'Fullscreen',
        icon: isFullscreen
            ? Icons.fullscreen_exit_outlined
            : Icons.fullscreen_outlined,
        shortcut: 'Ctrl+Alt+F',
      ),
      const ControlCenterEntry(
        id: 'close',
        label: 'Disconnect',
        icon: Icons.power_settings_new_outlined,
        danger: true,
      ),
    ];
    return list;
  }

  /// The adaptive submenu is the one users look for; it must always be
  /// reachable from the control center in a default remote session.
  bool get exposesAdaptiveSettings =>
      entries().any((e) => e.id == 'window_adaptive');
}

/// Human readable summary of the active adaptive configuration, shown as a
/// status line in the control center so the current mode is never a mystery.
String adaptiveStatusLabel(ResolutionFitState fit) {
  String mode;
  switch (fit.mode) {
    case ResolutionFitMode.followScreen:
      mode = 'Follow local screen';
      break;
    case ResolutionFitMode.keepRemote:
      mode = 'Keep remote resolution';
      break;
    case ResolutionFitMode.fixed:
      mode = 'Custom resolution';
      break;
    case ResolutionFitMode.followLocal:
    default:
      mode = 'Follow local window';
      break;
  }
  final applied = fit.appliedLabel;
  return applied == null ? mode : '$mode · $applied';
}
