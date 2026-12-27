import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/peer_model.dart';

/// Mobile "可控设备" home: search, online/offline grouped device cards and the
/// local service (Ready) card, aligned with the UU mobile prototype.
class UuDevicesHome extends StatefulWidget {
  const UuDevicesHome({Key? key}) : super(key: key);

  @override
  State<UuDevicesHome> createState() => _UuDevicesHomeState();
}

class _UuDevicesHomeState extends State<UuDevicesHome> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Peer> _allPeers() {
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
        seen.add(p.id);
        out.add(p);
      }
    }
    return out;
  }

  String _peerName(Peer p) {
    for (final c in [p.alias, p.hostname, p.username, p.getId()]) {
      if (c.trim().isNotEmpty) return c;
    }
    return p.id;
  }

  void _openPeer(Peer p) {
    connect(context, p.id,
        password: p.password.trim().isEmpty ? null : p.password);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
                .where((p) =>
                    '${_peerName(p)} ${p.id}'.toLowerCase().contains(q))
                .toList();
        final online = filtered.where((p) => p.online).toList();
        final offline = filtered.where((p) => !p.online).toList();
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        translate('Controlled devices'),
                        style: const TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        translate('One-tap connect, devices grouped by account'),
                        style: const TextStyle(
                            fontSize: 12, color: MyTheme.darkGray),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  onPressed: () => showToast(translate('Scan device QR code')),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () {
                      gFFI.peerTabModel.clearSelection();
                      setState(() {});
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: theme.cardColor,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                            color: theme.dividerColor.withOpacity(0.3)),
                      ),
                      child: Text(
                        translate('All devices'),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: theme.cardColor,
                borderRadius: BorderRadius.circular(10),
                border:
                    Border.all(color: theme.dividerColor.withOpacity(0.25)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.search, size: 18, color: MyTheme.darkGray),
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
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _sectionTitle(theme, translate('Online devices'), online.length),
            if (online.isEmpty)
              _emptyCard(theme, translate('No matching online devices'))
            else
              ...online.map((p) => _deviceCard(context, p)),
            const SizedBox(height: 10),
            _sectionTitle(theme, translate('Offline devices'), offline.length),
            if (offline.isEmpty)
              _emptyCard(theme, translate('No matching offline devices'))
            else
              ...offline.map((p) => _deviceCard(context, p)),
            const SizedBox(height: 14),
            _serviceCard(context),
          ],
        );
      },
    );
  }

  Widget _sectionTitle(ThemeData theme, String title, int count) {
    final textColor = theme.textTheme.titleLarge?.color;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: TextStyle(
                fontSize: 13, fontWeight: FontWeight.w600, color: textColor),
          ),
          Text(
            '$count',
            style: TextStyle(fontSize: 12, color: textColor?.withOpacity(0.5)),
          ),
        ],
      ),
    );
  }

  Widget _emptyCard(ThemeData theme, String text) {
    final textColor = theme.textTheme.titleLarge?.color;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(vertical: 16),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.dividerColor.withOpacity(0.25)),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 13, color: textColor?.withOpacity(0.5)),
      ),
    );
  }

  Widget _deviceCard(BuildContext context, Peer p) {
    final theme = Theme.of(context);
    final textColor = theme.textTheme.titleLarge?.color;
    final name = _peerName(p);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openPeer(p),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: theme.cardColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: theme.dividerColor.withOpacity(0.25)),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: MyTheme.accent.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.desktop_windows_rounded,
                    color: MyTheme.accent, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: textColor),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      p.id,
                      style: TextStyle(
                          fontSize: 12, color: textColor?.withOpacity(0.5)),
                    ),
                  ],
                ),
              ),
              Icon(p.online ? Icons.chevron_right : Icons.wifi_off_rounded,
                  color: textColor?.withOpacity(0.4), size: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _serviceCard(BuildContext context) {
    final theme = Theme.of(context);
    final textColor = theme.textTheme.titleLarge?.color;
    final model = gFFI.serverModel;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.dividerColor.withOpacity(0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Text(
                      translate('Local service'),
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: textColor),
                    ),
                    const SizedBox(width: 6),
                    const Text('●',
                        style:
                            TextStyle(color: Color(0xFF35C48B), fontSize: 12)),
                    const SizedBox(width: 2),
                    const Text('Ready',
                        style:
                            TextStyle(color: Color(0xFF35C48B), fontSize: 12)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right,
                  size: 18, color: textColor?.withOpacity(0.4)),
            ],
          ),
          const SizedBox(height: 6),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: model.serverId,
            builder: (c, v, _) => ValueListenableBuilder<TextEditingValue>(
              valueListenable: model.serverPasswd,
              builder: (c, p, _) => Text(
                'ID ${v.text} · ${translate('One-time Password')} ${p.text}',
                style: TextStyle(
                    fontSize: 12, color: textColor?.withOpacity(0.55)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
