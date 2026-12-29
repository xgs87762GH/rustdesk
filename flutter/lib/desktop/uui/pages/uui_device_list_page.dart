import 'package:flutter/material.dart';
import 'package:flutter_hbb/common/widgets/peers_view.dart';
import 'package:flutter_hbb/desktop/uui/actions.dart';
import 'package:flutter_hbb/desktop/uui/navigation.dart';
import 'package:flutter_hbb/desktop/uui/service_state.dart';
import 'package:flutter_hbb/desktop/uui/theme.dart';
import 'package:flutter_hbb/models/peer_model.dart';

import '../../../common.dart';
import '../../../models/ab_model.dart';
import '../../../models/platform_model.dart';

/// Device list views driven by the desktop sidebar (recent / favorites /
/// discovered / address book / accessible / all devices).
///
/// Core peer cards from [peers_view.dart] are reused so every device action
/// (connect, file transfer, camera, terminal, TCP tunnel, RDP, WOL, rename,
/// favorite, tags, delete, etc.) stays intact; only the surrounding chrome
/// and list header are UU-styled.
class UuiDeviceListPage extends StatefulWidget {
  final UuiDesktopView view;

  const UuiDeviceListPage({Key? key, required this.view}) : super(key: key);

  @override
  State<UuiDeviceListPage> createState() => _UuiDeviceListPageState();
}

class _UuiDeviceListPageState extends State<UuiDeviceListPage> {
  @override
  void initState() {
    super.initState();
    uuiLocalId.addListener(_onStateChanged);
    peerSearchTextController.addListener(_onStateChanged);
  }

  @override
  void dispose() {
    uuiLocalId.removeListener(_onStateChanged);
    peerSearchTextController.removeListener(_onStateChanged);
    super.dispose();
  }

  void _onStateChanged() {
    if (mounted) setState(() {});
  }

  bool _isRemotePeer(Peer peer) => !uuiIsLocalPeer(peer.id);

  String _title() {
    switch (widget.view) {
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
      default:
        return translate('My Devices');
    }
  }

  void _refresh() {
    switch (widget.view) {
      case UuiDesktopView.recent:
        bind.mainLoadRecentPeers();
        break;
      case UuiDesktopView.favorites:
        bind.mainLoadFavPeers();
        break;
      case UuiDesktopView.discovered:
        bind.mainLoadLanPeers();
        bind.mainDiscover();
        break;
      case UuiDesktopView.addressBook:
        gFFI.abModel.pullAb(force: ForcePullAb.listAndCurrent, quiet: false);
        break;
      case UuiDesktopView.accessible:
        gFFI.groupModel.pull(force: true);
        break;
      default:
        bind.mainLoadRecentPeers();
        bind.mainLoadFavPeers();
        bind.mainLoadLanPeers();
        break;
    }
    uuiToast(translate('Refresh'));
  }

  @override
  Widget build(BuildContext context) {
    final theme = UuiTheme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: UuiCard(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(_title(),
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: theme.text)),
                    const SizedBox(width: 8),
                    Text('· ${_deviceCount()} ${translate('devices')}',
                        style: TextStyle(fontSize: 11, color: theme.muted)),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    SizedBox(
                      width: 280,
                      child: TextField(
                        controller: peerSearchTextController,
                        decoration: uuiInputDecoration(
                          context,
                          hintText: translate('Search ID / name / tag'),
                        ),
                        style: uuiInputTextStyle(context),
                      ),
                    ),
                    UuiPill('↻ ${translate('Refresh')}', onTap: _refresh),
                    UuiPill('⇅ ${translate('Sort')}', onTap: () {
                      uuiToast(translate('Sort'));
                    }),
                  ],
                ),
                const SizedBox(height: 14),
                _buildListView(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildListView() {
    switch (widget.view) {
      case UuiDesktopView.recent:
        return RecentPeersView(embedded: true, peerFilter: _isRemotePeer);
      case UuiDesktopView.favorites:
        return FavoritePeersView(embedded: true, peerFilter: _isRemotePeer);
      case UuiDesktopView.discovered:
        return DiscoveredPeersView(embedded: true, peerFilter: _isRemotePeer);
      case UuiDesktopView.addressBook:
        return AddressBookPeersView(embedded: true, peerFilter: _isRemotePeer);
      case UuiDesktopView.accessible:
        return MyGroupPeerView(embedded: true, peerFilter: _isRemotePeer);
      case UuiDesktopView.allDevices:
        return _allDevicesTable();
      default:
        return RecentPeersView(embedded: true, peerFilter: _isRemotePeer);
    }
  }

  List<Peer> _allPeers() {
    final result = <Peer>[];
    final seen = <String>{};
    for (final source in [
      gFFI.recentPeersModel.peers,
      gFFI.favoritePeersModel.peers,
      gFFI.lanPeersModel.peers,
      gFFI.abModel.peersModel.peers,
      gFFI.groupModel.peersModel.peers,
    ]) {
      for (final peer in source) {
        if (peer.id.isEmpty || seen.contains(peer.id)) continue;
        if (uuiIsLocalPeer(peer.id)) continue;
        seen.add(peer.id);
        result.add(peer);
      }
    }
    final query = peerSearchTextController.text.trim().toLowerCase();
    if (query.isEmpty) return result;
    return result
        .where((p) =>
            '${p.alias} ${p.hostname} ${p.username} ${p.id} ${p.tags.join(' ')}'
                .toLowerCase()
                .contains(query))
        .toList();
  }

  int _deviceCount() => _allPeers().length;

  Widget _allDevicesTable() {
    final theme = UuiTheme.of(context);
    final peers = _allPeers();
    if (peers.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Center(
          child: Text(translate('No devices'),
              style: TextStyle(fontSize: 12, color: theme.muted)),
        ),
      );
    }
    return Column(
      children: peers.map((peer) {
        final name = peer.alias.isNotEmpty
            ? peer.alias
            : peer.hostname.isNotEmpty
                ? peer.hostname
                : peer.getId();
        return Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: theme.border))),
          child: Row(
            children: [
              Icon(Icons.desktop_windows_outlined,
                  size: 18, color: peer.online ? theme.accent : theme.muted),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: theme.text)),
                    Text(peer.id,
                        style: TextStyle(fontSize: 10.5, color: theme.muted)),
                  ],
                ),
              ),
              UuiStatusTag(translate(peer.online ? 'Online' : 'Offline'),
                  online: peer.online),
              const SizedBox(width: 12),
              UuiButton(translate('Connect'),
                  primary: true,
                  small: true,
                  onPressed: () => uuiConnect(context, peer.id)),
              const SizedBox(width: 6),
              InkWell(
                onTap: () {
                  final box = context.findRenderObject() as RenderBox?;
                  final anchor =
                      box?.localToGlobal(Offset(box.size.width - 30, 60)) ??
                          Offset.zero;
                  uuiShowQuickStripMore(context, anchor, peer.id);
                },
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(Icons.more_vert, size: 16, color: theme.muted),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}
