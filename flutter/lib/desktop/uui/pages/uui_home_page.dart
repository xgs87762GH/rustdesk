import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/uui/actions.dart';
import 'package:flutter_hbb/desktop/uui/navigation.dart';
import 'package:flutter_hbb/desktop/uui/theme.dart';
import 'package:flutter_hbb/desktop/uui/widgets/hero.dart';
import 'package:flutter_hbb/desktop/uui/widgets/quick_launch.dart';
import 'package:flutter_hbb/models/peer_model.dart';

import '../../../common.dart';

/// Desktop UU home view: Hero device preview + 6 quick strip actions +
/// Quick launch. There is no quick-connect field or local ID/password here —
/// those live under the "开始协助" sidebar view, matching the prototype.
class UuiHomePage extends StatefulWidget {
  const UuiHomePage({Key? key}) : super(key: key);

  @override
  State<UuiHomePage> createState() => _UuiHomePageState();
}

class _UuiHomePageState extends State<UuiHomePage> {
  String _localName() {
    try {
      final name = Platform.localHostname;
      if (name.isNotEmpty) return name;
    } catch (_) {}
    return translate('This device');
  }

  String _localPlatform() {
    if (isWindows) return kPeerPlatformWindows;
    if (isMacOS) return kPeerPlatformMacOS;
    if (isLinux) return kPeerPlatformLinux;
    return '';
  }

  Peer? _featuredPeer() {
    final id = uuiFeaturedPeerId.value;
    final all = <Peer>[
      ...gFFI.favoritePeersModel.peers,
      ...gFFI.recentPeersModel.peers,
      ...gFFI.lanPeersModel.peers,
    ];
    if (id.isNotEmpty) {
      for (final p in all) {
        if (p.id == id) return p;
      }
    }
    final localId = gFFI.serverModel.serverId.text.replaceAll(' ', '');
    for (final p in all) {
      if (p.id.isEmpty) continue;
      if (localId.isNotEmpty && p.id.replaceAll(' ', '') == localId) continue;
      return p;
    }
    return null;
  }

  void _onEnter(Peer? peer) {
    if (peer == null) {
      uuiDesktopView.value = UuiDesktopView.assist;
      return;
    }
    uuiConnect(context, peer.id);
  }

  void _onQuickAction(String kind, Peer? peer) {
    if (peer == null) {
      uuiDesktopView.value = UuiDesktopView.assist;
      return;
    }
    uuiConnect(
      context,
      peer.id,
      isFileTransfer: kind == 'file',
      isViewCamera: kind == 'camera',
      isTerminal: kind == 'terminal',
      isTcpTunneling: kind == 'tunnel',
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: uuiFeaturedPeerId,
      builder: (context, _, __) => AnimatedBuilder(
        animation: Listenable.merge([
          gFFI.favoritePeersModel,
          gFFI.recentPeersModel,
          gFFI.lanPeersModel,
          gFFI.peerTabModel,
        ]),
        builder: (context, ___) {
          final theme = UuiTheme.of(context);
          final peer = _featuredPeer();
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 940),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    UuiCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          UuiHeroCard(
                            peer: peer,
                            localName: _localName(),
                            localPlatform: _localPlatform(),
                            onEnter: () => _onEnter(peer),
                            onMore: () {
                              final box =
                                  context.findRenderObject() as RenderBox?;
                              final anchor = box?.localToGlobal(
                                      Offset(box.size.width - 26, 34)) ??
                                  Offset.zero;
                              uuiShowHeroMore(context, anchor, peer?.id);
                            },
                          ),
                          _quickStrip(theme, peer),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    UuiQuickLaunchCard(
                      onLaunch: (app) {
                        final target = peer;
                        if (target == null) {
                          uuiDesktopView.value = UuiDesktopView.assist;
                          uuiToast('${translate('Quick launch')} · $app');
                          return;
                        }
                        uuiConnect(context, target.id);
                        uuiToast('${translate('Quick launch')} · $app');
                      },
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _quickStrip(UuiTheme theme, Peer? peer) {
    Widget tile(IconData icon, String label, VoidCallback onTap,
        {String? badge}) {
      return Expanded(
        child: InkWell(
          onTap: onTap,
          hoverColor: theme.hover,
          child: Container(
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 17, color: theme.accent),
                      const SizedBox(width: 5),
                      Text(label,
                          style: TextStyle(fontSize: 12, color: theme.text)),
                      if (badge != null) ...[
                        const SizedBox(width: 3),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 1),
                          decoration: BoxDecoration(
                            color: theme.accentSoft,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(badge,
                              style: TextStyle(
                                  fontSize: 8,
                                  fontWeight: FontWeight.w700,
                                  color: theme.accent)),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: theme.border)),
      ),
      child: LayoutBuilder(builder: (context, constraints) {
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: constraints.maxWidth < 640 ? 640 : constraints.maxWidth,
            child: Row(
              children: [
                tile(Icons.folder_outlined, translate('Transfer file'),
                    () => _onQuickAction('file', peer)),
                _vDivider(theme),
                tile(
                    Icons.desktop_windows_outlined,
                    translate('Remote Desktop'),
                    () => _onQuickAction('desktop', peer),
                    badge: 'NEW'),
                _vDivider(theme),
                if (!isViewCameraMenuHidden()) ...[
                  tile(Icons.videocam_outlined, translate('View camera'),
                      () => _onQuickAction('camera', peer)),
                  _vDivider(theme),
                ],
                if (!isTerminalMenuHidden()) ...[
                  tile(Icons.terminal_outlined, translate('Terminal'),
                      () => _onQuickAction('terminal', peer)),
                  _vDivider(theme),
                ],
                if (isDesktop && !isTcpTunnelingMenuHidden()) ...[
                  tile(Icons.input_outlined, translate('TCP tunneling'),
                      () => _onQuickAction('tunnel', peer)),
                  _vDivider(theme),
                ],
                tile(Icons.apps_outlined, translate('More'), () {
                  final box = context.findRenderObject() as RenderBox?;
                  final anchor =
                      box?.localToGlobal(Offset(box.size.width - 40, 180)) ??
                          Offset.zero;
                  uuiShowQuickStripMore(context, anchor, peer?.id ?? '');
                }),
              ],
            ),
          ),
        );
      }),
    );
  }

  Widget _vDivider(UuiTheme theme) => Container(
        width: 1,
        height: 24,
        color: theme.border,
      );
}
