import 'package:flutter/material.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/common/widgets/peer_platform_icon.dart';
import 'package:flutter_hbb/common/widgets/peers_view.dart';
import 'package:flutter_hbb/desktop/uui/actions.dart';
import 'package:flutter_hbb/desktop/uui/navigation.dart';
import 'package:flutter_hbb/desktop/uui/service_state.dart';
import 'package:flutter_hbb/desktop/uui/theme.dart';
import 'package:flutter_hbb/models/peer_model.dart';

import '../../../common.dart';
import '../../../models/ab_model.dart';
import '../../../models/platform_model.dart';

/// Sort modes for the "All devices" table.
enum _UuiPeerSort { name, status, id }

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
  _UuiPeerSort _sort = _UuiPeerSort.name;

  /// Peer sources backing every sidebar view; listened to so the device count
  /// in the header stays in sync with adds / removals / online changes.
  List<ChangeNotifier> get _peerModels => [
        gFFI.recentPeersModel,
        gFFI.favoritePeersModel,
        gFFI.lanPeersModel,
        gFFI.abModel.peersModel,
        gFFI.groupModel.peersModel,
      ];

  @override
  void initState() {
    super.initState();
    uuiLocalId.addListener(_onStateChanged);
    peerSearchTextController.addListener(_onStateChanged);
    for (final m in _peerModels) {
      m.addListener(_onStateChanged);
    }
    // Sync the filter with the shared peer-view state on entry.
    peerSearchText.value = peerSearchTextController.text;
    final current = peerSort.value;
    _sort = current == PeerSortType.status
        ? _UuiPeerSort.status
        : current == PeerSortType.remoteId
            ? _UuiPeerSort.id
            : _UuiPeerSort.name;
  }

  /// The reused peer views sort by the shared [peerSort] option, so mirror
  /// the pill selection there as well (otherwise sorting only affects the
  /// "All devices" table).
  void _applySortToPeerViews() {
    final v = _sort == _UuiPeerSort.status
        ? PeerSortType.status
        : _sort == _UuiPeerSort.id
            ? PeerSortType.remoteId
            : PeerSortType.remoteHost;
    if (peerSort.value != v) {
      peerSort.value = v;
    }
    bind.setLocalFlutterOption(k: kOptionPeerSorting, v: v);
  }

  @override
  void dispose() {
    uuiLocalId.removeListener(_onStateChanged);
    peerSearchTextController.removeListener(_onStateChanged);
    for (final m in _peerModels) {
      m.removeListener(_onStateChanged);
    }
    super.dispose();
  }

  void _onStateChanged() {
    if (mounted) setState(() {});
  }

  bool _isRemotePeer(Peer peer) => !uuiIsLocalPeer(peer.id);

  bool _matchesQuery(Peer peer) {
    final query = peerSearchTextController.text.trim().toLowerCase();
    if (query.isEmpty) return true;
    return '${peer.alias} ${peer.hostname} ${peer.username} ${peer.id} ${peer.tags.join(' ')}'
        .toLowerCase()
        .contains(query);
  }

  String _peerName(Peer peer) => peer.alias.isNotEmpty
      ? peer.alias
      : peer.hostname.isNotEmpty
          ? peer.hostname
          : peer.getId();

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

  Future<void> _showSortMenu(BuildContext anchorContext) async {
    final picked = await showUuiPopupAt<_UuiPeerSort>(anchorContext, [
      UuiMenuItem(translate('Name'),
          value: _UuiPeerSort.name, icon: Icons.sort_by_alpha_rounded),
      UuiMenuItem(translate('Status'),
          value: _UuiPeerSort.status, icon: Icons.circle_outlined),
      UuiMenuItem(translate('ID'),
          value: _UuiPeerSort.id, icon: Icons.tag_rounded),
    ]);
    if (picked == null || picked == _sort) return;
    setState(() => _sort = picked);
    _applySortToPeerViews();
  }

  String _sortLabel() {
    switch (_sort) {
      case _UuiPeerSort.name:
        return translate('Name');
      case _UuiPeerSort.status:
        return translate('Status');
      case _UuiPeerSort.id:
        return translate('ID');
    }
  }

  void _sortPeers(List<Peer> peers) {
    switch (_sort) {
      case _UuiPeerSort.name:
        peers.sort((a, b) => _peerName(a)
            .toLowerCase()
            .compareTo(_peerName(b).toLowerCase()));
        break;
      case _UuiPeerSort.status:
        peers.sort((a, b) {
          if (a.online == b.online) {
            return _peerName(a)
                .toLowerCase()
                .compareTo(_peerName(b).toLowerCase());
          }
          return a.online ? -1 : 1;
        });
        break;
      case _UuiPeerSort.id:
        peers.sort((a, b) => a.getId().compareTo(b.getId()));
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = UuiTheme.of(context);
    // Compute the filtered + sorted peer list once per build instead of once
    // for the counter and again inside the "All devices" table.
    final peers = _viewPeers();
    return Padding(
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
                    Text('· ${peers.length} ${translate('devices')}',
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
                        onChanged: (v) => peerSearchText.value = v,
                        decoration: uuiInputDecoration(
                          context,
                          hintText: translate('Search ID / name / tag'),
                        ),
                        style: uuiInputTextStyle(context),
                      ),
                    ),
                    UuiPill('↻ ${translate('Refresh')}', onTap: _refresh),
                    Builder(
                      builder: (btnCtx) => UuiPill(
                        '⇅ ${translate('Sort')}: ${_sortLabel()}',
                        onTap: () => _showSortMenu(btnCtx),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Expanded(child: _buildListView(peers)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildListView(List<Peer> peers) {
    // embedded: false so the peer views own a lazy, virtualized ListView
    // (embedded: true used shrinkWrap + non-scrollable physics inside the
    // page's scroll view, building every card up front).
    switch (widget.view) {
      case UuiDesktopView.recent:
        return RecentPeersView(embedded: false, peerFilter: _isRemotePeer);
      case UuiDesktopView.favorites:
        return FavoritePeersView(embedded: false, peerFilter: _isRemotePeer);
      case UuiDesktopView.discovered:
        return DiscoveredPeersView(embedded: false, peerFilter: _isRemotePeer);
      case UuiDesktopView.addressBook:
        return AddressBookPeersView(
            embedded: false, peerFilter: _isRemotePeer);
      case UuiDesktopView.accessible:
        return MyGroupPeerView(embedded: false, peerFilter: _isRemotePeer);
      case UuiDesktopView.allDevices:
        return _allDevicesTable(peers);
      default:
        return RecentPeersView(embedded: false, peerFilter: _isRemotePeer);
    }
  }

  /// Peers belonging to the current sidebar view (remote peers only, matching
  /// the search box).
  List<Peer> _viewPeers() {
    final List<Peer> source;
    switch (widget.view) {
      case UuiDesktopView.recent:
        source = gFFI.recentPeersModel.peers;
        break;
      case UuiDesktopView.favorites:
        source = gFFI.favoritePeersModel.peers;
        break;
      case UuiDesktopView.discovered:
        source = gFFI.lanPeersModel.peers;
        break;
      case UuiDesktopView.addressBook:
        source = gFFI.abModel.peersModel.peers;
        break;
      case UuiDesktopView.accessible:
        source = gFFI.groupModel.peersModel.peers;
        break;
      default:
        return _allPeers();
    }
    final seen = <String>{};
    final result = <Peer>[];
    for (final peer in source) {
      if (peer.id.isEmpty || seen.contains(peer.id)) continue;
      if (!_isRemotePeer(peer) || !_matchesQuery(peer)) continue;
      seen.add(peer.id);
      result.add(peer);
    }
    _sortPeers(result);
    return result;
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
        if (!_isRemotePeer(peer) || !_matchesQuery(peer)) continue;
        seen.add(peer.id);
        result.add(peer);
      }
    }
    _sortPeers(result);
    return result;
  }

  Widget _allDevicesTable(List<Peer> peers) {
    final theme = UuiTheme.of(context);
    if (peers.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Center(
          child: Text(translate('No devices'),
              style: TextStyle(fontSize: 12, color: theme.muted)),
        ),
      );
    }
    return ListView.builder(
      padding: EdgeInsets.zero,
      itemCount: peers.length,
      itemBuilder: (context, index) {
        final peer = peers[index];
        return Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: theme.border))),
          child: Row(
            children: [
              Icon(uuiPlatformIcon(peer.platform),
                  size: 18, color: peer.online ? theme.accent : theme.muted),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_peerName(peer),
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
              Builder(
                builder: (btnCtx) => Tooltip(
                  message: translate('More'),
                  child: InkWell(
                    onTap: () => uuiShowQuickStripMore(btnCtx, peer.id,
                        peerPlatform: peer.platform),
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child:
                          Icon(Icons.more_vert, size: 16, color: theme.muted),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
