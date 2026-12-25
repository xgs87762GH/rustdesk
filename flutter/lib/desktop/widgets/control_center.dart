import 'package:flutter/material.dart';
import 'package:flutter_hbb/desktop/widgets/resolution_adaptor.dart';

/// A single entry of the UU-style 控制中心 (Control Center).
///
/// Every entry carries a one-line [description] so the button explains itself
/// inside the menu instead of relying on a short, easy-to-misread label.
class ControlCenterEntry {
  final String id;
  final String label;
  final String? description;
  final IconData icon;
  final String? shortcut;
  final bool danger;
  final bool hasSubmenu;

  const ControlCenterEntry({
    required this.id,
    required this.label,
    this.description,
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
          description: 'Add or remove a virtual monitor',
          icon: Icons.desktop_windows_outlined,
          hasSubmenu: true,
        ),
      if (hasMultipleDisplays)
        const ControlCenterEntry(
          id: 'next_display',
          label: 'Switch display',
          description: 'Switch to the next monitor of the controlled PC',
          icon: Icons.switch_video_outlined,
        ),
      if (isDefaultConnection) ...[
        const ControlCenterEntry(
          id: 'quality',
          label: 'Image Quality',
          description: 'Smooth, clear or custom bitrate',
          icon: Icons.auto_graph_outlined,
          hasSubmenu: true,
        ),
        const ControlCenterEntry(
          id: 'window_adaptive',
          label: 'Window & adaptive',
          description: 'Fit the picture or change the controlled PC\'s resolution',
          icon: Icons.aspect_ratio_outlined,
          hasSubmenu: true,
        ),
      ],
      const ControlCenterEntry(
        id: 'more_display',
        label: 'More display settings',
        description:
            'View mode, scroll, codec, cursor, audio, clipboard and privacy',
        icon: Icons.tune,
        hasSubmenu: true,
      ),
      ControlCenterEntry(
        id: 'fullscreen',
        label: isFullscreen ? 'Exit fullscreen' : 'Fullscreen',
        description: 'Toggle fullscreen display',
        icon: isFullscreen
            ? Icons.fullscreen_exit_outlined
            : Icons.fullscreen_outlined,
        shortcut: 'Ctrl+Alt+F',
      ),
      const ControlCenterEntry(
        id: 'close',
        label: 'Disconnect',
        description: 'End this remote session',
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

/// One selectable adaptive mode with a plain-language explanation of what it
/// does to the controlled PC.
class AdaptiveModeOption {
  final String value;
  final String title;
  final String description;

  const AdaptiveModeOption({
    required this.value,
    required this.title,
    required this.description,
  });
}

const List<AdaptiveModeOption> kAdaptiveModeOptions = [
  AdaptiveModeOption(
    value: ResolutionFitMode.followLocal,
    title: 'Follow local window',
    description:
        'Only scales the picture to fit your window; the controlled PC\'s resolution is not changed (recommended)',
  ),
  AdaptiveModeOption(
    value: ResolutionFitMode.followScreen,
    title: 'Follow local screen',
    description:
        'Sets the controlled PC to your screen\'s resolution; restored automatically when you disconnect',
  ),
  AdaptiveModeOption(
    value: ResolutionFitMode.keepRemote,
    title: 'Keep remote resolution',
    description: 'Never changes the controlled PC\'s display settings',
  ),
];

/// Plain-language title of the active adaptive mode (also a translation key).
String adaptiveModeTitle(String mode) {
  switch (mode) {
    case ResolutionFitMode.followScreen:
      return 'Follow local screen';
    case ResolutionFitMode.keepRemote:
      return 'Keep remote resolution';
    case ResolutionFitMode.fixed:
      return 'Custom resolution';
    case ResolutionFitMode.followLocal:
    default:
      return 'Follow local window';
  }
}

/// One-line explanation of what the active mode does to the controlled PC
/// (also a translation key).
String adaptiveEffectText(ResolutionFitState fit) {
  switch (fit.mode) {
    case ResolutionFitMode.followScreen:
      return 'Controlled PC matches your screen; restored on disconnect';
    case ResolutionFitMode.keepRemote:
      return 'Controlled PC is not changed';
    case ResolutionFitMode.fixed:
      return 'Controlled PC is set to this resolution; restored on disconnect';
    case ResolutionFitMode.followLocal:
    default:
      return 'Only scales the local picture; controlled PC is not changed';
  }
}

/// Full status line shown at the top of the adaptive menu: the active mode,
/// the applied size and what happens to the controlled PC on disconnect.
String adaptiveStatusLabel(
  ResolutionFitState fit, {
  int? originalWidth,
  int? originalHeight,
}) {
  final title = adaptiveModeTitle(fit.mode);
  final effect = adaptiveEffectText(fit);
  final applied = fit.appliedLabel;
  final changesRemote = fit.mode == ResolutionFitMode.followScreen ||
      fit.mode == ResolutionFitMode.fixed;
  final restore = changesRemote &&
          originalWidth != null &&
          originalHeight != null &&
          originalWidth > 0 &&
          originalHeight > 0
      ? ' (restores $originalWidth×$originalHeight)'
      : '';
  return applied == null
      ? '$title: $effect$restore'
      : '$title $applied: $effect$restore';
}
