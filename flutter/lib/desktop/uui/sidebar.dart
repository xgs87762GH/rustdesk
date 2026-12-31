import 'package:flutter/material.dart';
import 'package:flutter_hbb/common/widgets/peer_platform_icon.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/uui/navigation.dart';
import 'package:flutter_hbb/desktop/uui/service_state.dart';
import 'package:flutter_hbb/desktop/uui/theme.dart';
import 'package:flutter_hbb/models/ab_model.dart';
import 'package:flutter_hbb/models/peer_model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:provider/provider.dart';

import '../../common.dart';

/// Fixed 196px desktop sidebar. Two collapsible groups ("我的设备" / "开始协助")
/// plus a pinned "设置" footer.
///
/// IMPORTANT: This sidebar is ALWAYS present at full width on desktop. It must
/// never collapse into an icon rail or a bottom navigation bar — those are
/// mobile patterns and must not leak into the desktop UI.
///
/// The only exception is `incoming-only` deployments (`--conn-type incoming`):
/// such clients are not allowed to initiate any outgoing connection, so the
/// remote-device groups are hidden and only the local-info ("Start assist") and
/// settings entries remain.
class UuiSidebar extends StatefulWidget {
  final bool incomingOnly;

  const UuiSidebar({Key? key, this.incomingOnly = false}) : super(key: key);

  @override
  State<UuiSidebar> createState() => _UuiSidebarState();
}

class _UuiSidebarState extends State<UuiSidebar> {
  bool _devicesExpanded = true;
  bool _assistExpanded = true;

  @override
  void initState() {
    super.initState();
    uuiLocalId.addListener(_onLocalIdChanged);
  }

  @override
  void dispose() {
    uuiLocalId.removeListener(_onLocalIdChanged);
    super.dispose();
  }

  void _onLocalIdChanged() {
    if (mounted) setState(() {});
  }

  void _navigate(UuiDesktopView view) {
    // A sidebar entry can only be clicked when it is visible, but guard the
    // peer-tab sync as well: forcing `setCurrentTab` to a disabled / hidden
    // tab (e.g. Address book with account disabled, Discovered with
    // discovery disabled) would desync the legacy peer views from the tab
    // model.
    final tabIndex = _tabIndexFor(view);
    if (tabIndex != null && !_tabVisible(tabIndex)) return;
    if (view == UuiDesktopView.home) {
      uuiFeaturedPeerId.value = '';
    }
    if (view == UuiDesktopView.settings) {
      // Entering settings from the sidebar always lands on the default tab;
      // deep links (uuiOpenSettings) set the request explicitly.
      uuiSettingsTabRequest.value = '';
    }
    uuiDesktopView.value = view;
    if (view == UuiDesktopView.assist) {
      uuiFocusRemoteId.value++;
    }
    // Sync the underlying peer tab model so the existing device list / AB
    // pull logic remains consistent with the sidebar selection.
    if (tabIndex != null) {
      final model = gFFI.peerTabModel;
      if (model.currentTab != tabIndex) {
        model.setCurrentTabCachedPeers([]);
      }
      model.setCurrentTab(tabIndex);
      bind.setLocalFlutterOption(
          k: kOptionPeerTabIndex, v: tabIndex.toString());
      if (tabIndex == 3) {
        gFFI.abModel.pullAb(force: ForcePullAb.listAndCurrent, quiet: false);
      } else if (tabIndex == 4) {
        gFFI.groupModel.pull(force: true);
      }
    }
  }

  /// Whether the legacy peer tab at [index] exists for this build / account /
  /// local visibility setting (`isDisableAb`, `isDisableGroupPanel`,
  /// `isDisableAccount`, `disable-discovery-panel`, user-hidden tabs).
  bool _tabVisible(int index) {
    final visible = gFFI.peerTabModel.isVisibleEnabled;
    return index >= 0 && index < visible.length && visible[index];
  }

  int? _tabIndexFor(UuiDesktopView view) {
    switch (view) {
      case UuiDesktopView.recent:
        return 0;
      case UuiDesktopView.favorites:
        return 1;
      case UuiDesktopView.discovered:
        return 2;
      case UuiDesktopView.addressBook:
        return 3;
      case UuiDesktopView.accessible:
        return 4;
      default:
        // "All devices" is an aggregated view, not a peer tab: syncing it to
        // tab 0 would clobber the persisted recent-tab index.
        return null;
    }
  }

  void _openPeer(Peer peer) {
    uuiFeaturedPeerId.value = peer.id;
    final isFav = gFFI.favoritePeersModel.peers.any((p) => p.id == peer.id);
    gFFI.peerTabModel.setCurrentTabCachedPeers([]);
    gFFI.peerTabModel.setCurrentTab(isFav ? 1 : 0);
    gFFI.peerTabModel.selectSingle(peer);
    uuiDesktopView.value = UuiDesktopView.home;
  }

  @override
  Widget build(BuildContext context) {
    final theme = UuiTheme.of(context);
    return ChangeNotifierProvider.value(
      value: gFFI.serverModel,
      child: Container(
        width: 196,
        color: theme.sidebarBg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _brand(theme),
            Expanded(
              child: ValueListenableBuilder<UuiDesktopView>(
                valueListenable: uuiDesktopView,
                builder: (context, rawView, _) {
                  // Incoming-only clients cannot start outgoing sessions, so the
                  // local-info view acts as their home page.
                  final current = widget.incomingOnly &&
                          rawView != UuiDesktopView.settings
                      ? UuiDesktopView.assist
                      : rawView;
                  return SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!widget.incomingOnly)
                          _tile(
                            theme,
                            icon: current == UuiDesktopView.home
                                ? Icons.home_rounded
                                : Icons.home_outlined,
                            label: translate('Home'),
                            selected: current == UuiDesktopView.home,
                            grayIcon: current != UuiDesktopView.home,
                            onTap: () => _navigate(UuiDesktopView.home),
                          ),
                        if (!widget.incomingOnly) ...[
                          _sectionHeader(
                            theme,
                            translate('My Devices'),
                            expanded: _devicesExpanded,
                            onTap: () => setState(
                                () => _devicesExpanded = !_devicesExpanded),
                          ),
                          if (_devicesExpanded) ...[
                            _remoteDeviceTiles(theme, current),
                            // Keep the "All devices" badge live: the sidebar
                            // itself only rebuilds on view / local-ID changes.
                            AnimatedBuilder(
                              animation: Listenable.merge([
                                gFFI.recentPeersModel,
                                gFFI.favoritePeersModel,
                                gFFI.lanPeersModel,
                                gFFI.abModel.peersModel,
                                gFFI.groupModel.peersModel,
                              ]),
                              builder: (context, _) => _tile(
                                theme,
                                icon: Icons.grid_view_rounded,
                                label: translate('All devices'),
                                trailing: '${_deviceCount()}',
                                selected: current == UuiDesktopView.allDevices,
                                onTap: () =>
                                    _navigate(UuiDesktopView.allDevices),
                              ),
                            ),
                          ],
                          const Padding(
                            padding: EdgeInsets.symmetric(
                                horizontal: 14, vertical: 8),
                            child: Divider(height: 1),
                          ),
                        ],
                        if (!widget.incomingOnly)
                          _sectionHeader(
                            theme,
                            translate('Start assist'),
                            expanded: _assistExpanded,
                            onTap: () => setState(
                                () => _assistExpanded = !_assistExpanded),
                          ),
                        if (!widget.incomingOnly || _assistExpanded) ...[
                          _tile(
                            theme,
                            icon: Icons.grid_view_rounded,
                            label: translate('Start assist'),
                            selected: current == UuiDesktopView.assist,
                            onTap: () => _navigate(UuiDesktopView.assist),
                          ),
                          if (!widget.incomingOnly) ...[
                            if (_tabVisible(0))
                              _tile(
                                theme,
                                icon: Icons.history_rounded,
                                label: translate('Recent sessions'),
                                selected: current == UuiDesktopView.recent,
                                onTap: () => _navigate(UuiDesktopView.recent),
                                grayIcon: true,
                              ),
                            if (_tabVisible(1))
                              _tile(
                                theme,
                                icon: Icons.bookmark_rounded,
                                label: translate('Favorite devices'),
                                selected: current == UuiDesktopView.favorites,
                                onTap: () =>
                                    _navigate(UuiDesktopView.favorites),
                                grayIcon: true,
                              ),
                            if (_tabVisible(2))
                              _tile(
                                theme,
                                icon: Icons.explore_rounded,
                                label: translate('Discovered'),
                                selected: current == UuiDesktopView.discovered,
                                onTap: () =>
                                    _navigate(UuiDesktopView.discovered),
                                grayIcon: true,
                              ),
                            if (_tabVisible(3))
                              _tile(
                                theme,
                                icon: Icons.import_contacts_rounded,
                                label: translate('Address book'),
                                selected:
                                    current == UuiDesktopView.addressBook,
                                onTap: () =>
                                    _navigate(UuiDesktopView.addressBook),
                                grayIcon: true,
                              ),
                            if (_tabVisible(4))
                              _tile(
                                theme,
                                icon: Icons.group_rounded,
                                label: translate('Accessible devices'),
                                selected: current == UuiDesktopView.accessible,
                                onTap: () =>
                                    _navigate(UuiDesktopView.accessible),
                                grayIcon: true,
                              ),
                          ],
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
              child: ValueListenableBuilder<UuiDesktopView>(
                valueListenable: uuiDesktopView,
                builder: (context, current, _) => _tile(
                  theme,
                  icon: current == UuiDesktopView.settings
                      ? Icons.settings
                      : Icons.settings_outlined,
                  label: translate('Settings'),
                  selected: current == UuiDesktopView.settings,
                  grayIcon: current != UuiDesktopView.settings,
                  height: 44,
                  onTap: () => _navigate(UuiDesktopView.settings),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _brand(UuiTheme theme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 8),
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: theme.accent,
              borderRadius: BorderRadius.circular(7),
            ),
            alignment: Alignment.center,
            child: const Text('R',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('RustDesk',
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: theme.text)),
                Text(translate('Remote control'),
                    style: TextStyle(fontSize: 10, color: theme.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionHeader(UuiTheme theme, String label,
      {required bool expanded, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      hoverColor: theme.hover,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 12, 5),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: theme.secondary),
              ),
            ),
            Icon(
              expanded
                  ? Icons.keyboard_arrow_down_rounded
                  : Icons.keyboard_arrow_left_rounded,
              size: 14,
              color: theme.muted,
            ),
          ],
        ),
      ),
    );
  }

  Widget _remoteDeviceTiles(UuiTheme theme, UuiDesktopView current) {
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
            final selected = selectedIds.contains(peer.id) &&
                uuiDesktopView.value == UuiDesktopView.home;
            return _deviceTile(
              theme,
              name: _peerName(peer),
              platform: peer.platform,
              online: peer.online,
              selected: selected,
              onTap: () => _openPeer(peer),
            );
          }).toList(),
        );
      },
    );
  }

  List<Peer> _visiblePeers() {
    final result = <Peer>[];
    final seen = <String>{};
    for (final source in [
      gFFI.favoritePeersModel.peers,
      gFFI.recentPeersModel.peers,
    ]) {
      for (final peer in source) {
        if (peer.id.isEmpty || seen.contains(peer.id)) continue;
        if (uuiIsLocalPeer(peer.id)) continue;
        seen.add(peer.id);
        result.add(peer);
      }
    }
    return result.length > 6 ? result.sublist(0, 6) : result;
  }

  String _peerName(Peer peer) {
    for (final c in [peer.alias, peer.hostname, peer.username, peer.getId()]) {
      if (c.trim().isNotEmpty) return c;
    }
    return peer.getId();
  }

  /// Device count across every peer source, excluding this machine.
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
        if (p.id.isNotEmpty && !uuiIsLocalPeer(p.id)) seen.add(p.id);
      }
    }
    return seen.length;
  }

  Widget _deviceTile(
    UuiTheme theme, {
    required String name,
    required String platform,
    required bool online,
    required bool selected,
    required VoidCallback onTap,
    bool leadingDot = false,
  }) {
    final iconColor = online ? theme.accent : theme.muted;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
      child: Material(
        color: selected ? theme.accentSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(7),
        child: InkWell(
          borderRadius: BorderRadius.circular(7),
          hoverColor: theme.hover,
          onTap: onTap,
          child: Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                SizedBox(
                  width: 24,
                  child: leadingDot
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: online ? theme.green : theme.muted,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 4),
                            _platformIcon(platform, iconColor, 12),
                          ],
                        )
                      : _platformIcon(platform, iconColor, 15),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: selected ? theme.accent : theme.text,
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
    return Icon(uuiPlatformIcon(platform), size: size, color: color);
  }

  Widget _tile(
    UuiTheme theme, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool selected = false,
    bool grayIcon = false,
    String? trailing,
    double height = 34,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
      child: Material(
        color: selected ? theme.accentSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(7),
        child: InkWell(
          borderRadius: BorderRadius.circular(7),
          hoverColor: theme.hover,
          onTap: onTap,
          child: Container(
            height: height,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                Icon(icon,
                    size: 16,
                    color: selected
                        ? theme.accent
                        : grayIcon
                            ? theme.muted
                            : theme.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: selected ? theme.accent : theme.text,
                    ),
                  ),
                ),
                if (trailing != null)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: theme.hover,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(trailing,
                        style: TextStyle(fontSize: 10, color: theme.muted)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
