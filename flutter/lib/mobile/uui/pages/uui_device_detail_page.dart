import 'package:flutter/material.dart';
import 'package:flutter_hbb/mobile/uui/navigation.dart';
import 'package:flutter_hbb/mobile/uui/theme.dart';
import 'package:flutter_hbb/models/peer_model.dart';

import '../../../common.dart';
import '../../../models/platform_model.dart';
import 'uui_devices_page.dart';

/// Mobile "设备详情" sub-page, aligned to the UU mobile prototype:
/// hero wall + 4 quick actions + quick launch + gestures/service row.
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
              constraints: const BoxConstraints.tightFor(width: 32, height: 32),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: online ? theme.greenSoft : theme.amberSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(translate(online ? 'Online' : 'Offline'),
                  style: TextStyle(
                      fontSize: 11, color: online ? theme.green : theme.amber)),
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
              constraints: const BoxConstraints.tightFor(width: 32, height: 32),
            ),
          ],
        ),
        const SizedBox(height: 12),
        UuiMobileCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              InkWell(
                onTap: () {
                  if (peer != null) uuiMobileConnect(context, peer);
                },
                child: Container(
                  height: 128,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFF2E6FF7), Color(0xFF6BA2FF)],
                    ),
                    borderRadius:
                        BorderRadius.vertical(top: Radius.circular(16)),
                  ),
                  alignment: Alignment.center,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.desktop_windows_rounded,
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
              _quick4(context, peer),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(translate('Quick launch'),
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: theme.text)),
            Text(translate('One-click launch for remote apps'),
                style: TextStyle(fontSize: 11, color: theme.muted)),
          ],
        ),
        const SizedBox(height: 10),
        UuiMobileCard(
          onTap: () => _showQuickLaunchApps(context),
          child: Row(
            children: [
              Icon(Icons.add_circle_outline, size: 24, color: theme.accent),
              const SizedBox(width: 10),
              Text(translate('Add app'),
                  style: TextStyle(fontSize: 14, color: theme.text)),
              const Spacer(),
              Icon(Icons.chevron_right, size: 18, color: theme.muted),
            ],
          ),
        ),
        const SizedBox(height: 12),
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
                    Text(translate('Virtual keys, deployment, recording, more'),
                        style: TextStyle(fontSize: 11.5, color: theme.muted)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, size: 18, color: theme.muted),
            ],
          ),
        ),
      ],
    );
  }

  Widget _quick4(BuildContext context, Peer? peer) {
    final theme = UuiMobileTheme.of(context);
    Widget tile(IconData icon, String label, VoidCallback onTap,
        {String? badge}) {
      return Expanded(
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  children: [
                    Icon(icon, size: 22, color: theme.secondary),
                    if (badge != null)
                      Positioned(
                        right: -12,
                        top: -4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 3, vertical: 1),
                          decoration: BoxDecoration(
                            color: theme.amberSoft,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(badge,
                              style: TextStyle(
                                  fontSize: 8,
                                  color: theme.amber,
                                  fontWeight: FontWeight.w700)),
                        ),
                      ),
                  ],
                ),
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
          tile(Icons.visibility_outlined, translate('View only'),
              () => uuiMobileToast(translate('View only')),
              badge: translate('Free')),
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

  void _showDeviceMenu(BuildContext context, Peer? peer) {
    uuiMobileOptionSheet<String>(
      context,
      title: translate('Device actions'),
      options: [
        UuiMobileOption(translate('Rename'),
            icon: Icons.edit_outlined, value: 'rename'),
        UuiMobileOption(translate('Edit tags'),
            icon: Icons.label_outlined, value: 'tags'),
        UuiMobileOption(translate('Edit note'),
            icon: Icons.notes_outlined, value: 'note'),
        UuiMobileOption(translate('Favorite'),
            icon: Icons.bookmark_outlined, value: 'fav'),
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
        case 'wol':
          bind.mainWol(id: peer.id);
          uuiMobileToast(translate('WOL'));
          break;
        case 'relay':
          connect(context, peer.id, forceRelay: true);
          break;
        case 'fav':
          final favs = (await bind.mainGetFav()).toList();
          if (!favs.contains(peer.id)) {
            favs.add(peer.id);
            await bind.mainStoreFav(favs: favs);
          }
          uuiMobileToast(translate('Favorite'));
          break;
        default:
          uuiMobileToast(translate('Device actions'));
          break;
      }
    });
  }

  void _showQuickLaunchApps(BuildContext context) {
    uuiMobileOptionSheet<String>(
      context,
      title: translate('Select app'),
      note: translate(
          'Using this feature requires connecting to the controlled device to get apps. RustDesk only uploads and syncs information about added apps.'),
      options: const [
        UuiMobileOption('微信', value: '微信'),
        UuiMobileOption('Chrome', value: 'Chrome'),
        UuiMobileOption('Visual Studio Code', value: 'VS Code'),
        UuiMobileOption('企业微信', value: '企业微信'),
      ],
    ).then((picked) {
      if (picked != null)
        uuiMobileToast('${translate('Quick launch')} · $picked');
    });
  }
}
