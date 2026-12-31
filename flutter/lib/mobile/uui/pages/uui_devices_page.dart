import 'package:flutter/material.dart';
import 'package:flutter_hbb/common/formatter/id_formatter.dart';
import 'package:flutter_hbb/common/widgets/peer_platform_icon.dart';
import 'package:flutter_hbb/mobile/uui/navigation.dart';
import 'package:flutter_hbb/mobile/uui/theme.dart';
import 'package:flutter_hbb/models/peer_model.dart';

import '../../../common.dart';
import '../../pages/home_page.dart';
import '../../pages/scan_page.dart';
import 'uui_device_detail_page.dart';

enum _DeviceSort { online, name }

/// Mobile "可控设备" tab (plus "设备详情" sub-page), aligned to the mobile UU
/// prototype. Devices are grouped into online / offline, tappable to connect.
class UuiDevicesPage extends StatefulWidget implements PageShape {
  UuiDevicesPage({Key? key}) : super(key: key);

  @override
  final icon = const Icon(Icons.devices_rounded);

  @override
  final title = translate('Devices');

  @override
  final List<Widget> appBarActions = [];

  @override
  UuiMobileTab? get tabId => UuiMobileTab.devices;

  @override
  State<UuiDevicesPage> createState() => _UuiDevicesPageState();
}

class _UuiDevicesPageState extends State<UuiDevicesPage> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  _DeviceSort _sort = _DeviceSort.online;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Peer> _allPeers() {
    // [ServerModel.serverId] stores the *formatted* ID (e.g. "123 456 789"),
    // while [Peer.id] is always whitespace-free. Normalize both sides, or the
    // local machine never matches and shows up as one of its own devices.
    final localId = trimID(gFFI.serverModel.serverId.text);
    final seen = <String>{};
    final out = <Peer>[];
    for (final source in [
      gFFI.favoritePeersModel.peers,
      gFFI.recentPeersModel.peers,
      gFFI.lanPeersModel.peers,
      gFFI.abModel.peersModel.peers,
      gFFI.groupModel.peersModel.peers,
    ]) {
      for (final p in source) {
        if (p.id.isEmpty || seen.contains(p.id)) continue;
        // This device is never a remote target of itself.
        if (localId.isNotEmpty && trimID(p.id) == localId) continue;
        seen.add(p.id);
        out.add(p);
      }
    }
    return out;
  }

  List<Peer> _sortPeers(List<Peer> peers) {
    if (_sort != _DeviceSort.name) return peers;
    final sorted = [...peers];
    sorted.sort((a, b) =>
        uuiPeerName(a).toLowerCase().compareTo(uuiPeerName(b).toLowerCase()));
    return sorted;
  }

  Future<void> _scanPeer(BuildContext context) async {
    final id = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const ScanPage(peerMode: true)),
    );
    if (!mounted || id == null || id.isEmpty) return;
    connect(context, id);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String?>(
      valueListenable: uuiMobileDetailPeerId,
      builder: (context, detailId, _) {
        if (detailId != null && detailId.isNotEmpty) {
          return UuiDeviceDetailPage(peerId: detailId);
        }
        return _buildDevices(context);
      },
    );
  }

  Widget _buildDevices(BuildContext context) {
    final theme = UuiMobileTheme.of(context);
    return AnimatedBuilder(
      animation: Listenable.merge([
        gFFI.favoritePeersModel,
        gFFI.recentPeersModel,
        gFFI.lanPeersModel,
        gFFI.abModel.peersModel,
        gFFI.groupModel.peersModel,
        gFFI.serverModel,
      ]),
      builder: (context, _) {
        final all = _allPeers();
        final q = _query.trim().toLowerCase();
        final filtered = q.isEmpty
            ? all
            : all
                .where((p) => '${uuiPeerName(p)} ${p.id} ${p.tags.join(' ')}'
                    .toLowerCase()
                    .contains(q))
                .toList();
        final online =
            _sortPeers(filtered.where((p) => p.online).toList());
        final offline =
            _sortPeers(filtered.where((p) => !p.online).toList());
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: _buildHeader(context, theme)),
              const SliverToBoxAdapter(child: SizedBox(height: 10)),
              SliverToBoxAdapter(child: _buildSearchBar(theme)),
              const SliverToBoxAdapter(child: SizedBox(height: 14)),
              SliverToBoxAdapter(
                child: _sectionTitle(
                    theme, translate('Online devices'), online.length),
              ),
              if (online.isEmpty)
                SliverToBoxAdapter(
                    child: _emptyCard(
                        theme, translate('No matching online devices')))
              else
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, i) => _deviceCard(context, online[i]),
                    childCount: online.length,
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 10)),
              SliverToBoxAdapter(
                child: _sectionTitle(
                    theme, translate('Offline devices'), offline.length),
              ),
              if (offline.isEmpty)
                SliverToBoxAdapter(
                    child: _emptyCard(
                        theme, translate('No matching offline devices')))
              else
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, i) => _deviceCard(context, offline[i]),
                    childCount: offline.length,
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 14)),
              // 本机服务（被控端）仅 Android 可用，iOS 无服务页签也不提供被控。
              if (isAndroid)
                SliverToBoxAdapter(child: _serviceCard(context)),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHeader(BuildContext context, UuiMobileTheme theme) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(translate('Controlled devices'),
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: theme.text)),
              const SizedBox(height: 4),
              Text(translate('One-tap connect, devices grouped by account'),
                  style: TextStyle(fontSize: 12, color: theme.secondary)),
            ],
          ),
        ),
        IconButton(
          icon: Icon(Icons.qr_code_scanner_rounded, color: theme.secondary),
          onPressed: () => _scanPeer(context),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => _showAllDevicesMenu(context),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: theme.panel,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: theme.line),
              ),
              child: Text(translate('All devices'),
                  style: TextStyle(fontSize: 12, color: theme.secondary)),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSearchBar(UuiMobileTheme theme) {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: theme.panel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.line),
      ),
      child: Row(
        children: [
          Icon(Icons.search, size: 18, color: theme.muted),
          const SizedBox(width: 6),
          Expanded(
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: translate('Search device name or ID'),
                border: InputBorder.none,
                isDense: true,
              ),
              style: TextStyle(fontSize: 13, color: theme.text),
            ),
          ),
        ],
      ),
    );
  }

  void _showAllDevicesMenu(BuildContext context) {
    uuiMobileOptionSheet<String>(
      context,
      title: translate('All devices'),
      options: [
        UuiMobileOption(translate('Search ID / name'),
            icon: Icons.search, value: 'search'),
        UuiMobileOption(translate('Sort by name'),
            icon: Icons.sort_by_alpha, value: 'sort_name'),
        UuiMobileOption(translate('Sort by online status'),
            icon: Icons.wifi, value: 'sort_online'),
      ],
    ).then((picked) {
      if (!mounted || picked == null) return;
      if (picked == 'search') {
        _searchController.clear();
        setState(() => _query = '');
        FocusScope.of(context).unfocus();
      } else if (picked == 'sort_name') {
        setState(() => _sort = _DeviceSort.name);
      } else if (picked == 'sort_online') {
        setState(() => _sort = _DeviceSort.online);
      }
    });
  }

  Widget _sectionTitle(UuiMobileTheme theme, String title, int count) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: theme.text)),
          Text('$count', style: TextStyle(fontSize: 12, color: theme.muted)),
        ],
      ),
    );
  }

  Widget _emptyCard(UuiMobileTheme theme, String text) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(vertical: 16),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: theme.panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.line),
      ),
      child: Text(text, style: TextStyle(fontSize: 13, color: theme.muted)),
    );
  }

  Widget _deviceCard(BuildContext context, Peer p) {
    final theme = UuiMobileTheme.of(context);
    final name = uuiPeerName(p);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: UuiMobileCard(
        padding: const EdgeInsets.all(12),
        onTap: () => uuiMobileOpenPeerDetail(p),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: theme.accentSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(uuiPlatformIcon(p.platform),
                  color: theme.accent, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: theme.text)),
                      ),
                      if (p.online) ...[
                        const SizedBox(width: 6),
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                              color: theme.green, shape: BoxShape.circle),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(p.id,
                      style: TextStyle(fontSize: 12, color: theme.muted)),
                ],
              ),
            ),
            Icon(p.online ? Icons.chevron_right : Icons.wifi_off_rounded,
                color: theme.muted, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _serviceCard(BuildContext context) {
    final theme = UuiMobileTheme.of(context);
    final model = gFFI.serverModel;
    return AnimatedBuilder(
      animation: model,
      builder: (context, _) {
        String statusText;
        Color statusColor;
        if (!model.isStart) {
          statusText = translate('Service is not running');
          statusColor = theme.amber;
        } else if (model.connectStatus == 0) {
          statusText = translate('connecting_status');
          statusColor = theme.amber;
        } else if (model.connectStatus == -1) {
          statusText = translate('not_ready_status');
          statusColor = theme.amber;
        } else {
          statusText = translate('Ready');
          statusColor = theme.green;
        }
        final pending = model.clients
            .where((c) => !c.authorized && !c.disconnected)
            .length;
        return UuiMobileCard(
          padding: const EdgeInsets.all(14),
          onTap: () => uuiMobileGoTab(UuiMobileTab.service),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(translate('Local service'),
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: theme.text)),
                  const SizedBox(width: 6),
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                        color: statusColor, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 4),
                  Text(statusText,
                      style: TextStyle(fontSize: 12, color: statusColor)),
                  if (pending > 0) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(
                        color: theme.accentSoft,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text('$pending',
                          style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: theme.accent)),
                    ),
                  ],
                  const Spacer(),
                  Icon(Icons.chevron_right, size: 18, color: theme.muted),
                ],
              ),
              const SizedBox(height: 6),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: model.serverId,
                builder: (c, v, _) => ValueListenableBuilder<TextEditingValue>(
                  valueListenable: model.serverPasswd,
                  builder: (c, p, _) => Text(
                    'ID ${v.text} · ${translate('One-time Password')} ${p.text}',
                    style: TextStyle(fontSize: 12, color: theme.secondary),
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

/// Display name of a peer, preferring alias, hostname, username, then ID.
String uuiPeerName(Peer p) {
  for (final c in [p.alias, p.hostname, p.username, p.getId()]) {
    if (c.trim().isNotEmpty) return c;
  }
  return p.getId();
}

/// Opens the device detail sub-page inside the devices tab.
void uuiMobileOpenPeerDetail(Peer peer) {
  uuiMobileGoTab(UuiMobileTab.devices);
  uuiMobileDetailPeerId.value = peer.id;
}

/// Connect to [peer] using the shared FFI connection pipeline.
void uuiMobileConnect(
  BuildContext context,
  Peer peer, {
  bool isFileTransfer = false,
  bool isViewCamera = false,
  bool isTerminal = false,
}) {
  connect(
    context,
    peer.id,
    isFileTransfer: isFileTransfer,
    isViewCamera: isViewCamera,
    isTerminal: isTerminal,
    password: peer.password.trim().isEmpty ? null : peer.password,
  );
}

/// Navigates the mobile bottom navigation bar to [tab].
///
/// Only updates the shared [uuiMobileTab] notifier when the target tab actually
/// exists in the current deployment (e.g. the service tab is absent under
/// `outgoing-only`, the assist tab under `incoming-only`), so the notifier and
/// `HomePageState.selectedIndex` never disagree.
void uuiMobileGoTab(UuiMobileTab tab) {
  final home = HomePage.homeKey.currentState;
  if (home != null) {
    final idx = home.pagesForNavigation.indexWhere((p) => _tabMatches(p, tab));
    if (idx >= 0) {
      home.selectTab(idx);
      return;
    }
  }
  if (tab != UuiMobileTab.devices) {
    uuiMobileDetailPeerId.value = null;
  }
}

bool _tabMatches(PageShape page, UuiMobileTab tab) {
  final id = page.tabId;
  if (id != null) return id == tab;
  return tab == UuiMobileTab.devices && page is UuiDevicesPage;
}
