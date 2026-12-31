import 'package:flutter/material.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/models/peer_model.dart';

import '../../../common.dart';

/// UU-style Hero device preview card: platform chip, ⋮ menu, desktop wallpaper
/// gradient, device icon/name/online status and "进入远程 →" pill.
class UuiHeroCard extends StatelessWidget {
  final Peer? peer;
  final String localName;
  final String localPlatform;
  final VoidCallback onEnter;
  final void Function(BuildContext anchorContext) onMore;

  const UuiHeroCard({
    Key? key,
    required this.peer,
    required this.localName,
    required this.localPlatform,
    required this.onEnter,
    required this.onMore,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final name = peer == null
        ? localName
        : (peer!.alias.isNotEmpty
            ? peer!.alias
            : peer!.hostname.isNotEmpty
                ? peer!.hostname
                : peer!.getId());
    final platform = peer?.platform ?? localPlatform;
    final online = peer?.online ?? true;
    final subtitle = peer == null ? null : peer!.id;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
      child: Container(
        height: 196,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF2C6CD8), Color(0xFF5E9BF2), Color(0xFFA6C8F8)],
          ),
        ),
        child: Stack(
          children: [
            // Soft desktop wallpaper reflection
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black.withOpacity(0.20),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: -90,
              bottom: -170,
              child: _circle(280, 0.09),
            ),
            Positioned(
              right: -60,
              top: -110,
              child: _circle(240, 0.07),
            ),
            Positioned(
              left: 12,
              top: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.22),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: Colors.white.withOpacity(0.22)),
                ),
                child: Text(
                  platform.isEmpty ? 'DESKTOP' : platform.toUpperCase(),
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w600),
                ),
              ),
            ),
            Positioned(
              right: 10,
              top: 8,
              child: Builder(
                builder: (btnCtx) => Tooltip(
                  message: translate('More'),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => onMore(btnCtx),
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.22),
                        borderRadius: BorderRadius.circular(6),
                        border:
                            Border.all(color: Colors.white.withOpacity(0.2)),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(Icons.more_vert,
                          color: Colors.white, size: 16),
                    ),
                  ),
                ),
              ),
            ),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.22),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white.withOpacity(0.28)),
                    ),
                    alignment: Alignment.center,
                    child: Icon(_platformIcon(platform),
                        color: Colors.white, size: 22),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                            color: online
                                ? const Color(0xFF35C48B)
                                : Colors.white54,
                            shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '${translate(online ? 'Online' : 'Offline')}'
                        '${subtitle != null && subtitle.isNotEmpty ? ' · $subtitle' : ''}',
                        style: TextStyle(
                            color: Colors.white.withOpacity(0.9), fontSize: 11),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  InkWell(
                    borderRadius: BorderRadius.circular(9),
                    onTap: onEnter,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.24),
                        borderRadius: BorderRadius.circular(9),
                        border:
                            Border.all(color: Colors.white.withOpacity(0.38)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            translate(
                                peer == null ? 'Add device' : 'Enter remote'),
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.arrow_forward_rounded,
                              color: Colors.white, size: 15),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _platformIcon(String platform) {
    switch (platform) {
      case kPeerPlatformMacOS:
        return Icons.apple;
      case kPeerPlatformLinux:
        return Icons.computer_rounded;
      case kPeerPlatformAndroid:
        return Icons.android_rounded;
      case 'iOS':
        return Icons.phone_iphone_rounded;
      default:
        return Icons.desktop_windows_rounded;
    }
  }

  Widget _circle(double size, double opacity) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withOpacity(opacity),
        ),
      );
}
