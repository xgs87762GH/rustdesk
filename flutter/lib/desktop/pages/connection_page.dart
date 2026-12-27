// main window right pane

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/widgets/uu_home_widgets.dart';
import 'package:flutter_hbb/desktop/widgets/uu_quick_launch.dart';
import 'package:flutter_hbb/desktop/widgets/uu_sidebar.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart';
import 'package:flutter_hbb/desktop/widgets/popup_menu.dart';
import 'package:flutter_hbb/models/peer_tab_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:window_manager/window_manager.dart';
import 'package:flutter_hbb/models/peer_model.dart';

import '../../common.dart';
import '../../common/formatter/id_formatter.dart';
import '../../common/widgets/peer_tab_page.dart';
import '../../common/widgets/autocomplete.dart';
import '../../models/platform_model.dart';
import '../../desktop/widgets/material_mod_popup_menu.dart' as mod_menu;

class OnlineStatusWidget extends StatefulWidget {
  const OnlineStatusWidget({Key? key, this.onSvcStatusChanged})
      : super(key: key);

  final VoidCallback? onSvcStatusChanged;

  @override
  State<OnlineStatusWidget> createState() => _OnlineStatusWidgetState();
}

/// State for the connection page.
class _OnlineStatusWidgetState extends State<OnlineStatusWidget> {
  final _svcStopped = Get.find<RxBool>(tag: 'stop-service');
  final _svcIsUsingPublicServer = true.obs;
  Timer? _updateTimer;

  double get em => 14.0;
  double? get height => bind.isIncomingOnly() ? null : em * 3;

  void onUsePublicServerGuide() {
    const url = "https://rustdesk.com/pricing";
    canLaunchUrlString(url).then((can) {
      if (can) {
        launchUrlString(url);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _updateTimer = periodic_immediate(Duration(seconds: 1), () async {
      updateStatus();
    });
  }

  @override
  void dispose() {
    _updateTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isIncomingOnly = bind.isIncomingOnly();
    startServiceWidget() => Offstage(
          offstage: !_svcStopped.value,
          child: InkWell(
                  onTap: () async {
                    await start_service(true);
                  },
                  child: Text(translate("Start service"),
                      style: TextStyle(
                          decoration: TextDecoration.underline, fontSize: em)))
              .marginOnly(left: em),
        );

    setupServerWidget() => Flexible(
          child: Offstage(
            offstage: !(!_svcStopped.value &&
                stateGlobal.svcStatus.value == SvcStatus.ready &&
                _svcIsUsingPublicServer.value),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(', ', style: TextStyle(fontSize: em)),
                Flexible(
                  child: InkWell(
                    onTap: onUsePublicServerGuide,
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            translate('setup_server_tip'),
                            style: TextStyle(
                                decoration: TextDecoration.underline,
                                fontSize: em),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              ],
            ),
          ),
        );

    basicWidget() => Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              height: 8,
              width: 8,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                color: _svcStopped.value ||
                        stateGlobal.svcStatus.value == SvcStatus.connecting
                    ? kColorWarn
                    : (stateGlobal.svcStatus.value == SvcStatus.ready
                        ? Color.fromARGB(255, 50, 190, 166)
                        : Color.fromARGB(255, 224, 79, 95)),
              ),
            ).marginSymmetric(horizontal: em),
            Container(
              width: isIncomingOnly ? 226 : null,
              child: _buildConnStatusMsg(),
            ),
            // stop
            if (!isIncomingOnly) startServiceWidget(),
            // ready && public
            // No need to show the guide if is custom client.
            if (!isIncomingOnly) setupServerWidget(),
          ],
        );

    return Container(
      height: height,
      child: Obx(() => isIncomingOnly
          ? Column(
              children: [
                basicWidget(),
                Align(
                        child: startServiceWidget(),
                        alignment: Alignment.centerLeft)
                    .marginOnly(top: 2.0, left: 22.0),
              ],
            )
          : basicWidget()),
    ).paddingOnly(right: isIncomingOnly ? 8 : 0);
  }

  _buildConnStatusMsg() {
    widget.onSvcStatusChanged?.call();
    return Text(
      _svcStopped.value
          ? translate("Service is not running")
          : stateGlobal.svcStatus.value == SvcStatus.connecting
              ? translate("connecting_status")
              : stateGlobal.svcStatus.value == SvcStatus.notReady
                  ? translate("not_ready_status")
                  : translate('Ready'),
      style: TextStyle(fontSize: em),
    );
  }

  updateStatus() async {
    final status =
        jsonDecode(await bind.mainGetConnectStatus()) as Map<String, dynamic>;
    final statusNum = status['status_num'] as int;
    if (statusNum == 0) {
      stateGlobal.svcStatus.value = SvcStatus.connecting;
    } else if (statusNum == -1) {
      stateGlobal.svcStatus.value = SvcStatus.notReady;
    } else if (statusNum == 1) {
      stateGlobal.svcStatus.value = SvcStatus.ready;
    } else {
      stateGlobal.svcStatus.value = SvcStatus.notReady;
    }
    _svcIsUsingPublicServer.value = await bind.mainIsUsingPublicServer();
    try {
      stateGlobal.videoConnCount.value = status['video_conn_count'] as int;
    } catch (_) {}
  }
}

/// Connection page for connecting to a remote peer.
class ConnectionPage extends StatefulWidget {
  final bool showHeader;
  final bool showLocalInfo;

  const ConnectionPage({
    Key? key,
    this.showHeader = true,
    this.showLocalInfo = false,
  }) : super(key: key);

  @override
  State<ConnectionPage> createState() => _ConnectionPageState();
}

/// State for the connection page.
class _ConnectionPageState extends State<ConnectionPage>
    with SingleTickerProviderStateMixin, WindowListener {
  /// Controller for the id input bar.
  final _idController = IDTextEditingController();

  final RxBool _idInputFocused = false.obs;
  final FocusNode _idFocusNode = FocusNode();
  final TextEditingController _idEditingController = TextEditingController();

  String selectedConnectionType = 'Connect';

  bool isWindowMinimized = false;

  final AllPeersLoader _allPeersLoader = AllPeersLoader();

  // https://github.com/flutter/flutter/issues/157244
  Iterable<Peer> _autocompleteOpts = [];

  final _menuOpen = false.obs;

  /// Verification code recognized by smart paste, passed along on connect.
  String? _smartPasteVerificationCode;

  UuMainView _mainView = uuMainView.value;

  void _onMainViewChanged() {
    if (!mounted) return;
    setState(() => _mainView = uuMainView.value);
  }

  @override
  void initState() {
    super.initState();
    _allPeersLoader.init(setState);
    _idFocusNode.addListener(onFocusChanged);
    Get.put<TextEditingController>(_idEditingController);
    Get.put<IDTextEditingController>(_idController);
    windowManager.addListener(this);
    uuFocusRemoteIdRequest.addListener(_onUuFocusRequest);
    uuMainView.addListener(_onMainViewChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (_idController.text.isEmpty) {
        final lastRemoteId = await bind.mainGetLastRemoteId();
        if (lastRemoteId != _idController.id) {
          setState(() {
            _idController.id = lastRemoteId;
          });
        }
      }
      await _trySmartPaste();
    });
  }

  /// Recognizes a shared assist invite from the clipboard and fills the device
  /// ID, leaving any user-entered ID untouched.
  Future<void> _trySmartPaste() async {
    if (!mounted || _idController.text.isNotEmpty) return;
    final match = await readSmartPasteFromClipboard();
    if (match == null || !mounted) return;
    setState(() {
      _idController.id = match.deviceId;
      _smartPasteVerificationCode = match.verificationCode;
    });
    showToast(translate('Recognized device ID from clipboard'));
  }

  void _onUuFocusRequest() {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _idFocusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    uuFocusRemoteIdRequest.removeListener(_onUuFocusRequest);
    uuMainView.removeListener(_onMainViewChanged);
    _idController.dispose();
    windowManager.removeListener(this);
    _allPeersLoader.clear();
    _idFocusNode.removeListener(onFocusChanged);
    _idFocusNode.dispose();
    _idEditingController.dispose();
    if (Get.isRegistered<IDTextEditingController>()) {
      Get.delete<IDTextEditingController>();
    }
    if (Get.isRegistered<TextEditingController>()) {
      Get.delete<TextEditingController>();
    }
    super.dispose();
  }

  @override
  void onWindowEvent(String eventName) {
    super.onWindowEvent(eventName);
    if (eventName == 'minimize') {
      isWindowMinimized = true;
    } else if (eventName == 'maximize' || eventName == 'restore') {
      if (isWindowMinimized && isWindows) {
        // windows can't update when minimized.
        Get.forceAppUpdate();
      }
      isWindowMinimized = false;
    }
  }

  @override
  void onWindowEnterFullScreen() {
    // Remove edge border by setting the value to zero.
    stateGlobal.resizeEdgeSize.value = 0;
  }

  @override
  void onWindowLeaveFullScreen() {
    // Restore edge border to default edge size.
    stateGlobal.resizeEdgeSize.value = stateGlobal.isMaximized.isTrue
        ? kMaximizeEdgeSize
        : windowResizeEdgeSize;
  }

  @override
  void onWindowClose() {
    super.onWindowClose();
    bind.mainOnMainWindowClose();
  }

  void onFocusChanged() {
    _idInputFocused.value = _idFocusNode.hasFocus;
    if (_idFocusNode.hasFocus) {
      if (_allPeersLoader.needLoad) {
        _allPeersLoader.getAllPeers();
      }

      final textLength = _idEditingController.value.text.length;
      // Select all to facilitate removing text, just following the behavior of address input of chrome.
      _idEditingController.selection =
          TextSelection(baseOffset: 0, extentOffset: textLength);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isOutgoingOnly = bind.isOutgoingOnly();
    final titleColor = Theme.of(context).textTheme.titleLarge?.color;
    return Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 720;
              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  compact ? 16 : 28,
                  compact ? 12 : 20,
                  compact ? 16 : 28,
                  24,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1076),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_mainView == UuMainView.list) ...[
                          if (widget.showHeader)
                            _buildPageHeader(context, compact, titleColor),
                          if (widget.showHeader) const SizedBox(height: 12),
                          _buildPeerSection(context),
                        ] else if (_mainView == UuMainView.local) ...[
                          _buildLocalAssistCard(context),
                        ] else ...[
                          _buildHeroAndActions(context, compact),
                          const SizedBox(height: 16),
                          UuQuickLaunchCard(onLaunch: (app) {
                            onConnect();
                            showToast(
                                '${translate('Connecting and opening')} $app');
                          }),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        if (!isOutgoingOnly) const Divider(height: 1),
        if (!isOutgoingOnly) OnlineStatusWidget()
      ],
    );
  }

  Widget _buildPageHeader(
      BuildContext context, bool compact, Color? titleColor) {
    return _buildPeerWatcher((peer) {
      final title = peer == null ? translate('Devices') : _peerName(peer);
      return Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: compact ? 20 : 22,
                          fontWeight: FontWeight.w700,
                          color: titleColor,
                        ),
                      ),
                    ),
                    if (peer != null) ...[
                      const SizedBox(width: 8),
                      _onlineBadge(peer.online),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  translate('Connect with an ID or choose a device below'),
                  style: TextStyle(
                    fontSize: 12,
                    color: titleColor?.withOpacity(0.55),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    });
  }

  Widget _onlineBadge(bool online) {
    final color =
        online ? const Color(0xFF1FA971) : Theme.of(context).hintColor;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 4),
          Text(
            translate(online ? 'Online' : 'Offline'),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroAndActions(BuildContext context, bool compact) {
    return _buildPeerWatcher((peer) {
      final hasPeer = peer != null;
      final name = hasPeer ? _peerName(peer!) : translate('No devices');
      return UuCard(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            UuHeroPreview(
              title: name,
              platform: peer?.platform ?? '',
              online: peer?.online,
              statusSubtitle: peer?.id,
              actionLabel:
                  translate(hasPeer ? 'Enter remote' : 'Add device'),
              compact: compact,
              onMore: () => _showMoreActionsDialog(context),
              onAction: () {
                if (hasPeer) {
                  connect(context, peer!.id);
                } else {
                  uuMainView.value = UuMainView.local;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    _idFocusNode.requestFocus();
                  });
                }
              },
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
              child: _buildQuickActions(context),
            ),
          ],
        ),
      );
    });
  }

  Widget _buildQuickActions(BuildContext context) {
    final actions = <Widget>[
      UuQuickActionTile(
        icon: Icons.folder_open_rounded,
        label: translate('File transfer'),
        onTap: () => onConnect(isFileTransfer: true),
      ),
      UuQuickActionTile(
        icon: Icons.desktop_windows_rounded,
        label: translate('Remote Desktop'),
        badge: 'NEW',
        onTap: () => onConnect(),
      ),
      if (!isViewCameraMenuHidden())
        UuQuickActionTile(
          icon: Icons.videocam_outlined,
          label: translate('View camera'),
          onTap: () => onConnect(isViewCamera: true),
        ),
      if (!isTerminalMenuHidden())
        UuQuickActionTile(
          icon: Icons.terminal_rounded,
          label: translate('Terminal'),
          onTap: () => onConnect(isTerminal: true),
        ),
      if (isDesktop && !isTcpTunnelingMenuHidden())
        UuQuickActionTile(
          icon: Icons.lan_outlined,
          label: translate('TCP tunneling'),
          onTap: () => onConnect(isTcpTunneling: true),
        ),
      UuQuickActionTile(
        icon: Icons.apps_rounded,
        label: translate('More'),
        onTap: () => _showMoreActionsDialog(context),
      ),
    ];
    if (actions.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 640 ? actions.length : 2;
        final width = (constraints.maxWidth - 8 * (columns - 1)) / columns;
        return Wrap(
          spacing: 8,
          runSpacing: 4,
          children: actions
              .map((action) => SizedBox(width: width, child: action))
              .toList(),
        );
      },
    );
  }

  bool _serviceRunning() {
    try {
      return !(Get.find<RxBool>(tag: 'stop-service').value);
    } catch (_) {
      return true;
    }
  }

  Widget _buildServiceStatusTag(BuildContext context) {
    final running = _serviceRunning();
    final color = running ? const Color(0xFF35C48B) : const Color(0xFFE08A3C);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          translate(running ? 'Service running' : 'Service stopped'),
          style: TextStyle(fontSize: 12, color: color),
        ),
      ],
    );
  }

  Widget _pillButton(BuildContext context, String label, VoidCallback onTap) {
    final textColor = Theme.of(context).textTheme.titleLarge?.color;
    final border = Theme.of(context).dividerColor.withOpacity(0.4);
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: border),
        ),
        child: Text(
          label,
          style: TextStyle(fontSize: 12.5, color: textColor?.withOpacity(0.85)),
        ),
      ),
    );
  }

  Widget _buildServiceTogglePill(BuildContext context) {
    final running = _serviceRunning();
    return _pillButton(
      context,
      translate(running ? 'Stop service' : 'Start service'),
      () {
        if (running) {
          bind.mainStopService();
        } else {
          bind.mainStartService();
        }
        setState(() {});
      },
    );
  }

  Widget _buildLocalAssistCard(BuildContext context) {
    final theme = Theme.of(context);
    final textColor = theme.textTheme.titleLarge?.color;
    final isOutgoingOnly = bind.isOutgoingOnly();
    return UuCard(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  translate('Quick Connect / Local info'),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: textColor,
                  ),
                ),
              ),
              _buildServiceStatusTag(context),
            ],
          ),
          if (!isOutgoingOnly && widget.showLocalInfo) ...[
            const SizedBox(height: 12),
            const UuLocalInfoCard(dense: true, showTitle: false),
          ],
          const SizedBox(height: 14),
          Divider(height: 1, color: theme.dividerColor.withOpacity(0.25)),
          const SizedBox(height: 14),
          Text(
            '${translate('Quick Connect')} / ${translate('Start assist')}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: textColor,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            translate('Enter a remote ID to start a remote session'),
            style: TextStyle(fontSize: 11, color: textColor?.withOpacity(0.55)),
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final field = _buildRemoteIdAutocomplete(context);
              final connectButton = _buildConnectButton();
              final moreButton = _buildMoreButton(context);
              if (constraints.maxWidth >= 560) {
                return Row(
                  children: [
                    Expanded(child: field),
                    const SizedBox(width: 10),
                    connectButton,
                    const SizedBox(width: 8),
                    moreButton,
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  field,
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: connectButton),
                      const SizedBox(width: 8),
                      moreButton,
                    ],
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: theme.dividerColor.withOpacity(0.25)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _pillButton(
                context,
                translate('Set permanent password'),
                () => DesktopSettingPage.switch2page(SettingsTabKey.safety),
              ),
              _pillButton(
                context,
                translate('Change ID'),
                () => DesktopSettingPage.switch2page(SettingsTabKey.safety),
              ),
              _pillButton(
                context,
                translate('Permissions and whitelist'),
                () => DesktopSettingPage.switch2page(SettingsTabKey.safety),
              ),
              _buildServiceTogglePill(context),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickLaunchCard(BuildContext context) {
    final theme = Theme.of(context);
    final textColor = theme.textTheme.titleLarge?.color;
    return UuCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                translate('Quick launch'),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: textColor,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                translate('One-click launch for remote apps'),
                style: TextStyle(
                  fontSize: 11,
                  color: textColor?.withOpacity(0.55),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => showToast(
                translate('Connect to a device to add quick launch apps')),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: theme.dividerColor.withOpacity(0.4)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add,
                      size: 18, color: textColor?.withOpacity(0.7)),
                  const SizedBox(width: 6),
                  Text(
                    translate('Add'),
                    style: TextStyle(
                      fontSize: 13,
                      color: textColor?.withOpacity(0.85),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showMoreActionsDialog(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        Widget item(String label, VoidCallback action) => SimpleDialogOption(
              onPressed: () {
                Navigator.of(ctx).pop();
                action();
              },
              child: Text(translate(label)),
            );
        return SimpleDialog(
          title: Text(translate('More')),
          children: [
            item('Remote Desktop', () => onConnect()),
            item('File transfer', () => onConnect(isFileTransfer: true)),
            if (!isViewCameraMenuHidden())
              item('View camera', () => onConnect(isViewCamera: true)),
            if (!isTerminalMenuHidden())
              item('Terminal', () => onConnect(isTerminal: true)),
            if (isDesktop && !isTcpTunnelingMenuHidden())
              item('TCP tunneling', () => onConnect(isTcpTunneling: true)),
          ],
        );
      },
    );
  }

  Widget _buildQuickConnectCard(BuildContext context) {
    final theme = Theme.of(context);
    final textColor = theme.textTheme.titleLarge?.color;
    return UuCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            translate('Quick Connect'),
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: textColor,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            translate('Enter a remote ID to start a remote session'),
            style: TextStyle(
              fontSize: 12,
              color: textColor?.withOpacity(0.55),
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final field = _buildRemoteIdAutocomplete(context);
              final connectButton = _buildConnectButton();
              final moreButton = _buildMoreButton(context);
              if (constraints.maxWidth >= 560) {
                return Row(
                  children: [
                    Expanded(child: field),
                    const SizedBox(width: 10),
                    connectButton,
                    const SizedBox(width: 8),
                    moreButton,
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  field,
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: connectButton),
                      const SizedBox(width: 8),
                      moreButton,
                    ],
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildConnectButton() {
    return SizedBox(
      height: 44,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10)),
        ),
        onPressed: () => onConnect(),
        child: Text(translate("Connect")),
      ),
    );
  }

  Widget _buildPeerSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Consumer<PeerTabModel>(
          builder: (context, model, child) => Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              translate(model.tabTooltip(model.currentTab)),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        UuCard(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
          child: PeerTabPage(embedded: true),
        ),
      ],
    );
  }

  Peers _peersForTab(int tab) {
    switch (tab) {
      case 1:
        return gFFI.favoritePeersModel;
      case 2:
        return gFFI.lanPeersModel;
      case 3:
        return gFFI.abModel.peersModel;
      case 4:
        return gFFI.groupModel.peersModel;
      case 0:
      default:
        return gFFI.recentPeersModel;
    }
  }

  Peer? _featuredPeer(PeerTabModel tabModel, Peers peers) {
    if (tabModel.selectedPeers.isNotEmpty) {
      return tabModel.selectedPeers.first;
    }
    Peer? pick(List<Peer> list) {
      for (final peer in list) {
        if (peer.id.isNotEmpty && peer.online) return peer;
      }
      for (final peer in list) {
        if (peer.id.isNotEmpty) return peer;
      }
      return null;
    }

    final fromTab = pick(peers.peers);
    if (fromTab != null) return fromTab;
    for (final source in [
      gFFI.recentPeersModel.peers,
      gFFI.favoritePeersModel.peers,
      gFFI.lanPeersModel.peers,
      gFFI.abModel.peersModel.peers,
      gFFI.groupModel.peersModel.peers,
    ]) {
      final p = pick(source);
      if (p != null) return p;
    }
    return null;
  }

  String _peerName(Peer peer) {
    final candidates = [peer.alias, peer.hostname, peer.username, peer.getId()];
    for (final candidate in candidates) {
      if (candidate.trim().isNotEmpty) return candidate;
    }
    return peer.getId();
  }

  Widget _buildPeerWatcher(Widget Function(Peer? peer) builder) {
    final tabModel = Provider.of<PeerTabModel>(context);
    final peers = _peersForTab(tabModel.currentTab);
    return AnimatedBuilder(
      animation: Listenable.merge([tabModel, peers]),
      builder: (context, child) => builder(_featuredPeer(tabModel, peers)),
    );
  }

  /// Callback for the connect button.
  /// Connects to the selected peer.
  void onConnect(
      {bool isFileTransfer = false,
      bool isViewCamera = false,
      bool isTerminal = false,
      bool isTcpTunneling = false}) {
    var id = _idController.id;
    connect(context, id,
        isFileTransfer: isFileTransfer,
        isViewCamera: isViewCamera,
        isTerminal: isTerminal,
        isTcpTunneling: isTcpTunneling,
        password: _smartPasteVerificationCode);
    _smartPasteVerificationCode = null;
  }

  MenuEntrySubMenu<String> _requestApprovalMenu(BuildContext context) {
    MenuEntryButton<String> action(String title,
            {bool isFileTransfer = false,
            bool isViewCamera = false,
            bool isTerminal = false,
            bool isTcpTunneling = false}) =>
        MenuEntryButton<String>(
          childBuilder: (style) => Text(translate(title), style: style),
          proc: () => connect(context, _idController.id,
              loginMethod: 'request-approval',
              isFileTransfer: isFileTransfer,
              isViewCamera: isViewCamera,
              isTerminal: isTerminal,
              isTcpTunneling: isTcpTunneling),
          padding: EdgeInsets.symmetric(horizontal: kDesktopMenuPadding.left),
          dismissOnClicked: true,
        );

    return MenuEntrySubMenu<String>(
      text: translate('Request approval'),
      dismissParentOnCanceled: true,
      padding: EdgeInsets.symmetric(horizontal: kDesktopMenuPadding.left),
      arrowScale: MenuConfig.iconScale,
      entries: [
        action('Connect'),
        action('Transfer file', isFileTransfer: true),
        if (!isViewCameraMenuHidden()) action('View camera', isViewCamera: true),
        if (!isTerminalMenuHidden())
          action('${translate('Terminal')} (beta)', isTerminal: true),
        if (isDesktop && !isTcpTunnelingMenuHidden())
          action('TCP tunneling', isTcpTunneling: true),
      ],
    );
  }

  Widget _buildRemoteIdAutocomplete(BuildContext context) {
    final theme = Theme.of(context);
    final textColor = theme.textTheme.titleLarge?.color;
    return RawAutocomplete<Peer>(
      optionsBuilder: (TextEditingValue textEditingValue) {
        if (textEditingValue.text == '') {
          _autocompleteOpts = const Iterable<Peer>.empty();
        } else if (_allPeersLoader.peers.isEmpty &&
            !_allPeersLoader.isPeersLoaded) {
          Peer emptyPeer = Peer(
            id: '',
            username: '',
            hostname: '',
            alias: '',
            platform: '',
            tags: [],
            hash: '',
            password: '',
            forceAlwaysRelay: false,
            rdpPort: '',
            rdpUsername: '',
            loginName: '',
            device_group_name: '',
            note: '',
          );
          _autocompleteOpts = [emptyPeer];
        } else {
          String textWithoutSpaces = textEditingValue.text.replaceAll(" ", "");
          if (int.tryParse(textWithoutSpaces) != null) {
            textEditingValue = TextEditingValue(
              text: textWithoutSpaces,
              selection: textEditingValue.selection,
            );
          }
          String textToFind = textEditingValue.text.toLowerCase();
          _autocompleteOpts = _allPeersLoader.peers
              .where((peer) =>
                  peer.id.toLowerCase().contains(textToFind) ||
                  peer.username.toLowerCase().contains(textToFind) ||
                  peer.hostname.toLowerCase().contains(textToFind) ||
                  peer.alias.toLowerCase().contains(textToFind))
              .toList();
          _allPeersLoader.queryOnlines(_autocompleteOpts);
        }
        return _autocompleteOpts;
      },
      focusNode: _idFocusNode,
      textEditingController: _idEditingController,
      fieldViewBuilder: (
        BuildContext context,
        TextEditingController fieldTextEditingController,
        FocusNode fieldFocusNode,
        VoidCallback onFieldSubmitted,
      ) {
        updateTextAndPreserveSelection(
            fieldTextEditingController, _idController.text);
        return Obx(() => TextField(
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: TextInputType.visiblePassword,
              focusNode: fieldFocusNode,
              style: const TextStyle(
                fontFamily: 'WorkSans',
                fontSize: 16,
                height: 1.4,
              ),
              maxLines: 1,
              cursorColor: textColor,
              decoration: InputDecoration(
                filled: true,
                fillColor: theme.colorScheme.background,
                isDense: true,
                counterText: '',
                hintText: _idInputFocused.value
                    ? null
                    : translate('Enter Remote ID'),
                hintStyle: TextStyle(color: textColor?.withOpacity(0.4)),
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 13),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(
                      color: theme.dividerColor.withOpacity(0.25)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(
                      color: theme.dividerColor.withOpacity(0.25)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: MyTheme.accent, width: 1.4),
                ),
              ),
              controller: fieldTextEditingController,
              inputFormatters: [IDTextInputFormatter()],
              onChanged: (v) {
                _idController.id = v;
                _smartPasteVerificationCode = null;
              },
              onSubmitted: (_) {
                onConnect();
              },
            ).workaroundFreezeLinuxMint());
      },
      onSelected: (option) {
        setState(() {
          _idController.id = option.id;
          FocusScope.of(context).unfocus();
        });
      },
      optionsViewBuilder: (BuildContext context,
          AutocompleteOnSelected<Peer> onSelected, Iterable<Peer> options) {
        options = _autocompleteOpts;
        double maxHeight = options.length * 50;
        if (options.length == 1) {
          maxHeight = 52;
        } else if (options.length == 3) {
          maxHeight = 146;
        } else if (options.length == 4) {
          maxHeight = 193;
        }
        maxHeight = maxHeight.clamp(0, 200);

        return Align(
          alignment: Alignment.topLeft,
          child: Container(
              decoration: BoxDecoration(
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.3),
                    blurRadius: 5,
                    spreadRadius: 1,
                  ),
                ],
              ),
              child: ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: Material(
                    elevation: 4,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: maxHeight,
                        maxWidth: 420,
                      ),
                      child: _allPeersLoader.peers.isEmpty &&
                              !_allPeersLoader.isPeersLoaded
                          ? Container(
                              height: 80,
                              child: Center(
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ))
                          : Padding(
                              padding: const EdgeInsets.only(top: 5),
                              child: ListView(
                                children: options
                                    .map((peer) => AutocompletePeerTile(
                                        onSelect: () => onSelected(peer),
                                        peer: peer))
                                    .toList(),
                              ),
                            ),
                    ),
                  ))),
        );
      },
    );
  }

  Widget _buildMoreButton(BuildContext context) {
    final textColor = Theme.of(context).textTheme.titleLarge?.color;
    return Container(
      height: 44.0,
      width: 44.0,
      decoration: BoxDecoration(
        border: Border.all(
            color: Theme.of(context).dividerColor.withOpacity(0.3)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Center(
        child: StatefulBuilder(
          builder: (context, setState) {
            var offset = Offset(0, 0);
            return Obx(() => InkWell(
                  child: _menuOpen.value
                      ? Transform.rotate(
                          angle: pi,
                          child: Icon(IconFont.more,
                              size: 14, color: textColor?.withOpacity(0.7)),
                        )
                      : Icon(IconFont.more,
                          size: 14, color: textColor?.withOpacity(0.7)),
                  onTapDown: (e) {
                    offset = e.globalPosition;
                  },
                  onTap: () async {
                    _menuOpen.value = true;
                    final x = offset.dx;
                    final y = offset.dy;
                    await mod_menu.showMenu(
                      context: context,
                      position: RelativeRect.fromLTRB(x, y, x, y),
                      items: [
                        (
                          'Transfer file',
                          () => onConnect(isFileTransfer: true)
                        ),
                        if (!isViewCameraMenuHidden())
                          (
                            'View camera',
                            () => onConnect(isViewCamera: true)
                          ),
                        if (!isTerminalMenuHidden())
                          (
                            '${translate('Terminal')} (beta)',
                            () => onConnect(isTerminal: true)
                          ),
                        if (isDesktop && !isTcpTunnelingMenuHidden())
                          (
                            'TCP tunneling',
                            () => onConnect(isTcpTunneling: true)
                          ),
                      ]
                          .map<MenuEntryBase<String>>(
                              (e) => MenuEntryButton<String>(
                                    childBuilder: (TextStyle? style) => Text(
                                      translate(e.$1),
                                      style: style,
                                    ),
                                    proc: () => e.$2(),
                                    padding: EdgeInsets.symmetric(
                                        horizontal:
                                            kDesktopMenuPadding.left),
                                    dismissOnClicked: true,
                                  ))
                          .followedBy([
                            MenuEntryDivider<String>(),
                            _requestApprovalMenu(context),
                          ])
                          .map((e) => e.build(
                              context,
                              const MenuConfig(
                                  commonColor: CustomPopupMenuTheme.commonColor,
                                  height: CustomPopupMenuTheme.height,
                                  dividerHeight:
                                      CustomPopupMenuTheme.dividerHeight)))
                          .expand((i) => i)
                          .toList(),
                      elevation: 8,
                    ).then((_) {
                      _menuOpen.value = false;
                    });
                  },
                ));
          },
        ),
      ),
    );
  }
}
