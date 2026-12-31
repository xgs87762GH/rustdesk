import 'package:flutter/material.dart';
import 'package:flutter_hbb/common/widgets/peer_platform_icon.dart';
import 'package:flutter_hbb/mobile/uui/navigation.dart';
import 'package:flutter_hbb/mobile/uui/theme.dart';
import 'package:flutter_hbb/models/peer_model.dart';

import '../../../common.dart';
import '../../../common/widgets/dialog.dart';
import '../../../models/platform_model.dart';
import 'uui_devices_page.dart';

/// Mobile "设备详情" sub-page, aligned to the UU mobile prototype:
/// hero wall + quick actions + service row.
class UuiDeviceDetailPage extends StatelessWidget {
  final String peerId;

  const UuiDeviceDetailPage({Key? key, required this.peerId}) : super(key: key);

  Peer? _findPeer() {
    for (final source in [
      gFFI.favoritePeersModel.peers,
      gFFI.recentPeersModel.peers,
      gFFI.lanPeersModel.peers,
      gFFI.abModel.peersModel.peers,
      gFFI.groupModel.peersModel.peers,
    ]) {
      for (final p in source) {
        if (p.id == peerId) return p;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = UuiMobileTheme.of(context);
    // Listen to the peer models so rename / favorite / online status changes
    // are reflected while this sub-page stays open.
    return AnimatedBuilder(
      animation: Listenable.merge([
        gFFI.favoritePeersModel,
        gFFI.recentPeersModel,
        gFFI.lanPeersModel,
        gFFI.abModel.peersModel,
        gFFI.groupModel.peersModel,
      ]),
      builder: (context, _) {
        final peer = _findPeer();
        final name = peer == null ? peerId : uuiPeerName(peer);
        final online = peer?.online ?? true;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: () => uuiMobileDetailPeerId.value = null,
                  icon: Icon(Icons.arrow_back_ios_new_rounded,
                      size: 20, color: theme.text),
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints.tightFor(width: 32, height: 32),
                ),
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: online ? theme.greenSoft : theme.amberSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(translate(online ? 'Online' : 'Offline'),
                      style: TextStyle(
                          fontSize: 11,
                          color: online ? theme.green : theme.amber)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: theme.text)),
                ),
                IconButton(
                  onPressed: () => _showDeviceMenu(context, peer),
                  icon: Icon(Icons.more_horiz, color: theme.text),
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints.tightFor(width: 32, height: 32),
                ),
              ],
            ),
            const SizedBox(height: 12),
            UuiMobileCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  Material(
                    color: Colors.transparent,
                    clipBehavior: Clip.antiAlias,
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(16)),
                    child: Ink(
                      height: 128,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Color(0xFF2E6FF7), Color(0xFF6BA2FF)],
                        ),
                      ),
                      child: InkWell(
                        onTap: () {
                          if (peer != null) uuiMobileConnect(context, peer);
                        },
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(uuiPlatformIcon(peer?.platform ?? ''),
                                  size: 28, color: Colors.white),
                              const SizedBox(height: 6),
                              Text('${translate('Enter remote')} ›',
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  _quick4(context, peer),
                ],
              ),
            ),
            // The service tab (local endpoint settings) only exists on Android.
            if (isAndroid) ...[
              const SizedBox(height: 16),
              UuiMobileCard(
                onTap: () => uuiMobileGoTab(UuiMobileTab.service),
                child: Row(
                  children: [
                    Icon(Icons.tune_rounded, size: 22, color: theme.secondary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                              translate(
                                  'Gestures · Service permissions · File scope'),
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: theme.text)),
                          const SizedBox(height: 2),
                          Text(
                              translate(
                                  'Virtual keys, deployment, recording, more'),
                              style: TextStyle(
                                  fontSize: 11.5, color: theme.muted)),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right, size: 18, color: theme.muted),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _quick4(BuildContext context, Peer? peer) {
    final theme = UuiMobileTheme.of(context);
    Widget tile(IconData icon, String label, VoidCallback onTap) {
      return Expanded(
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 22, color: theme.secondary),
                const SizedBox(height: 5),
                Text(label,
                    style: TextStyle(fontSize: 11, color: theme.secondary)),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: theme.line),
          bottom: BorderSide(color: theme.line),
        ),
      ),
      child: Row(
        children: [
          tile(Icons.folder_outlined, translate('Transfer file'), () {
            if (peer != null) {
              uuiMobileConnect(context, peer, isFileTransfer: true);
            }
          }),
          if (!isTerminalMenuHidden())
            tile(Icons.terminal_outlined, translate('Terminal'), () {
              if (peer != null) {
                uuiMobileConnect(context, peer, isTerminal: true);
              }
            }),
          tile(Icons.more_horiz, translate('More'),
              () => _showDeviceMenu(context, peer)),
        ],
      ),
    );
  }

  /// Legacy peer cards only offer WOL on discovered (LAN) peers, where the
  /// MAC address is known; hide it for peers coming from favorites / recent /
  /// address book.
  bool _isDiscovered(Peer peer) =>
      gFFI.lanPeersModel.peers.any((p) => p.id == peer.id);

  void _showDeviceMenu(BuildContext context, Peer? peer) {
    uuiMobileOptionSheet<String>(
      context,
      title: translate('Device actions'),
      options: [
        UuiMobileOption(translate('Rename'),
            icon: Icons.edit_outlined, value: 'rename'),
        UuiMobileOption(translate('Favorite'),
            icon: Icons.bookmark_outlined, value: 'fav'),
        if (peer != null && _isDiscovered(peer))
          UuiMobileOption(translate('WOL'),
              icon: Icons.power_settings_new_outlined, value: 'wol'),
        UuiMobileOption(translate('Always connect via relay'),
            icon: Icons.hub_outlined, value: 'relay'),
        UuiMobileOption(translate('Delete'),
            icon: Icons.delete_outline, danger: true, value: 'delete'),
      ],
    ).then((picked) async {
      if (picked == null || peer == null) return;
      switch (picked) {
        case 'rename':
          _renamePeer(peer);
          break;
        case 'wol':
          bind.mainWol(id: peer.id);
          uuiMobileToast(translate('Successful'));
          break;
        case 'relay':
          connect(context, peer.id, forceRelay: true);
          break;
        case 'fav':
          final favs = (await bind.mainGetFav()).toList();
          if (favs.remove(peer.id)) {
            await bind.mainStoreFav(favs: favs);
            bind.mainLoadFavPeers();
          } else {
            favs.add(peer.id);
            await bind.mainStoreFav(favs: favs);
            bind.mainLoadFavPeers();
          }
          uuiMobileToast(translate('Successful'));
          break;
        case 'delete':
          await _deletePeer(context, peer);
          break;
      }
    });
  }

  void _renamePeer(Peer peer) {
    final current = peer.alias.trim();
    renameDialog(
      oldName: current.isEmpty ? uuiPeerName(peer) : current,
      onSubmit: (newName) async {
        await bind.mainSetPeerAlias(id: peer.id, alias: newName);
        bind.mainLoadFavPeers();
        bind.mainLoadRecentPeers();
        uuiMobileToast(translate('Successful'));
      },
    );
  }

  Future<void> _deletePeer(BuildContext context, Peer peer) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(translate('Delete')),
        content: Text('${translate('Delete')} ${peer.id} ?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(translate('Cancel'))),
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(translate('Delete'))),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final favs = (await bind.mainGetFav()).toList();
    if (favs.remove(peer.id)) {
      await bind.mainStoreFav(favs: favs);
      bind.mainLoadFavPeers();
    }
    // The detail page aggregates peers from every source, so remove from each
    // list the peer can belong to (legacy peer cards do the same per tab):
    // address book peers are deleted through the AB model, discovered peers
    // through `mainRemoveDiscovered`, and recent peers through
    // `mainRemovePeer`.
    if (gFFI.abModel.peersModel.peers.any((p) => p.id == peer.id)) {
      await gFFI.abModel.deletePeers([peer.id]);
    }
    if (gFFI.lanPeersModel.peers.any((p) => p.id == peer.id)) {
      await bind.mainRemoveDiscovered(id: peer.id);
      bind.mainLoadLanPeers();
    }
    await bind.mainRemovePeer(id: peer.id);
    bind.mainLoadRecentPeers();
    if (context.mounted) {
      uuiMobileDetailPeerId.value = null;
      uuiMobileToast(translate('Successful'));
    }
  }
}
