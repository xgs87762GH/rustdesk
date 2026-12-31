import 'package:flutter/material.dart';
import 'package:flutter_hbb/common/feature_gates.dart';
import 'package:flutter_hbb/desktop/pages/desktop_keyboard_shortcuts_page.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:url_launcher/url_launcher.dart';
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
  // Strip every kind of whitespace (IDs copied from spreadsheets can carry
  // newlines / tabs / non-breaking spaces, not only plain spaces).
  final clean = id.replaceAll(RegExp(r'\s'), '');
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

/// Checks for a newer release and offers to open its download page.
/// Mirrors the legacy `checkUpdate()` event flow: the Rust side pushes
/// `check_software_update_finish` only when a newer version exists.
Future<void> uuiCheckUpdate(BuildContext context) async {
  if (isWeb || bind.isCustomClient()) {
    uuiToast(translate('Unable to check for updates'));
    return;
  }
  stateGlobal.updateUrl.value = '';
  bind.mainGetSoftwareUpdateUrl();
  for (var i = 0; i < 16 && stateGlobal.updateUrl.value.isEmpty; i++) {
    await Future.delayed(const Duration(milliseconds: 500));
  }
  final url = stateGlobal.updateUrl.value;
  if (url.isEmpty) {
    if (context.mounted) uuiToast(translate('Already up to date'));
    return;
  }
  if (!context.mounted) return;
  final ok = await showUuiConfirm(
    context,
    title: translate('Update available'),
    content: '${translate('New version')}: $url',
    okLabel: translate('Download'),
    cancelLabel: translate('Cancel'),
  );
  if (ok) {
    launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }
}

/// Pushes the real keyboard-shortcut configuration page.
void uuiOpenKeyboardShortcuts(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => const DesktopKeyboardShortcutsPage(),
  ));
}

/// "更多 ▾" next to the quick connect input. [anchorContext] must belong to
/// the trigger button so the popup follows it on resize / scroll.
Future<void> uuiShowQuickConnectMore(
    BuildContext anchorContext, String id) async {
  final picked = await showUuiPopupAt<String>(anchorContext, [
    UuiMenuItem(translate('Request approval'),
        icon: Icons.handshake_outlined, value: 'approval'),
    const UuiMenuItem.sep(),
    UuiMenuItem(translate('Connect'),
        icon: Icons.desktop_windows_outlined, value: 'desktop'),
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
    if (anchorContext.mounted) {
      uuiShowRequestApproval(anchorContext, id);
    }
    return;
  }
  uuiConnect(
    anchorContext,
    id,
    isFileTransfer: picked == 'file',
    isViewCamera: picked == 'camera',
    isTerminal: picked == 'terminal',
    isTcpTunneling: picked == 'tunnel',
  );
}

/// "请求授权" submenu from the prototype's quick connect menu.
Future<void> uuiShowRequestApproval(
    BuildContext anchorContext, String id) async {
  final picked = await showUuiPopupAt<String>(anchorContext, [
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
    anchorContext,
    id,
    loginMethod: 'request-approval',
    isFileTransfer: picked == 'file',
    isViewCamera: picked == 'camera',
    isTerminal: picked == 'terminal',
    isTcpTunneling: picked == 'tunnel',
  );
}

/// Top-right "⋮" menu on the Hero preview card.
Future<void> uuiShowHeroMore(BuildContext anchorContext, String? peerId) async {
  final picked = await showUuiPopupAt<String>(anchorContext, [
    UuiMenuItem(translate('Check for updates'), value: 'update'),
    if (canOpenNetworkSettingsTab())
      UuiMenuItem(translate('Import / Export server configuration'),
          value: 'server'),
    const UuiMenuItem.sep(),
    UuiMenuItem(translate('About'), value: 'about'),
  ]);
  if (picked == null) return;
  switch (picked) {
    case 'update':
      await uuiCheckUpdate(anchorContext);
      break;
    case 'server':
      uuiOpenSettings(tab: 'Network');
      break;
    case 'about':
      uuiOpenSettings(tab: 'About');
      break;
  }
}

/// Window titlebar "☰" menu.
Future<void> uuiShowMainMore(BuildContext anchorContext) async {
  final picked = await showUuiPopupAt<String>(anchorContext, [
    UuiMenuItem(translate('Check for updates'), value: 'update'),
    if (canOpenNetworkSettingsTab())
      UuiMenuItem(translate('Import / Export server configuration'),
          value: 'server'),
    UuiMenuItem(translate('Keyboard shortcuts'), value: 'shortcuts'),
    const UuiMenuItem.sep(),
    UuiMenuItem(translate('Exit'), icon: Icons.logout, value: 'exit'),
  ]);
  if (picked == null) return;
  switch (picked) {
    case 'update':
      await uuiCheckUpdate(anchorContext);
      break;
    case 'server':
      uuiOpenSettings(tab: 'Network');
      break;
    case 'shortcuts':
      uuiOpenKeyboardShortcuts(anchorContext);
      break;
    case 'exit':
      await uuiExitApp();
      break;
  }
}

/// Extra actions offered by the quick strip's "更多" tile and device rows.
Future<void> uuiShowQuickStripMore(
  BuildContext anchorContext,
  String id, {
  String peerPlatform = '',
}) async {
  final picked = await showUuiPopupAt<String>(anchorContext, [
    // RDP is a Windows feature and requires a Windows target ID; it also
    // shares the legacy `hide-tcp-tunneling-menu` gate (see peer_card.dart).
    if (id.isNotEmpty && canUseRdp(peerPlatform))
      UuiMenuItem(translate('RDP'),
          icon: Icons.desktop_windows_outlined, value: 'rdp'),
    if (id.isNotEmpty)
      UuiMenuItem(translate('WOL'),
          icon: Icons.power_settings_new_outlined, value: 'wol'),
    UuiMenuItem(translate('Always connect via relay'),
        icon: Icons.hub_outlined, value: 'relay'),
    if (id.isNotEmpty && canCreateDesktopShortcut())
      UuiMenuItem(translate('Create desktop shortcut'),
          icon: Icons.link_outlined, value: 'shortcut'),
  ]);
  if (picked == null) return;
  switch (picked) {
    case 'rdp':
      uuiConnect(anchorContext, id, isRDP: true);
      break;
    case 'wol':
      bind.mainWol(id: id);
      uuiToast(translate('Successful'));
      break;
    case 'relay':
      uuiConnect(anchorContext, id, forceRelay: true);
      break;
    case 'shortcut':
      bind.mainCreateShortcut(id: id);
      uuiToast(translate('Successful'));
      break;
  }
}
