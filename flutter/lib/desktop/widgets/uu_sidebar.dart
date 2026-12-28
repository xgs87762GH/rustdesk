import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/models/ab_model.dart';
import 'package:flutter_hbb/models/peer_model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';

/// Bumped when the user taps "Start assist" in the sidebar; the connection
/// page listens to this and focuses the remote ID input.
final ValueNotifier<int> uuFocusRemoteIdRequest = ValueNotifier<int>(0);

/// Which main content view the sidebar wants the connection page to show.
enum UuMainView { home, local, list }

/// Sidebar-driven main view (home device preview / assist local view / device
/// list). The connection page listens to this and switches its layout.
final ValueNotifier<UuMainView> uuMainView = ValueNotifier(UuMainView.home);

enum UuSidebarSection { home, settings }

/// Palette shared by the UU Remote style sidebar and settings page.
class UuPalette {
  final Color sidebarBg;
  final Color panelBg;
  final Color border;
  final Color text;
  final Color secondary;
  final Color hover;
  final Color selected;
  final Color accent;
  final Color switchOff;

  const UuPalette({
    required this.sidebarBg,
    required this.panelBg,
    required this.border,
    required this.text,
    required this.secondary,
    required this.hover,
    required this.selected,
    required this.accent,
    required this.switchOff,
  });

  static const accentColor = Color(0xFF2B6FF7);

  static UuPalette of(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (dark) {
      return const UuPalette(
        sidebarBg: Color(0xFF1B1D22),
        panelBg: Color(0xFF23262C),
        border: Color(0xFF32363E),
        text: Color(0xFFE8EAED),
        secondary: Color(0xFF8A9099),
        hover: Color(0x14FFFFFF),
        selected: Color(0x1FFFFFFF),
        accent: accentColor,
        switchOff: Color(0xFF4A4F58),
      );
    }
    return const UuPalette(
      sidebarBg: Color(0xFFF6F7F9),
      panelBg: Colors.white,
      border: Color(0xFFE8EAEE),
      text: Color(0xFF1A1D23),
      secondary: Color(0xFF8A9099),
      hover: Color(0xFFEDEFF3),
      selected: Color(0xFFE7EAEF),
      accent: accentColor,
      switchOff: Color(0xFFD9DCE2),
    );
  }
}

class UuSidebar extends StatefulWidget {
  final UuSidebarSection section;

  /// Called when the "Settings" tile is tapped. Defaults to opening the
  /// settings tab.
  final VoidCallback? onSettingsTap;

  const UuSidebar({
    Key? key,
    this.section = UuSidebarSection.home,
    this.onSettingsTap,
  }) : super(key: key);

  @override
  State<UuSidebar> createState() => _UuSidebarState();
}

class _UuSidebarState extends State<UuSidebar> {
  bool _devicesExpanded = true;
  bool _assistExpanded = true;

  bool get _isSettings => widget.section == UuSidebarSection.settings;

  void _goHome() {
    try {
      Get.find<DesktopTabController>().jumpToByKey(kTabLabelHomePage);
    } catch (_) {}
  }

  void _selectTab(int index) {
    final model = gFFI.peerTabModel;
    if (model.currentTab != index) {
      model.setCurrentTabCachedPeers([]);
    }
    model.setCurrentTab(index);
    bind.setLocalFlutterOption(k: kOptionPeerTabIndex, v: index.toString());
    if (index == 3) {
      gFFI.abModel.pullAb(force: ForcePullAb.listAndCurrent, quiet: false);
    } else if (index == 4) {
      gFFI.groupModel.pull(force: true);
    }
  }

  void _openPeer(Peer peer) {
    final isFavorite =
        gFFI.favoritePeersModel.peers.any((p) => p.id == peer.id);
    _selectTab(isFavorite ? 1 : 0);
    gFFI.peerTabModel.selectSingle(peer);
    uuMainView.value = UuMainView.home;
    _goHome();
  }

  void _openListTab(int tab) {
    _selectTab(tab);
    gFFI.peerTabModel.clearSelection();
    uuMainView.value = UuMainView.list;
    _goHome();
  }

  void _openAllDevices() {
    _openListTab(0);
  }

  void _startAssist() {
    _selectTab(0);
    gFFI.peerTabModel.clearSelection();
    uuMainView.value = UuMainView.local;
    _goHome();
    uuFocusRemoteIdRequest.value++;
  }

  void _openFavorites() {
    _openListTab(1);
  }

  void _openRecent() {
    _openListTab(0);
  }

  void _openDiscovered() {
    _openListTab(2);
  }

  void _openAddressBook() {
    _openListTab(3);
  }

  void _openAccessibleDevices() {
    _openListTab(4);
  }

  void _openSettings() {
    if (_isSettings) return;
    if (widget.onSettingsTap != null) {
      widget.onSettingsTap!();
    } else {
      // The first tab is "Account" (UU prototype), so opening settings from
      // the sidebar defaults to the Account tab.
      final firstTab = DesktopSettingPage.tabKeys.isEmpty
          ? SettingsTabKey.general
          : DesktopSettingPage.tabKeys.first;
      DesktopSettingPage.switch2page(firstTab);
    }
  }

  int _deviceCount() {
    final seen = <String>{};
    for (final source in [
      gFFI.recentPeersModel.peers,
      gFFI.favoritePeersModel.peers,
      gFFI.lanPeersModel.peers,
      gFFI.abModel.peersModel.peers,
      gFFI.groupModel.peersModel.peers,
    ]) {
      for (final p in source) {
        if (p.id.isNotEmpty) seen.add(p.id);
      }
    }
    return seen.length;
  }

  List<Peer> _visiblePeers() {
    final result = <Peer>[];
    final seen = <String>{};
    final localId = gFFI.serverModel.serverId.text.replaceAll(' ', '');
    for (final source in [
      gFFI.favoritePeersModel.peers,
      gFFI.recentPeersModel.peers,
    ]) {
      for (final peer in source) {
        if (peer.id.isEmpty || seen.contains(peer.id)) continue;
        if (localId.isNotEmpty && peer.id.replaceAll(' ', '') == localId) {
          continue;
        }
        seen.add(peer.id);
        result.add(peer);
      }
    }
    if (result.length > 6) {
      return result.sublist(0, 6);
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final palette = UuPalette.of(context);
    return ChangeNotifierProvider.value(
      value: gFFI.serverModel,
      child: Container(
        width: 196,
        color: palette.sidebarBg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildBrand(palette),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildSectionHeader(
                      palette,
                      label: translate('My Devices'),
                      expanded: _devicesExpanded,
                      onTap: () =>
                          setState(() => _devicesExpanded = !_devicesExpanded),
                    ),
                    if (_devicesExpanded) ...[
                      _buildRemoteDeviceTiles(palette),
                    ],
                    _buildAllDevicesTile(palette),
                    const SizedBox(height: 14),
                    _buildSectionHeader(
                      palette,
                      label: translate('Start assist'),
                      expanded: _assistExpanded,
                      onTap: () =>
                          setState(() => _assistExpanded = !_assistExpanded),
                    ),
                    if (_assistExpanded) ...[
                      _buildAssistTile(
                        palette,
                        icon: Icons.grid_view_rounded,
                        label: translate('Start assist'),
                        onTap: _startAssist,
                      ),
                      _buildAssistTile(
                        palette,
                        icon: Icons.history_rounded,
                        label: translate('Recent sessions'),
                        onTap: _openRecent,
                      ),
                      _buildAssistTile(
                        palette,
                        icon: Icons.bookmark_rounded,
                        label: translate('Favorite devices'),
                        onTap: _openFavorites,
                      ),
                      _buildAssistTile(
                        palette,
                        icon: Icons.explore_rounded,
                        label: translate('Discovered'),
                        onTap: _openDiscovered,
                      ),
                      _buildAssistTile(
                        palette,
                        icon: Icons.import_contacts_rounded,
                        label: translate('Address book'),
                        onTap: _openAddressBook,
                      ),
                      _buildAssistTile(
                        palette,
                        icon: Icons.group_rounded,
                        label: translate('Accessible devices'),
                        onTap: _openAccessibleDevices,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
              child: _buildSettingsTile(palette),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBrand(UuPalette palette) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 18, 12, 12),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: palette.accent,
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: const Text(
              'R',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'RustDesk',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: palette.text,
                  ),
                ),
                Text(
                  translate('Remote control'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: palette.secondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(
    UuPalette palette, {
    required String label,
    required bool expanded,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      hoverColor: palette.hover,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 12, 6),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: palette.text.withOpacity(0.85),
                ),
              ),
            ),
            Icon(
              expanded
                  ? Icons.keyboard_arrow_up_rounded
                  : Icons.keyboard_arrow_down_rounded,
              size: 18,
              color: palette.secondary,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLocalDeviceTile(UuPalette palette) {
    String name = '';
    try {
      name = Platform.localHostname;
    } catch (_) {}
    if (name.isEmpty) name = translate('This device');
    return _buildDeviceTile(
      palette,
      name: name,
      platform: _currentPlatform(),
      online: true,
      selected: false,
      leadingDot: true,
      onTap: _openAllDevices,
    );
  }

  String _currentPlatform() {
    if (isWindows) return kPeerPlatformWindows;
    if (isMacOS) return kPeerPlatformMacOS;
    if (isLinux) return kPeerPlatformLinux;
    if (isAndroid) return kPeerPlatformAndroid;
    return '';
  }

  Widget _buildRemoteDeviceTiles(UuPalette palette) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        gFFI.favoritePeersModel,
        gFFI.recentPeersModel,
        gFFI.peerTabModel,
      ]),
      builder: (context, _) {
        final peers = _visiblePeers();
        if (peers.isEmpty) return const SizedBox.shrink();
        final selectedIds =
            gFFI.peerTabModel.selectedPeers.map((e) => e.id).toSet();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: peers.map((peer) {
            final name = _peerName(peer);
            return _buildDeviceTile(
              palette,
              name: name,
              platform: peer.platform,
              online: peer.online,
              selected: selectedIds.contains(peer.id),
              onTap: () => _openPeer(peer),
            );
          }).toList(),
        );
      },
    );
  }

  String _peerName(Peer peer) {
    final candidates = [peer.alias, peer.hostname, peer.username, peer.getId()];
    for (final candidate in candidates) {
      if (candidate.trim().isNotEmpty) return candidate;
    }
    return peer.getId();
  }

  Widget _buildDeviceTile(
    UuPalette palette, {
    required String name,
    required String platform,
    required bool online,
    required bool selected,
    required VoidCallback onTap,
    bool leadingDot = false,
  }) {
    final iconColor = online ? palette.accent : palette.secondary;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
      child: Material(
        color: selected ? palette.selected : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          hoverColor: palette.hover,
          onTap: onTap,
          child: Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                SizedBox(
                  width: 26,
                  child: leadingDot
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: online
                                    ? const Color(0xFF35C48B)
                                    : palette.secondary,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 4),
                            _platformIcon(platform, iconColor, 14),
                          ],
                        )
                      : _platformIcon(platform, iconColor, 18),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: selected ? palette.accent : palette.text,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _platformIcon(String platform, Color color, double size) {
    IconData icon;
    switch (platform) {
      case kPeerPlatformWindows:
        icon = Icons.desktop_windows_rounded;
        break;
      case kPeerPlatformMacOS:
        icon = Icons.apple;
        break;
      case kPeerPlatformLinux:
        icon = Icons.computer_rounded;
        break;
      case kPeerPlatformAndroid:
        icon = Icons.android_rounded;
        break;
      case 'iOS':
        icon = Icons.phone_iphone_rounded;
        break;
      default:
        icon = Icons.desktop_windows_rounded;
    }
    return Icon(icon, size: size, color: color);
  }

  Widget _buildAllDevicesTile(UuPalette palette) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        gFFI.recentPeersModel,
        gFFI.favoritePeersModel,
        gFFI.lanPeersModel,
      ]),
      builder: (context, _) => _buildAssistTile(
        palette,
        icon: Icons.grid_view_rounded,
        label: translate('All devices'),
        trailing: '${_deviceCount()}',
        onTap: _openAllDevices,
        iconColor: palette.accent,
      ),
    );
  }

  Widget _buildAssistTile(
    UuPalette palette, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color? iconColor,
    String? trailing,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        hoverColor: palette.hover,
        onTap: onTap,
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            children: [
              Icon(icon, size: 18, color: iconColor ?? palette.accent),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, color: palette.text),
                ),
              ),
              if (trailing != null)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Text(
                    trailing,
                    style: TextStyle(fontSize: 12, color: palette.secondary),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSettingsTile(UuPalette palette) {
    final selected = _isSettings;
    return Material(
      color: selected ? palette.selected : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        hoverColor: palette.hover,
        onTap: _openSettings,
        child: Container(
          height: 44,
          child: Row(
            children: [
              Container(
                width: 3,
                height: 18,
                decoration: BoxDecoration(
                  color: selected ? palette.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 11),
              Icon(
                selected ? Icons.settings : Icons.settings_outlined,
                size: 19,
                color: selected ? palette.accent : palette.text.withOpacity(0.8),
              ),
              const SizedBox(width: 10),
              Text(
                translate('Settings'),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected ? palette.text : palette.text.withOpacity(0.9),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
