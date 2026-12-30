import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../../common.dart';
import '../../models/platform_model.dart';
import '../../utils/multi_window_manager.dart';
import '../../utils/platform_channel.dart';
import 'theme.dart';
import 'widgets/local_info.dart';

/// Quits the app the same way the legacy quit path does: close every sub
/// window first, then let the main window close for real (main.dart sets
/// `preventClose` to handle the close button as "hide to background"), and on
/// macOS terminate the NSApplication because closing the last window does not
/// quit a macOS app.
Future<void> uuiExitApp() async {
  try {
    await rustDeskWinManager.closeAllSubWindows();
  } catch (e) {
    debugPrint('closeAllSubWindows failed: $e');
  }
  try {
    await saveWindowPosition(WindowType.Main, flush: true);
  } catch (e) {
    debugPrint('saveWindowPosition failed: $e');
  }
  await windowManager.setPreventClose(false);
  await windowManager.close();
  if (isMacOS) {
    // See onActiveWindowChanged() in common.dart: `terminate()` right after
    // `close()` may be dropped by the engine, so keep firing it periodically.
    periodic_immediate(
        const Duration(milliseconds: 30), RdPlatformChannel.instance.terminate);
  }
}

/// Connects to [id] from any desktop UU-styled surface using the shared FFI
/// connection pipeline (opens the proper session window/tab for each mode).
void uuiConnect(
  BuildContext context,
  String id, {
  bool isFileTransfer = false,
  bool isViewCamera = false,
  bool isTerminal = false,
  bool isTcpTunneling = false,
  bool isRDP = false,
  bool forceRelay = false,
  String? password,
  String loginMethod = '',
}) {
  final clean = id.replaceAll(' ', '');
  if (clean.isEmpty) {
    uuiToast(translate('Please enter remote ID'));
    return;
  }
  connect(
    context,
    clean,
    isFileTransfer: isFileTransfer,
    isViewCamera: isViewCamera,
    isTerminal: isTerminal,
    isTcpTunneling: isTcpTunneling,
    isRDP: isRDP,
    forceRelay: forceRelay,
    password: password,
    loginMethod: loginMethod,
  );
}

/// "更多 ▾" next to the quick connect input.
Future<void> uuiShowQuickConnectMore(
    BuildContext context, Offset anchor, String id) async {
  final picked = await showUuiPopup<String>(context, anchor, [
    UuiMenuItem(translate('Request approval'),
        icon: Icons.handshake_outlined, value: 'approval'),
    const UuiMenuItem.sep(),
    UuiMenuItem(translate('Connect'),
        icon: Icons.desktop_windows_outlined, value: 'desktop'),
    if (!isViewCameraMenuHidden())
      UuiMenuItem(translate('Transfer file'),
          icon: Icons.folder_outlined, value: 'file'),
    if (!isViewCameraMenuHidden())
      UuiMenuItem(translate('View camera'),
          icon: Icons.videocam_outlined, value: 'camera'),
    if (!isTerminalMenuHidden())
      UuiMenuItem(translate('Terminal'),
          icon: Icons.terminal_outlined, value: 'terminal'),
    if (!isTcpTunnelingMenuHidden())
      UuiMenuItem(translate('TCP tunneling'),
          icon: Icons.input_outlined, value: 'tunnel'),
  ]);
  if (picked == null) return;
  if (picked == 'approval') {
    if (context.mounted) {
      uuiShowRequestApproval(context, anchor, id);
    }
    return;
  }
  uuiConnect(
    context,
    id,
    isFileTransfer: picked == 'file',
    isViewCamera: picked == 'camera',
    isTerminal: picked == 'terminal',
    isTcpTunneling: picked == 'tunnel',
  );
}

/// "请求授权" submenu from the prototype's quick connect menu.
Future<void> uuiShowRequestApproval(
    BuildContext context, Offset anchor, String id) async {
  final picked = await showUuiPopup<String>(context, anchor, [
    UuiMenuItem(translate('Connect'), value: 'desktop'),
    UuiMenuItem(translate('Transfer file'), value: 'file'),
    if (!isViewCameraMenuHidden())
      UuiMenuItem(translate('View camera'), value: 'camera'),
    if (!isTerminalMenuHidden())
      UuiMenuItem('${translate('Terminal')} (beta)', value: 'terminal'),
    if (!isTcpTunnelingMenuHidden())
      UuiMenuItem(translate('TCP tunneling'), value: 'tunnel'),
  ]);
  if (picked == null) return;
  uuiConnect(
    context,
    id,
    loginMethod: 'request-approval',
    isFileTransfer: picked == 'file',
    isViewCamera: picked == 'camera',
    isTerminal: picked == 'terminal',
    isTcpTunneling: picked == 'tunnel',
  );
}

/// Top-right "⋮" menu on the Hero preview card.
Future<void> uuiShowHeroMore(
    BuildContext context, Offset anchor, String? peerId) async {
  final picked = await showUuiPopup<String>(context, anchor, [
    UuiMenuItem(translate('Check for updates'), value: 'update'),
    UuiMenuItem(translate('Logs / Diagnostics'), value: 'logs'),
    UuiMenuItem(translate('Import / Export server configuration'),
        value: 'server'),
    const UuiMenuItem.sep(),
    UuiMenuItem(translate('About'), value: 'about'),
  ]);
  if (picked == null) return;
  switch (picked) {
    case 'update':
      uuiToast(translate('Check for updates'));
      break;
    case 'logs':
      uuiToast(translate('Logs / Diagnostics'));
      break;
    case 'server':
      uuiOpenSettings();
      break;
    case 'about':
      uuiToast('${translate('About')} · RustDesk');
      break;
  }
}

/// Window titlebar "☰" menu.
Future<void> uuiShowMainMore(BuildContext context, Offset anchor) async {
  final picked = await showUuiPopup<String>(context, anchor, [
    UuiMenuItem(translate('Check for updates'), value: 'update'),
    UuiMenuItem(translate('Logs / Diagnostics'), value: 'logs'),
    UuiMenuItem(translate('Import / Export server configuration'),
        value: 'server'),
    UuiMenuItem(translate('Keyboard shortcuts'), value: 'shortcuts'),
    const UuiMenuItem.sep(),
    UuiMenuItem(translate('Exit'), icon: Icons.logout, value: 'exit'),
  ]);
  if (picked == null) return;
  switch (picked) {
    case 'update':
      uuiToast(translate('Check for updates'));
      break;
    case 'logs':
      uuiToast(translate('Logs / Diagnostics'));
      break;
    case 'server':
    case 'shortcuts':
      uuiOpenSettings();
      break;
    case 'exit':
      await uuiExitApp();
      break;
  }
}

/// Extra actions offered by the quick strip's "更多" tile and device rows.
Future<void> uuiShowQuickStripMore(
    BuildContext context, Offset anchor, String id) async {
  final picked = await showUuiPopup<String>(context, anchor, [
    UuiMenuItem(translate('RDP'),
        icon: Icons.desktop_windows_outlined, value: 'rdp'),
    UuiMenuItem(translate('WOL'),
        icon: Icons.power_settings_new_outlined, value: 'wol'),
    UuiMenuItem(translate('Always connect via relay'),
        icon: Icons.hub_outlined, value: 'relay'),
    UuiMenuItem(translate('Create desktop shortcut'),
        icon: Icons.link_outlined, value: 'shortcut'),
  ]);
  if (picked == null) return;
  switch (picked) {
    case 'rdp':
      uuiConnect(context, id, isRDP: true);
      break;
    case 'wol':
      bind.mainWol(id: id);
      uuiToast(translate('WOL'));
      break;
    case 'relay':
      uuiConnect(context, id, forceRelay: true);
      break;
    case 'shortcut':
      uuiToast(translate('Create desktop shortcut'));
      break;
  }
}
