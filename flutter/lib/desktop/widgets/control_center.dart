import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/widgets/resolution_adaptor.dart';

/// Identifier of the four A3 control-center tabs (方案 A3 · 分类标签页).
class ControlCenterTabId {
  static const common = 'common';
  static const display = 'display';
  static const collab = 'collab';
  static const session = 'session';
}

/// Stable identifiers of the control-center tiles. Kept in one place so the
/// pure-logic model and the widget layer cannot drift apart.
class ControlCenterTileId {
  static const virtualDisplay = 'virtual_display';
  static const switchDisplay = 'switch_display';
  static const adaptive = 'adaptive';
  static const quality = 'quality';
  static const sound = 'sound';
  static const fullscreen = 'fullscreen';
  static const codec = 'codec';
  static const displayOptions = 'display_options';
  static const sessionInfo = 'session_info';
  static const security = 'security';
  static const fileClipboard = 'file_clipboard';
  static const textChat = 'text_chat';
  static const inputDevices = 'input_devices';
  static const toolsRecord = 'tools_record';
  static const moreTools = 'more_tools';
  static const refresh = 'refresh';
  static const screenshot = 'screenshot';
  static const record = 'record';
  static const close = 'close';
}

/// Geometry of the fullscreen floating control-center button (方案 C).
/// The button is a fixed-size square pinned inside [margin] from the screen
/// edges; its position is stored as a normalized (0..1) offset inside the
/// movable area, where (1, 0) is the default top-right corner.
const double kFullscreenControlCenterButtonSize = 38;
const double kFullscreenControlCenterMargin = 12;

double _fullscreenUsableExtent(double screenExtent, double buttonSize,
        double margin) =>
    math.max(0.0, screenExtent - buttonSize - margin * 2);

/// Absolute top-left of the fullscreen button for [normalized] position.
Offset fullscreenControlCenterPosition(
  Size screen,
  Offset normalized, {
  double buttonSize = kFullscreenControlCenterButtonSize,
  double margin = kFullscreenControlCenterMargin,
}) {
  final usableX = _fullscreenUsableExtent(screen.width, buttonSize, margin);
  final usableY = _fullscreenUsableExtent(screen.height, buttonSize, margin);
  final x = margin + normalized.dx * usableX;
  final y = margin + normalized.dy * usableY;
  final maxX = math.max(margin, screen.width - buttonSize - margin);
  final maxY = math.max(margin, screen.height - buttonSize - margin);
  return Offset(
    x.clamp(margin, maxX).toDouble(),
    y.clamp(margin, maxY).toDouble(),
  );
}

/// Normalized (0..1) position for an absolute button top-left, clamped so the
/// button always stays inside the screen.
Offset fullscreenControlCenterNormalize(
  Size screen,
  Offset position, {
  double buttonSize = kFullscreenControlCenterButtonSize,
  double margin = kFullscreenControlCenterMargin,
}) {
  final usableX = _fullscreenUsableExtent(screen.width, buttonSize, margin);
  final usableY = _fullscreenUsableExtent(screen.height, buttonSize, margin);
  final fx = usableX <= 0
      ? 1.0
      : ((position.dx - margin) / usableX).clamp(0.0, 1.0).toDouble();
  final fy = usableY <= 0
      ? 0.0
      : ((position.dy - margin) / usableY).clamp(0.0, 1.0).toDouble();
  return Offset(fx, fy);
}

/// One icon tile inside a tab. A tile either runs an action directly or opens
/// one small panel, so there is never a second level of nested menus.
class ControlCenterTile {
  final String id;

  /// Translation key of the tile title.
  final String label;
  final IconData icon;
  final bool danger;

  const ControlCenterTile({
    required this.id,
    required this.label,
    required this.icon,
    this.danger = false,
  });
}

/// A tab of the A3 control center. Every tab always carries six tiles: the
/// layout stays predictable and a new feature only needs one new tile on the
/// tab it belongs to.
class ControlCenterTab {
  final String id;

  /// Translation key of the segmented-tab label.
  final String label;
  final List<ControlCenterTile> tiles;

  const ControlCenterTab({
    required this.id,
    required this.label,
    required this.tiles,
  });
}

const List<ControlCenterTab> kControlCenterTabs = [
  ControlCenterTab(
    id: ControlCenterTabId.common,
    label: 'Common',
    tiles: [
      ControlCenterTile(
        id: ControlCenterTileId.virtualDisplay,
        label: 'Virtual screen',
        icon: Icons.desktop_windows_outlined,
      ),
      ControlCenterTile(
        id: ControlCenterTileId.switchDisplay,
        label: 'Switch screen',
        icon: Icons.switch_video_outlined,
      ),
      ControlCenterTile(
        id: ControlCenterTileId.adaptive,
        label: 'Window and adaptive',
        icon: Icons.aspect_ratio_outlined,
      ),
      ControlCenterTile(
        id: ControlCenterTileId.quality,
        label: 'Image Quality',
        icon: Icons.auto_graph_outlined,
      ),
      ControlCenterTile(
        id: ControlCenterTileId.sound,
        label: 'Sound',
        icon: Icons.volume_up_outlined,
      ),
      ControlCenterTile(
        id: ControlCenterTileId.fullscreen,
        label: 'Fullscreen',
        icon: Icons.fullscreen_outlined,
      ),
    ],
  ),
  ControlCenterTab(
    id: ControlCenterTabId.display,
    label: 'Screen',
    tiles: [
      ControlCenterTile(
        id: ControlCenterTileId.quality,
        label: 'Image Quality',
        icon: Icons.auto_graph_outlined,
      ),
      ControlCenterTile(
        id: ControlCenterTileId.codec,
        label: 'Codec',
        icon: Icons.settings_input_component_outlined,
      ),
      ControlCenterTile(
        id: ControlCenterTileId.displayOptions,
        label: 'Display options',
        icon: Icons.tune,
      ),
      ControlCenterTile(
        id: ControlCenterTileId.sound,
        label: 'Sound',
        icon: Icons.volume_up_outlined,
      ),
      ControlCenterTile(
        id: ControlCenterTileId.virtualDisplay,
        label: 'Virtual screen',
        icon: Icons.desktop_windows_outlined,
      ),
      ControlCenterTile(
        id: ControlCenterTileId.sessionInfo,
        label: 'Session info',
        icon: Icons.info_outline,
      ),
    ],
  ),
  ControlCenterTab(
    id: ControlCenterTabId.collab,
    label: 'Collaborate',
    tiles: [
      ControlCenterTile(
        id: ControlCenterTileId.security,
        label: 'Security & permissions',
        icon: Icons.shield_outlined,
      ),
      ControlCenterTile(
        id: ControlCenterTileId.fileClipboard,
        label: 'File & clipboard',
        icon: Icons.folder_outlined,
      ),
      ControlCenterTile(
        id: ControlCenterTileId.textChat,
        label: 'Text chat',
        icon: Icons.chat_bubble_outline,
      ),
      ControlCenterTile(
        id: ControlCenterTileId.inputDevices,
        label: 'Input & devices',
        icon: Icons.mouse_outlined,
      ),
      ControlCenterTile(
        id: ControlCenterTileId.toolsRecord,
        label: 'Tools & recording',
        icon: Icons.build_outlined,
      ),
      ControlCenterTile(
        id: ControlCenterTileId.moreTools,
        label: 'More tools',
        icon: Icons.apps_outlined,
      ),
    ],
  ),
  ControlCenterTab(
    id: ControlCenterTabId.session,
    label: 'Session',
    tiles: [
      ControlCenterTile(
        id: ControlCenterTileId.sessionInfo,
        label: 'Session info',
        icon: Icons.info_outline,
      ),
      ControlCenterTile(
        id: ControlCenterTileId.fullscreen,
        label: 'Fullscreen',
        icon: Icons.fullscreen_outlined,
      ),
      ControlCenterTile(
        id: ControlCenterTileId.refresh,
        label: 'Refresh',
        icon: Icons.refresh,
      ),
      ControlCenterTile(
        id: ControlCenterTileId.screenshot,
        label: 'Screenshot',
        icon: Icons.photo_camera_outlined,
      ),
      ControlCenterTile(
        id: ControlCenterTileId.record,
        label: 'Record screen',
        icon: Icons.fiber_manual_record_outlined,
      ),
      ControlCenterTile(
        id: ControlCenterTileId.close,
        label: 'Exit remote',
        icon: Icons.power_settings_new_outlined,
        danger: true,
      ),
    ],
  ),
];

/// Pure description of what the control center can offer for a session, kept
/// free of Flutter/FFI so the structure can be unit tested.
class ControlCenterSpec {
  final bool hasMultipleDisplays;
  final bool hasVirtualDisplay;
  final bool isDefaultConnection;
  final bool isFullscreen;

  /// Whether the peer/client supports taking screenshots in this session.
  final bool canScreenshot;

  /// Whether session recording is available in this session.
  final bool canRecord;

  const ControlCenterSpec({
    required this.hasMultipleDisplays,
    required this.hasVirtualDisplay,
    required this.isDefaultConnection,
    required this.isFullscreen,
    this.canScreenshot = true,
    this.canRecord = true,
  });

  /// Tiles stay visible even when a capability is missing, so the six-tile
  /// layout never jumps; they are rendered disabled with an "unavailable"
  /// hint instead.
  bool isTileEnabled(String tileId) {
    switch (tileId) {
      case ControlCenterTileId.virtualDisplay:
        return hasVirtualDisplay;
      case ControlCenterTileId.switchDisplay:
        return hasMultipleDisplays;
      case ControlCenterTileId.adaptive:
      case ControlCenterTileId.quality:
      case ControlCenterTileId.sound:
      case ControlCenterTileId.codec:
      case ControlCenterTileId.displayOptions:
        return isDefaultConnection;
      case ControlCenterTileId.screenshot:
        return canScreenshot;
      case ControlCenterTileId.record:
        return canRecord;
      default:
        return true;
    }
  }

  /// The adaptive panel is the one users look for; it must always be
  /// reachable from the control center.
  bool get exposesAdaptiveSettings => kControlCenterTabs
      .any((tab) => tab.tiles.any((t) => t.id == ControlCenterTileId.adaptive));
}

/// Title of a tile; fullscreen flips between enter/exit with the session state.
String controlCenterTileLabel(ControlCenterTile tile,
    {required bool isFullscreen}) {
  if (tile.id == ControlCenterTileId.fullscreen) {
    return isFullscreen ? 'Exit fullscreen' : 'Fullscreen';
  }
  return tile.label;
}

/// Icon of a tile; fullscreen flips between enter/exit with the state.
IconData controlCenterTileIcon(ControlCenterTile tile,
    {required bool isFullscreen}) {
  if (tile.id == ControlCenterTileId.fullscreen) {
    return isFullscreen
        ? Icons.fullscreen_exit_outlined
        : Icons.fullscreen_outlined;
  }
  return tile.icon;
}

/// Short adaptive-mode name shown on the adaptive tile (translation key).
String adaptiveShortTitle(String mode) {
  switch (mode) {
    case ResolutionFitMode.followScreen:
      return 'Follow screen';
    case ResolutionFitMode.keepRemote:
      return 'Keep remote';
    case ResolutionFitMode.fixed:
      return 'Custom resolution';
    case ResolutionFitMode.followLocal:
    default:
      return 'Follow window';
  }
}

/// Current value shown on the adaptive tile, e.g. "Follow window · 1920×1080".
String adaptiveTileValue(ResolutionFitState fit,
    {String Function(String)? translateText}) {
  final t = translateText ?? (String s) => s;
  final mode = t(adaptiveShortTitle(fit.mode));
  final applied = fit.appliedLabel;
  return applied == null ? mode : '$mode · $applied';
}

/// "1 / 2" style position of the active monitor; empty when unknown.
String displayPositionLabel(int currentIndex, int displayCount) {
  if (displayCount <= 0) return '';
  final current =
      (currentIndex < 0 || currentIndex >= displayCount) ? 1 : currentIndex + 1;
  return '$current / $displayCount';
}

/// Translation key of a session image-quality value.
String imageQualityLabel(String? quality) {
  switch (quality) {
    case kRemoteImageQualityBalanced:
      return 'Balanced';
    case kRemoteImageQualityLow:
      return 'Optimize reaction time';
    case kRemoteImageQualityCustom:
      return 'Custom';
    case kRemoteImageQualityBest:
    default:
      return 'Good image quality';
  }
}

/// Current value shown on the quality tile.
String qualityTileValue(String? quality,
    {String Function(String)? translateText}) {
  final t = translateText ?? (String s) => s;
  return t(imageQualityLabel(quality));
}

/// Label of the codec preference; when auto is active the negotiated codec is
/// appended, e.g. "Auto (H.264)".
String codecPreferenceLabel(String? preference,
    {String? activeCodec, String Function(String)? translateText}) {
  final t = translateText ?? (String s) => s;
  final value = (preference ?? 'auto').toLowerCase();
  switch (value) {
    case 'vp8':
      return 'VP8';
    case 'vp9':
      return 'VP9';
    case 'av1':
      return 'AV1';
    case 'h264':
      return 'H264';
    case 'h265':
      return 'H265';
    case 'auto':
    default:
      final codec = activeCodec?.trim();
      return (codec == null || codec.isEmpty)
          ? t('Auto')
          : '${t('Auto')} ($codec)';
  }
}

/// Translation key of a remote view-style value.
String viewStyleLabel(String? viewStyle) {
  switch (viewStyle) {
    case kRemoteViewStyleOriginal:
      return 'Scale original';
    case kRemoteViewStyleCustom:
      return 'Scale custom';
    case kRemoteViewStyleAdaptive:
    default:
      return 'Scale adaptive';
  }
}

/// Current value on the display-options tile,
/// e.g. "Scale adaptive · True color off".
String displayOptionsTileValue({
  required String? viewStyle,
  required bool trueColor,
  String Function(String)? translateText,
}) {
  final t = translateText ?? (String s) => s;
  return '${t(viewStyleLabel(viewStyle))} · '
      '${t(trueColor ? 'True color on' : 'True color off')}';
}

/// Current value on the sound tile.
String soundTileValue(
    {required bool muted, String Function(String)? translateText}) {
  final t = translateText ?? (String s) => s;
  return t(muted ? 'Muted' : 'Playing remote sound');
}

/// Current value on the recording tile.
String recordingTileValue(bool recording,
    {String Function(String)? translateText}) {
  final t = translateText ?? (String s) => s;
  return t(recording ? 'Recording' : 'Not recording');
}

/// Current value on the session-info tile, e.g. "Direct · 12 ms".
String sessionInfoTileValue({
  bool? direct,
  String? delay,
  String Function(String)? translateText,
}) {
  final t = translateText ?? (String s) => s;
  final parts = <String>[];
  if (direct != null) parts.add(t(direct ? 'Direct' : 'Relay'));
  final d = delay?.trim();
  if (d != null && d.isNotEmpty) parts.add(d);
  return parts.isEmpty ? t('Session info') : parts.join(' · ');
}

/// Current value on the security tile.
String privacyTileValue({
  required bool privacyOn,
  required bool inputBlocked,
  String Function(String)? translateText,
}) {
  final t = translateText ?? (String s) => s;
  return '${t(privacyOn ? 'Privacy mode on' : 'Privacy mode off')} · '
      '${t(inputBlocked ? 'Input locked' : 'Input unlocked')}';
}

/// Current value on the file & clipboard tile.
String fileClipboardTileValue({
  bool? fileCopy,
  bool? clipboardDisabled,
  String Function(String)? translateText,
}) {
  final t = translateText ?? (String s) => s;
  final parts = <String>[];
  if (fileCopy != null) {
    parts.add(t(fileCopy ? 'File copy on' : 'File copy off'));
  }
  if (clipboardDisabled != null) {
    parts.add(t(clipboardDisabled ? 'Clipboard off' : 'Clipboard on'));
  }
  return parts.isEmpty ? t('File & clipboard') : parts.join(' · ');
}

/// Current value on the input & devices tile.
String inputTileValue({
  bool? showRemoteCursor,
  bool? viewOnly,
  bool? swapMouse,
  String Function(String)? translateText,
}) {
  final t = translateText ?? (String s) => s;
  final parts = <String>[];
  if (showRemoteCursor != null) {
    parts.add(t(showRemoteCursor ? 'Remote cursor on' : 'Remote cursor off'));
  }
  if (viewOnly != null) {
    parts.add(t(viewOnly ? 'View only' : 'Control enabled'));
  }
  if (swapMouse == true) parts.add(t('Left/right swapped'));
  return parts.isEmpty ? t('Input & devices') : parts.join(' · ');
}

/// Current value on the virtual-display tile: how many virtual displays are
/// active (RustDesk IDD) or a plain "add / remove" hint otherwise.
String virtualDisplayTileValue({
  required bool supported,
  required bool rustDeskIdd,
  required bool amyuniIdd,
  required int rustDeskCount,
  required int amyuniCount,
  String Function(String)? translateText,
}) {
  final t = translateText ?? (String s) => s;
  if (!supported) return t('Not available');
  if (rustDeskIdd) return '$rustDeskCount / $kMaxVirtualDisplayCount';
  if (amyuniIdd) return '$amyuniCount';
  return t('Add / remove');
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
