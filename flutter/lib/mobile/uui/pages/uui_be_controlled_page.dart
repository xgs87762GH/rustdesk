import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common/feature_gates.dart';
import 'package:flutter_hbb/common/widgets/dialog.dart';
import 'package:flutter_hbb/common/widgets/dialogs.dart';
import 'package:flutter_hbb/mobile/uui/navigation.dart';
import 'package:flutter_hbb/mobile/uui/theme.dart';
import 'package:provider/provider.dart';

import '../../../common.dart';
import '../../../consts.dart';
import '../../../models/platform_model.dart';
import '../../../models/server_model.dart';
import '../../../utils/android_documents.dart';
import '../utils/date.dart';

/// Mobile "被控端" sub-page (inside the 服务 tab), aligned to the mobile UU
/// prototype: 4 states — 待机 / 请求 / 被控中 / 后台.
///
/// The state is driven by the real [ServerModel]: pending (unauthorized)
/// clients → 请求, authorized clients → 被控中, otherwise 待机. The 后台 state
/// cannot be detected from inside the app (it is what happens when the app is
/// backgrounded while the service keeps running), so it is only reachable in
/// debug builds through the state switcher (see [kDebugMode] usage in
/// `build`); release builds always render the real state.
class UuiBeControlledPage extends StatefulWidget {
  /// When true this page is the service tab root: the back arrow is hidden and
  /// the page refreshes the local ID / one-time password by itself.
  final bool root;

  const UuiBeControlledPage({Key? key, this.root = false}) : super(key: key);

  @override
  State<UuiBeControlledPage> createState() => _UuiBeControlledPageState();
}

enum _BeState { idle, request, active, bg }

const _autoRejectSeconds = 45;

class _UuiBeControlledPageState extends State<UuiBeControlledPage> {
  _BeState? _manualState;
  _BeState _lastRealState = _BeState.idle;
  // Effective state as of the last build; drives whether the 1s ticker needs
  // to rebuild at all (idle renders neither a clock nor a countdown).
  _BeState? _renderedState;
  Timer? _ticker;
  DateTime _now = DateTime.now();
  DateTime? _requestSince;
  int? _requestClientId;
  DateTime? _activeSince;
  int? _activeClientId;
  bool _autoRejected = false;
  int _ticks = 0;
  String _keepScreenOn = 'during-controlled';
  bool _floatingEnabled = true;

  @override
  void initState() {
    super.initState();
    _loadOptions();
    _syncClients();
    if (widget.root) _refreshId();
    gFFI.serverModel.addListener(_onServerChanged);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      _ticks++;
      // Options can be changed from the settings page while this page is
      // alive; refresh them at a low rate instead of on every build.
      if (_ticks % 5 == 0) {
        _loadOptions();
        // As the tab root nobody else polls the local ID (the legacy
        // ServerPage used to do it every 3s).
        if (widget.root) _refreshId();
      }
      // Skip the full-page rebuild while in standby: only 请求 / 被控中 /
      // 后台 render elapsed time, countdown or clock.
      if (_renderedState != null && _renderedState != _BeState.idle) {
        setState(() => _now = DateTime.now());
      }
      _maybeAutoReject();
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    gFFI.serverModel.removeListener(_onServerChanged);
    super.dispose();
  }

  void _refreshId() {
    // Fire and forget: the result is delivered through ServerModel's
    // [serverId] / [serverPasswd] ValueNotifiers.
    gFFI.serverModel.fetchID();
  }

  void _loadOptions() {
    _keepScreenOn = bind.mainGetLocalOption(key: kOptionKeepScreenOn);
    _floatingEnabled =
        bind.mainGetLocalOption(key: kOptionDisableFloatingWindow) != 'Y';
  }

  void _onServerChanged() {
    if (!mounted) return;
    final model = gFFI.serverModel;
    _syncClients();
    final real = _realState(model);
    if (real != _lastRealState) {
      _lastRealState = real;
      _manualState = null;
    }
  }

  /// Keeps the per-request / per-session timestamps in sync with the real
  /// client list. Called from [initState] and the model listener — never from
  /// `build`.
  void _syncClients() {
    final model = gFFI.serverModel;
    final now = DateTime.now();
    final pending = _pendingClient(model);
    if (pending == null) {
      _requestClientId = null;
      _requestSince = null;
      _autoRejected = false;
    } else if (_requestClientId != pending.id) {
      _requestClientId = pending.id;
      _requestSince = now;
      _autoRejected = false;
    }
    final active = _activeClient(model);
    if (active == null) {
      _activeClientId = null;
      _activeSince = null;
    } else if (_activeClientId != active.id) {
      _activeClientId = active.id;
      _activeSince = now;
    }
  }

  /// Auto-rejects a pending request after [_autoRejectSeconds]. Driven by the
  /// one-second ticker so it never fires from `build`.
  void _maybeAutoReject() {
    final model = gFFI.serverModel;
    final pending = _pendingClient(model);
    final since = _requestSince;
    if (pending == null || since == null || _autoRejected) return;
    // Use the wall clock directly: while idle the ticker does not update _now,
    // so a cached _now could be stale when a request first appears.
    if (DateTime.now().difference(since).inSeconds < _autoRejectSeconds) return;
    _autoRejected = true;
    model.sendLoginResponse(pending, false);
  }

  _BeState _realState(ServerModel model) {
    final pending =
        model.clients.where((c) => !c.authorized && !c.disconnected).toList();
    if (pending.isNotEmpty) return _BeState.request;
    final active =
        model.clients.where((c) => c.authorized && !c.disconnected).toList();
    if (active.isNotEmpty) return _BeState.active;
    return _BeState.idle;
  }

  Client? _pendingClient(ServerModel model) {
    for (final c in model.clients) {
      if (!c.authorized && !c.disconnected) return c;
    }
    return null;
  }

  Client? _activeClient(ServerModel model) {
    for (final c in model.clients) {
      if (c.authorized && !c.disconnected) return c;
    }
    return null;
  }

  /// Placeholder client used when the 请求 / 被控中 tabs are previewed without
  /// a real connection. Its id is -1 so actions never touch a real session.
  Client _previewClient({bool authorized = false}) {
    return Client(-1, authorized, false, false, 'Laptop-8F2A', '893 471 025',
        false, true, true);
  }

  void _previewHint() {
    showToast(translate('(Preview)'));
  }

  // ---------------------------------------------------------------------------
  // Building blocks
  // ---------------------------------------------------------------------------

  Widget _sectionHeader(UuiMobileTheme theme, String title,
      {String? trailing}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(title,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: theme.text)),
          ),
          if (trailing != null)
            Text(trailing,
                style: TextStyle(fontSize: 11.5, color: theme.muted)),
        ],
      ),
    );
  }

  Widget _navRow(
    UuiMobileTheme theme, {
    required IconData icon,
    required String label,
    String? value,
    VoidCallback? onTap,
  }) {
    final enabled = onTap != null;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: theme.accentSoft,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon,
                  size: 17, color: enabled ? theme.accent : theme.muted),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(label,
                  style: TextStyle(
                      fontSize: 13.5,
                      color: enabled ? theme.text : theme.muted)),
            ),
            if (value != null)
              Text(value, style: TextStyle(fontSize: 11.5, color: theme.muted)),
            Icon(Icons.chevron_right_rounded, size: 18, color: theme.muted),
          ],
        ),
      ),
    );
  }

  Widget _switchRow(
    UuiMobileTheme theme, {
    required IconData icon,
    required String label,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: theme.accentSoft,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 17, color: theme.accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(label,
                style: TextStyle(fontSize: 13.5, color: theme.text)),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ],
      ),
    );
  }

  Widget _pillButton(
    UuiMobileTheme theme,
    String label, {
    Color? bg,
    Color? fg,
    VoidCallback? onTap,
    bool outlined = false,
  }) {
    final background = bg ?? (outlined ? Colors.transparent : theme.panel);
    final foreground = fg ?? theme.text;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(18),
          border: outlined ? Border.all(color: theme.line) : null,
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w600, color: foreground)),
      ),
    );
  }

  String _statusLabel(ServerModel model) {
    if (!model.isStart) return translate('Service is not running');
    if (model.connectStatus == 0) return translate('connecting_status');
    if (model.connectStatus == -1) return translate('not_ready_status');
    return translate('Ready');
  }

  Color _statusColor(ServerModel model, UuiMobileTheme theme) {
    if (!model.isStart || model.connectStatus <= 0) return theme.amber;
    return theme.green;
  }

  // ---------------------------------------------------------------------------
  // States
  // ---------------------------------------------------------------------------

  List<Widget> _idleBody(ServerModel model, UuiMobileTheme theme) {
    final statusText = _statusLabel(model);
    final statusColor = _statusColor(model, theme);
    final id = model.serverId.value.text;
    final passwd = model.serverPasswd.value.text;

    void copyAndShare() {
      if (!model.hasId) return;
      final text = '${translate('ID')}: ${id.trim()}\n'
          '${translate('One-time Password')}: ${passwd.trim()}';
      Clipboard.setData(ClipboardData(text: text));
      showToast(translate('Copied'));
    }

    final perms = <List<Object>>[
      [translate('Screen Capture'), model.mediaOk],
      [translate('Input Control'), model.inputOk],
      [translate('Transfer file'), model.fileOk],
      [translate('Audio Capture'), model.audioOk],
      [translate('Enable clipboard'), model.clipboardOk],
    ];
    final authorizedCount = perms.where((p) => p[1] == true).length;

    // Shared policy gates (see common/feature_gates.dart): the card must not
    // bypass build-option locks (disable-settings, hide-security-settings,
    // disable-change-id, disable-change-permanent-password, fixed options) or
    // offer password entries when the peer is set to "accept via click" only.
    // Change Path is an Android-only feature.
    final showOneTime =
        canShowOneTimePassword(model.approveMode, model.verificationMethod);
    final localSettingsLocked = !canEditLocalSecuritySettings();
    final hideStopService = hideStopServiceOnAndroid();
    final tmpEntries = canShowTemporaryPasswordEntries(
        model.approveMode, model.verificationMethod);

    final localSettingsRows = <Widget>[
      if (canShowChangeId())
        _navRow(theme,
            icon: Icons.badge_outlined,
            label: translate('Change ID'),
            onTap: canChangeId(model.connectStatus)
                ? () => changeIdDialog()
                : null),
      if (canShowPermanentPasswordEntry(
          model.approveMode, model.verificationMethod))
        _navRow(theme,
            icon: Icons.key_outlined,
            label: translate('Set permanent password'),
            onTap: () => setPasswordDialog()),
      if (tmpEntries)
        _navRow(theme,
            icon: Icons.password_outlined,
            label: translate('One-time password length'),
            onTap: () => setTemporaryPasswordLengthDialog(gFFI.dialogManager)),
      if (tmpEntries)
        _navRow(theme,
            icon: Icons.numbers_rounded,
            label: translate('Numeric one-time password'),
            value: model.allowNumericOneTimePassword
                ? translate('On')
                : translate('Off'),
            onTap: canEditNumericOneTimePassword()
                ? () {
                    model.switchAllowNumericOneTimePassword();
                    model.updatePasswordModel();
                  }
                : null),
      if (isAndroid)
        _navRow(theme,
            icon: Icons.folder_outlined,
            label: translate('Change Path'),
            onTap: _changePath),
    ];

    return [
      // Blue gradient "本机被控信息" card.
      Container(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF2B6FF7), Color(0xFF5A98FF)],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(translate('Local be-controlled info'),
                      style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Colors.white)),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.22),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: model.isStart ? Colors.white : statusColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(statusText,
                          style: const TextStyle(
                              fontSize: 11, color: Colors.white)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(translate('ID'),
                style: TextStyle(
                    fontSize: 11, color: Colors.white.withOpacity(0.85))),
            const SizedBox(height: 2),
            Row(
              children: [
                Expanded(
                  child: Text(id,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1,
                          color: Colors.white)),
                ),
                _glassIcon(Icons.copy_rounded, () {
                  if (!model.hasId) return;
                  Clipboard.setData(ClipboardData(text: id.trim()));
                  showToast(translate('Copied'));
                }),
              ],
            ),
            const SizedBox(height: 12),
            Text(translate('One-time Password'),
                style: TextStyle(
                    fontSize: 11, color: Colors.white.withOpacity(0.85))),
            const SizedBox(height: 2),
            Row(
              children: [
                Expanded(
                  child: Text(passwd,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1,
                          color: Colors.white)),
                ),
                // Same gate as the legacy ServerInfo card: when the peer only
                // accepts a permanent password (or click), `serverPasswd` is
                // "-" and refreshing / copying a one-time password is
                // meaningless.
                if (showOneTime) ...[
                  _glassIcon(Icons.refresh_rounded,
                      () => bind.mainUpdateTemporaryPassword()),
                  const SizedBox(width: 6),
                  _glassIcon(Icons.copy_rounded, () {
                    Clipboard.setData(ClipboardData(text: passwd.trim()));
                    showToast(translate('Copied'));
                  }),
                ],
              ],
            ),
            const SizedBox(height: 16),
            Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: copyAndShare,
                child: Container(
                  height: 42,
                  alignment: Alignment.center,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.copy_rounded, size: 16, color: theme.accent),
                      const SizedBox(width: 6),
                      Text(translate('Copy and share'),
                          style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: theme.accent)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),

      _sectionHeader(theme, translate('Permission status'),
          trailing: '$authorizedCount / ${perms.length}'),
      UuiMobileCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Column(
          children: perms.map((p) {
            final ok = p[1] == true;
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: ok ? theme.greenSoft : theme.amberSoft,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(Icons.shield_outlined,
                        size: 16, color: ok ? theme.green : theme.amber),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(p[0] as String,
                        style: TextStyle(fontSize: 13.5, color: theme.text)),
                  ),
                  Text(
                    translate(ok ? 'Authorized' : 'Not authorized'),
                    style: TextStyle(
                        fontSize: 12, color: ok ? theme.green : theme.amber),
                  ),
                ],
              ),
            );
          }).toList(),
        ),
      ),

      if (!localSettingsLocked && localSettingsRows.isNotEmpty) ...[
        _sectionHeader(theme, translate('Local settings')),
        UuiMobileCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          child: Column(
            children: localSettingsRows,
          ),
        ),
      ],

      const SizedBox(height: 10),
      UuiMobileCard(
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                model.isStart
                    ? translate('Background service running')
                    : translate('Service is not running'),
                style: TextStyle(fontSize: 12, color: theme.secondary),
              ),
            ),
            if (!hideStopService)
              _pillButton(theme,
                  translate(model.isStart ? 'Stop service' : 'Start service'),
                  outlined: true, onTap: () => model.toggleService()),
          ],
        ),
      ),
    ];
  }

  Widget _glassIcon(IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.2),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Icon(icon, size: 16, color: Colors.white),
      ),
    );
  }

  Future<void> _changePath() async {
    if (!isAndroid) return;
    try {
      final selected = await AndroidDocuments.selectFolder(share: true);
      if (selected != null) {
        await bind.setLocalFlutterOption(
            k: 'android-file-transfer-folder-setup', v: 'Y');
        showToast(AndroidDocuments.displayPath(selected['path'] as String));
      }
    } catch (e) {
      showToast(e.toString());
    }
  }

  List<Widget> _requestBody(
      ServerModel model, Client client, UuiMobileTheme theme) {
    // Preview clients (debug-only state switcher) animate a synthetic
    // countdown; real requests use the timestamp captured in [_syncClients].
    final preview = client.id <= 0;
    final elapsed = preview
        ? _now.millisecondsSinceEpoch ~/ 1000
        : _now.difference(_requestSince ?? _now).inSeconds;
    final remaining = preview
        ? _autoRejectSeconds - (elapsed % _autoRejectSeconds)
        : (_autoRejectSeconds - elapsed).clamp(0, _autoRejectSeconds);
    final progress = remaining / _autoRejectSeconds;

    return [
      UuiMobileCard(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: theme.accentSoft,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.person_outline_rounded,
                      size: 26, color: theme.accent),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(client.peerId.isEmpty ? client.name : client.peerId,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: theme.text)),
                      const SizedBox(height: 3),
                      Text(
                          translate('Requesting remote control of this device'),
                          style:
                              TextStyle(fontSize: 12, color: theme.secondary)),
                    ],
                  ),
                ),
                if (client.incomingVoiceCall || client.inVoiceCall)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: theme.accentSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(translate('Voice call'),
                        style: TextStyle(fontSize: 11, color: theme.accent)),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: theme.line.withOpacity(0.45),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                () {
                  final head = translate(
                      'The partner will get the following permissions and cannot view or control this device before you tap Accept');
                  // Pick the separator from the translated text: the Chinese
                  // translation already ends with a full-width colon, English
                  // needs ": " rather than a CJK colon.
                  final sep = head.endsWith('：')
                      ? ''
                      : head.endsWith(':')
                          ? ' '
                          : RegExp(r'[\u4e00-\u9fff]').hasMatch(head)
                              ? '：'
                              : ': ';
                  return '$head$sep${translate('Screen, input control, file transfer, audio capture, clipboard')}';
                }(),
                style: TextStyle(
                    fontSize: 12, color: theme.secondary, height: 1.7),
              ),
            ),
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 5,
                backgroundColor: theme.line,
                valueColor: AlwaysStoppedAnimation<Color>(theme.accent),
              ),
            ),
            const SizedBox(height: 8),
            Text('${translate('Auto reject in')} ${remaining}s',
                style: TextStyle(fontSize: 11, color: theme.muted)),
            const SizedBox(height: 14),
            UuiMobileCta(
              translate('Accept connection'),
              icon: Icons.lock_open_rounded,
              onTap: preview
                  ? _previewHint
                  : () => model.sendLoginResponse(client, true),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: preview
                        ? _previewHint
                        : () => model.sendLoginResponse(client, false),
                    child: Text(translate('Reject')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: preview
                        ? _previewHint
                        : () {
                            bind.cmCloseConnection(connId: client.id);
                            gFFI.invokeMethod('cancel_notification', client.id);
                          },
                    child: Text(translate('Disconnect')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _activeBody(
      ServerModel model, Client client, UuiMobileTheme theme) {
    final dur = uuiFormatDuration(_now.difference(_activeSince ?? _now));
    final peer = client.peerId.isEmpty ? client.name : client.peerId;

    void endSession() {
      if (client.id <= 0) {
        _previewHint();
        return;
      }
      bind.cmCloseConnection(connId: client.id);
      gFFI.invokeMethod('cancel_notification', client.id);
    }

    const tiles = <IconData>[
      Icons.videocam_outlined,
      Icons.folder_outlined,
      Icons.chat_bubble_outline_rounded,
      Icons.extension_outlined,
      Icons.lan_outlined,
      Icons.settings_outlined,
      Icons.info_outline_rounded,
      Icons.desktop_windows_outlined,
    ];

    return [
      // Green "正在被控制" status bar.
      Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        decoration: BoxDecoration(
          color: theme.greenSoft,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Container(
              width: 9,
              height: 9,
              decoration:
                  BoxDecoration(color: theme.green, shape: BoxShape.circle),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                '${translate('Being controlled by')} $peer · $dur',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: theme.green),
              ),
            ),
            _pillButton(theme, translate('End control'),
                bg: Colors.white, fg: theme.red, onTap: endSession),
          ],
        ),
      ),
      const SizedBox(height: 12),

      // Dark preview card: "对方正在查看此屏幕".
      Container(
        height: 330,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF335FD6), Color(0xFF182C6B)],
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.35),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(translate('The partner is viewing this screen'),
                      style:
                          const TextStyle(fontSize: 11, color: Colors.white)),
                ),
                const Spacer(),
                Text(uuiFormatClock(_now),
                    style: TextStyle(
                        fontSize: 11, color: Colors.white.withOpacity(0.85))),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Wrap(
                spacing: 14,
                runSpacing: 14,
                alignment: WrapAlignment.center,
                // Purely decorative (no callbacks): plain low-opacity icons so
                // they do not read as tappable buttons.
                children: tiles
                    .map((icon) => Icon(icon,
                        color: Colors.white.withOpacity(0.55), size: 22))
                    .toList(),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                        color: Colors.white, shape: BoxShape.circle)),
                const SizedBox(width: 6),
                Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.4),
                        shape: BoxShape.circle)),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),

      UuiMobileCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        child: Column(
          children: [
            _switchRow(theme,
                icon: Icons.visibility_off_outlined,
                label: translate('Privacy mode'),
                value: client.privacyMode,
                onChanged: null),
            _switchRow(theme,
                icon: Icons.mouse_outlined,
                label: translate('Input Control'),
                value: model.inputOk,
                onChanged: (_) => model.toggleInput()),
            _switchRow(theme,
                icon: Icons.folder_outlined,
                label: translate('Transfer file'),
                value: model.fileOk,
                onChanged: (_) => model.toggleFile()),
            _switchRow(theme,
                icon: Icons.mic_none_rounded,
                label: translate('Audio Capture'),
                value: model.audioOk,
                onChanged: (_) => model.toggleAudio()),
            _switchRow(theme,
                icon: Icons.content_paste_outlined,
                label: translate('Enable clipboard'),
                value: model.clipboardOk,
                onChanged: (_) => model.toggleClipboard()),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Material(
        color: theme.red,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: endSession,
          child: Container(
            height: 46,
            alignment: Alignment.center,
            child: Text(translate('End remote control'),
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600)),
          ),
        ),
      ),
    ];
  }

  List<Widget> _bgBody(
      BuildContext context, ServerModel model, UuiMobileTheme theme) {
    final now = _now;
    final pending = _pendingClient(model);
    final keepOn = _keepScreenOn;
    final keepLabel = keepOn == 'never'
        ? translate('Never')
        : keepOn == 'service-on'
            ? translate('During service is on')
            : translate('During controlled');
    final floatingOn = _floatingEnabled;
    final hideStopService = hideStopServiceOnAndroid();
    return [
      Container(
        constraints: const BoxConstraints(minHeight: 460),
        padding: const EdgeInsets.fromLTRB(18, 24, 18, 20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1B3C8C), Color(0xFF0E2152)],
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              children: [
                Text(uuiFormatClock(now),
                    style: const TextStyle(
                        fontSize: 62,
                        fontWeight: FontWeight.w300,
                        color: Colors.white)),
                const SizedBox(height: 4),
                Text(uuiFormatDate(context, now),
                    style: TextStyle(
                        fontSize: 13, color: Colors.white.withOpacity(0.85))),
              ],
            ),
            UuiMobileCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: theme.accentSoft,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Icon(Icons.shield_outlined,
                            size: 17, color: theme.accent),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          translate(model.isStart
                              ? 'RustDesk background service is running'
                              : 'Service is not running'),
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: theme.text),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    translate(
                        'Battery optimization is ignored and background keep-alive is on; even when the screen is locked you can still receive and confirm remote control requests'),
                    style: TextStyle(
                        fontSize: 12, color: theme.secondary, height: 1.7),
                  ),
                  const SizedBox(height: 12),
                  if (!(hideStopService && model.isStart && pending == null))
                    UuiMobileCta(
                      translate(pending != null
                          ? 'View connection request'
                          : model.isStart
                              ? 'Stop service'
                              : 'Start service'),
                      icon: pending != null
                          ? Icons.notifications_active_outlined
                          : model.isStart
                              ? Icons.stop_rounded
                              : Icons.play_arrow_rounded,
                      onTap: () {
                        if (pending != null) {
                          // Only reachable from the debug-only 后台 preview.
                          if (kDebugMode) {
                            setState(() => _manualState = _BeState.request);
                          }
                        } else {
                          model.toggleService();
                        }
                      },
                    ),
                ],
              ),
            ),
            Text(
              '${translate('Keep screen on')}: $keepLabel · '
              '${translate('Floating window')}: ${translate(floatingOn ? 'On' : 'Off')}',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 11, color: Colors.white.withOpacity(0.75)),
            ),
          ],
        ),
      ),
    ];
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = UuiMobileTheme.of(context);
    return ChangeNotifierProvider.value(
      value: gFFI.serverModel,
      child: Consumer<ServerModel>(
        builder: (context, model, _) {
          final real = _realState(model);
          final state = (kDebugMode ? _manualState : null) ?? real;
          // Entering a non-idle state is driven by Consumer<ServerModel>, not
          // by this State's ticker, so _now may still be stale from before a
          // long idle period. Refresh it on state transitions so session
          // durations / countdowns never start negative or expired.
          if (state != _renderedState) _now = DateTime.now();
          _renderedState = state;

          final pending = _pendingClient(model);
          final active = _activeClient(model);

          List<Widget> body;
          if (state == _BeState.request) {
            body = _requestBody(model, pending ?? _previewClient(), theme);
          } else if (state == _BeState.active) {
            body = _activeBody(
                model, active ?? _previewClient(authorized: true), theme);
          } else if (state == _BeState.bg) {
            body = _bgBody(context, model, theme);
          } else {
            body = _idleBody(model, theme);
          }

          return Container(
            color: theme.bg,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                Row(
                  children: [
                    if (!widget.root) ...[
                      IconButton(
                        onPressed: () => uuiMobileBeControlled.value = false,
                        icon: Icon(Icons.arrow_back_ios_new_rounded,
                            size: 20, color: theme.text),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                            width: 32, height: 32),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(translate('Be controlled'),
                              style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: theme.text)),
                          const SizedBox(height: 2),
                          Text(
                              translate(
                                  'Local info, permissions and connection status'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 11.5, color: theme.secondary)),
                        ],
                      ),
                    ),
                  ],
                ),
                if (kDebugMode) ...[
                  const SizedBox(height: 12),
                  _stateSwitcher(theme, state, real),
                ],
                const SizedBox(height: 12),
                ...body,
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _stateSwitcher(UuiMobileTheme theme, _BeState state, _BeState real) {
    final items = <(_BeState, String)>[
      (_BeState.idle, translate('Standby')),
      (_BeState.request, translate('Request')),
      (_BeState.active, translate('Being controlled')),
      (_BeState.bg, translate('Background')),
    ];
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: theme.line.withOpacity(0.55),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: items.map((it) {
          final selected = it.$1 == state;
          return Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(9),
              onTap: () => setState(() => _manualState = it.$1),
              child: Container(
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? theme.panel : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  it.$2,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    color: selected ? theme.text : theme.secondary,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
