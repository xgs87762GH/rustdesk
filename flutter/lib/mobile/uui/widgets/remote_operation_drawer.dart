import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/shared_state.dart';
import 'package:flutter_hbb/common/widgets/dialog.dart';
import 'package:flutter_hbb/common/widgets/toolbar.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:get/get.dart';

enum _OpPanel { op, display, security, peripheral, more }

/// Right-side "操作" drawer matching the prototype's remote screen:
/// top-level panel with 屏幕触控·鼠标指针 / 显示鼠标按键 and
/// 显示 / 安全 / 外设 / 更多 sub-panels. Scrolls with a visible scrollbar.
class RemoteOperationDrawer extends StatefulWidget {
  const RemoteOperationDrawer({
    Key? key,
    required this.ffi,
    required this.peerId,
    required this.onClose,
    required this.showMouseButtons,
    required this.onShowMouseButtonsChanged,
    required this.onDisconnect,
    this.onChat,
    this.onActions,
  }) : super(key: key);

  final FFI ffi;
  final String peerId;
  final VoidCallback onClose;
  final bool showMouseButtons;
  final ValueChanged<bool> onShowMouseButtonsChanged;
  final VoidCallback onDisconnect;
  final VoidCallback? onChat;
  final VoidCallback? onActions;

  static const double width = 300;

  @override
  State<RemoteOperationDrawer> createState() => _RemoteOperationDrawerState();
}

class _RemoteOperationDrawerState extends State<RemoteOperationDrawer> {
  _OpPanel _panel = _OpPanel.op;
  final _scrollController = ScrollController();

  bool _loaded = false;
  List<TRadioMenu<String>> _viewStyleRadios = [];
  List<TRadioMenu<String>> _imageQualityRadios = [];
  List<TRadioMenu<String>> _codecRadios = [];
  final RxString _viewStyleValue = ''.obs;
  final RxString _imageQualityValue = ''.obs;
  final RxString _codecValue = ''.obs;
  List<TToggleMenu> _cursorToggles = [];
  List<RxBool> _cursorValues = [];
  List<TToggleMenu> _displayToggles = [];
  List<RxBool> _displayValues = [];

  FFI get ffi => widget.ffi;
  FfiModel get ffiModel => ffi.ffiModel;
  bool get _touchMode => ffiModel.touchMode;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadOptions());
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadOptions() async {
    if (_loaded) return;
    try {
      final vs = await toolbarViewStyle(context, widget.peerId, ffi);
      if (!mounted) return;
      final iq = await toolbarImageQuality(context, widget.peerId, ffi);
      if (!mounted) return;
      final cc = await toolbarCodec(context, widget.peerId, ffi);
      if (!mounted) return;
      final cur = await toolbarCursor(context, widget.peerId, ffi);
      if (!mounted) return;
      final disp = await toolbarDisplayToggle(context, widget.peerId, ffi);
      if (!mounted) return;
      setState(() {
        _viewStyleRadios = vs;
        _imageQualityRadios = iq;
        _codecRadios = cc;
        _viewStyleValue.value = vs.isNotEmpty ? vs.first.groupValue : '';
        _imageQualityValue.value = iq.isNotEmpty ? iq.first.groupValue : '';
        _codecValue.value = cc.isNotEmpty ? cc.first.groupValue : '';
        _cursorToggles = cur;
        _cursorValues = cur.map((e) => e.value.obs).toList();
        _displayToggles = disp;
        _displayValues = disp.map((e) => e.value.obs).toList();
        _loaded = true;
      });
    } catch (e) {
      debugPrint('Failed to load remote options: $e');
    }
  }

  void _setTouchMode(bool touch) {
    if (ffiModel.isPeerAndroid) return;
    ffiModel.setTouchMode(touch);
    bind.mainSetLocalOption(key: kOptionTouchMode, value: touch ? 'Y' : 'N');
    setState(() {});
  }

  void _openPanel(_OpPanel panel) {
    setState(() => _panel = panel);
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Keep the drawer usable on narrow phones instead of covering the whole
    // canvas (300dp on a 360dp screen is 83%).
    final width = math.min(
        RemoteOperationDrawer.width, MediaQuery.of(context).size.width * 0.82);
    return Container(
      width: width,
      color: const Color(0xE61B1D22),
      child: Column(
        children: [
          _buildHeader(),
          Expanded(
            child: Scrollbar(
              controller: _scrollController,
              thumbVisibility: true,
              child: SingleChildScrollView(
                controller: _scrollController,
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
                child: _buildBody(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _panelTitle() {
    switch (_panel) {
      case _OpPanel.op:
        return translate('Operation');
      case _OpPanel.display:
        return translate('Display');
      case _OpPanel.security:
        return translate('Security');
      case _OpPanel.peripheral:
        return translate('Peripheral');
      case _OpPanel.more:
        return translate('More');
    }
  }

  Widget _buildHeader() {
    final isRoot = _panel == _OpPanel.op;
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0x33FFFFFF))),
      ),
      child: Row(
        children: [
          if (!isRoot)
            IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.white, size: 20),
              onPressed: () => _openPanel(_OpPanel.op),
            ),
          Expanded(
            child: Text(
              _panelTitle(),
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w600),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, color: Colors.white, size: 20),
            onPressed: widget.onClose,
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    switch (_panel) {
      case _OpPanel.op:
        return _buildOpPanel();
      case _OpPanel.display:
        return _buildDisplayPanel();
      case _OpPanel.security:
        return _buildSecurityPanel();
      case _OpPanel.peripheral:
        return _buildPeripheralPanel();
      case _OpPanel.more:
        return _buildMorePanel();
    }
  }

  // ---------------- 操作 (root) ----------------

  Widget _buildOpPanel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _card(
          children: [
            _segmented(
              labels: [translate('Screen touch'), translate('Mouse pointer')],
              selected: _touchMode ? 0 : 1,
              onChanged: (i) => _setTouchMode(i == 0),
            ),
            const SizedBox(height: 8),
            _row(
              label: translate('Show mouse buttons'),
              trailing: _toggle(
                  widget.showMouseButtons, widget.onShowMouseButtonsChanged),
              onTap: () =>
                  widget.onShowMouseButtonsChanged(!widget.showMouseButtons),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                _touchMode
                    ? translate(
                        'Tap where you point to click (left); long-press for right click')
                    : translate(
                        'Slide your finger to move the pointer; double-tap for left click, long-press for right click'),
                style: const TextStyle(
                    color: Color(0xFF8E96A3), fontSize: 11, height: 1.5),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _card(
          padding: EdgeInsets.zero,
          children: [
            _linkRow(
                const Icon(Icons.desktop_windows_outlined,
                    color: Colors.white70, size: 20),
                translate('Display'),
                () => _openPanel(_OpPanel.display)),
            _linkRow(
                const Icon(Icons.shield_outlined,
                    color: Colors.white70, size: 20),
                translate('Security'),
                () => _openPanel(_OpPanel.security)),
            _linkRow(
                const Icon(Icons.keyboard_outlined,
                    color: Colors.white70, size: 20),
                translate('Peripheral'),
                () => _openPanel(_OpPanel.peripheral)),
            _linkRow(
                const Icon(Icons.extension_outlined,
                    color: Colors.white70, size: 20),
                translate('More'),
                () => _openPanel(_OpPanel.more)),
          ],
        ),
      ],
    );
  }

  // ---------------- 显示 ----------------

  Widget _buildDisplayPanel() {
    if (!_loaded) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(
            child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2))),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_viewStyleRadios.isNotEmpty) ...[
          _groupTitle(translate('Display mode')),
          ..._radioGroup(_viewStyleRadios, _viewStyleValue),
        ],
        if (_imageQualityRadios.isNotEmpty) ...[
          _groupTitle(translate('Image quality')),
          ..._radioGroup(_imageQualityRadios, _imageQualityValue),
        ],
        if (_codecRadios.isNotEmpty) ...[
          _groupTitle(translate('Codec')),
          ..._radioGroup(_codecRadios, _codecValue),
        ],
        if (_cursorToggles.isNotEmpty)
          _card(children: _toggles(_cursorToggles, _cursorValues)),
        if (isMobile)
          _card(children: [
            _row(
              label: translate('Lock canvas'),
              trailing: _toggle(ffi.canvasModel.locked, (v) {
                ffi.canvasModel.setLocked(v);
                setState(() {});
              }),
              onTap: () {
                ffi.canvasModel.setLocked(!ffi.canvasModel.locked);
                setState(() {});
              },
            ),
          ]),
        if (_displayToggles.isNotEmpty)
          _card(children: _toggles(_displayToggles, _displayValues)),
      ],
    );
  }

  // ---------------- 安全 ----------------

  Widget _buildSecurityPanel() {
    final privacyState = PrivacyModeState.find(widget.peerId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Obx(() {
          // Read the reactive state so the list refreshes when privacy mode
          // changes.
          privacyState.value;
          final privacyModeList =
              toolbarPrivacyMode(privacyState, context, widget.peerId, ffi);
          if (privacyModeList.isEmpty) {
            return const SizedBox.shrink();
          }
          return _card(
            children: privacyModeList
                .map((e) => _row(
                      title: e.child,
                      trailing: _switchToggle(e),
                    ))
                .toList(),
          );
        }),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            translate(
                'Security options apply only to the current session and reset after disconnect.'),
            style: const TextStyle(
                color: Color(0xFF8E96A3), fontSize: 11, height: 1.5),
          ),
        ),
      ],
    );
  }

  // ---------------- 外设 ----------------

  Widget _buildPeripheralPanel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _card(children: [
          _row(
            label: translate('Keyboard and mouse'),
            trailing: _segmentedCompact(
              labels: [translate('Touch first'), translate('Pointer first')],
              selected: _touchMode ? 0 : 1,
              onChanged: (i) => _setTouchMode(i == 0),
            ),
          ),
        ]),
      ],
    );
  }

  // ---------------- 更多 ----------------

  Widget _buildMorePanel() {
    final hideRecording =
        bind.mainGetLocalOption(key: kOptionHideRecordingButton) == 'Y';
    final canRecord = !hideRecording &&
        (ffi.recordingModel.start ||
            ffiModel.permissions['recording'] != false);
    final showScreenshot =
        bind.mainGetBuildinOption(key: kOptionHideToolbarScreenshot) != 'Y' &&
            bind.sessionGetCommonSync(
                    sessionId: ffi.sessionId,
                    key: 'is_screenshot_supported',
                    param: '') ==
                'true';
    // Same gate as the shared toolbar: locking the remote session needs write
    // access and the peer to grant keyboard input.
    final canLock = !ffiModel.viewOnly && ffiModel.keyboard;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _card(
          padding: EdgeInsets.zero,
          children: [
            _linkRow(
                const Icon(Icons.apps_rounded,
                    color: Colors.white70, size: 20),
                translate('More'),
                widget.onActions),
            _linkRow(
                const Icon(Icons.chat_bubble_outline,
                    color: Colors.white70, size: 20),
                translate('Text chat'),
                widget.onChat),
            if (showScreenshot)
              _linkRow(
                  const Icon(Icons.screenshot_monitor,
                      color: Colors.white70, size: 20),
                  translate('Take screenshot'), _takeScreenshot),
          ],
        ),
        if (canRecord)
          AnimatedBuilder(
            animation: ffi.recordingModel,
            builder: (context, _) {
              final recording = ffi.recordingModel.start;
              return _card(children: [
                _row(
                  label: recording
                      ? translate('Stop session recording')
                      : translate('Start session recording'),
                  trailing:
                      _toggle(recording, (_) => ffi.recordingModel.toggle()),
                  onTap: () => ffi.recordingModel.toggle(),
                ),
              ]);
            },
          ),
        _card(
          padding: EdgeInsets.zero,
          children: [
            // Restart only exists on desktop peers and needs confirmation.
            if ([
              kPeerPlatformWindows,
              kPeerPlatformMacOS,
              kPeerPlatformLinux
            ].contains(ffiModel.pi.platform))
              _linkRow(
                  const Icon(Icons.restart_alt,
                      color: Colors.white70, size: 20),
                  translate('Restart remote device'),
                  () => showRestartRemoteDevice(ffiModel.pi, widget.peerId,
                      ffi.sessionId, ffi.dialogManager)),
            if (canLock)
              _linkRow(
                  const Icon(Icons.lock_outline,
                      color: Colors.white70, size: 20),
                  translate('Lock remote device'),
                  () => bind.sessionLockScreen(sessionId: ffi.sessionId)),
            _linkRow(
                const Icon(Icons.link_off, color: Color(0xFFFF8E8E), size: 20),
                translate('Disconnect'),
                widget.onDisconnect,
                danger: true),
          ],
        ),
      ],
    );
  }

  void _takeScreenshot() {
    // 30s cooldown shared with the desktop toolbar / shortcut: the core
    // `screenshot` event handler clears `timerScreenshot` as soon as the
    // response (or an error) arrives.
    if (ffiModel.timerScreenshot != null) return;
    if (ffiModel.pi.currentDisplay == kAllDisplayValue) {
      msgBox(
          ffi.sessionId,
          'custom-nook-nocancel-hasclose-info',
          'Take screenshot',
          'screenshot-merged-screen-not-supported-tip',
          '',
          ffi.dialogManager);
      return;
    }
    bind.sessionTakeScreenshot(
        sessionId: ffi.sessionId, display: ffiModel.pi.currentDisplay);
    ffiModel.timerScreenshot = Timer(const Duration(seconds: 30), () {
      ffiModel.timerScreenshot = null;
    });
  }

  // ---------------- shared widgets ----------------

  Widget _card({required List<Widget> children, EdgeInsetsGeometry? padding}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding:
          padding ?? const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0x14FFFFFF),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  Widget _groupTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 2),
      child: Text(
        title,
        style: const TextStyle(
            color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _row({
    Widget? leading,
    String? label,
    Widget? title,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          if (leading != null) ...[
            leading,
            const SizedBox(width: 8),
          ],
          Expanded(
            child: title ??
                Text(
                  label ?? '',
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
          ),
          if (trailing != null) trailing,
        ],
      ),
    );
    return onTap == null ? row : GestureDetector(onTap: onTap, child: row);
  }

  Widget _linkRow(Widget icon, String label, VoidCallback? onTap,
      {bool danger = false}) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
        child: Row(
          children: [
            icon,
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                    color: danger ? const Color(0xFFFF8E8E) : Colors.white,
                    fontSize: 13),
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.white38, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _toggle(bool value, ValueChanged<bool> onChanged) {
    return Switch(
      value: value,
      onChanged: onChanged,
      activeColor: MyTheme.accent,
    );
  }

  Widget _switchToggle(TToggleMenu e) {
    return Switch(
      value: e.value,
      onChanged: e.onChanged == null
          ? null
          : (v) {
              e.onChanged?.call(v);
              setState(() {});
            },
      activeColor: MyTheme.accent,
    );
  }

  Widget _segmented({
    required List<String> labels,
    required int selected,
    required ValueChanged<int> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0x22FFFFFF),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: List.generate(labels.length, (i) {
          final on = i == selected;
          return Expanded(
            child: GestureDetector(
              onTap: () => onChanged(i),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 7),
                decoration: BoxDecoration(
                  color: on ? MyTheme.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  labels[i],
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: on ? Colors.white : Colors.white70,
                    fontSize: 12,
                    fontWeight: on ? FontWeight.w600 : FontWeight.normal,
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _segmentedCompact({
    required List<String> labels,
    required int selected,
    required ValueChanged<int> onChanged,
  }) {
    return SizedBox(
      width: 150,
      child:
          _segmented(labels: labels, selected: selected, onChanged: onChanged),
    );
  }

  List<Widget> _radioGroup(List<TRadioMenu<String>> menus, RxString current) {
    return menus
        .map((e) => Obx(() => getRadio<String>(
              e.child,
              e.value,
              current.value,
              e.onChanged != null
                  ? (v) {
                      e.onChanged?.call(v);
                      if (v != null) current.value = v;
                    }
                  : null,
            )))
        .toList();
  }

  List<Widget> _toggles(List<TToggleMenu> menus, List<RxBool> values) {
    return menus.asMap().entries.map((e) {
      return Obx(() => CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            visualDensity: VisualDensity.compact,
            value: values[e.key].value,
            onChanged: e.value.onChanged != null
                ? (v) {
                    e.value.onChanged?.call(v);
                    if (v != null) values[e.key].value = v;
                  }
                : null,
            title: e.value.child,
          ));
    }).toList();
  }
}
