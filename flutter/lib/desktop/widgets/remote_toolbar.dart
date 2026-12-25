import 'dart:convert';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common/widgets/audio_input.dart';
import 'package:flutter_hbb/common/widgets/dialog.dart';
import 'package:flutter_hbb/common/widgets/keyboard_shortcuts/display.dart';
import 'package:flutter_hbb/common/widgets/toolbar.dart';
import 'package:flutter_hbb/models/chat_model.dart';
import 'package:flutter_hbb/models/keymap_model.dart';
import 'package:flutter_hbb/models/shortcut_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:debounce_throttle/debounce_throttle.dart';
import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:window_size/window_size.dart' as window_size;

import '../../common.dart';
import '../../models/model.dart';
import '../../models/platform_model.dart';
import '../../common/shared_state.dart';
import './popup_menu.dart';
import './kb_layout_type_chooser.dart';
import './resolution_adaptor.dart';
import './control_center.dart';
import 'package:flutter_hbb/utils/scale.dart';
import 'package:flutter_hbb/common/widgets/custom_scale_base.dart';

enum _ToolbarEdge { top, right, bottom, left }

_ToolbarEdge _parseToolbarEdge(String? s) {
  switch (s) {
    case 'right':
      return _ToolbarEdge.right;
    case 'bottom':
      return _ToolbarEdge.bottom;
    case 'left':
      return _ToolbarEdge.left;
    default:
      return _ToolbarEdge.top;
  }
}

String _toolbarEdgeToString(_ToolbarEdge e) {
  switch (e) {
    case _ToolbarEdge.top:
      return 'top';
    case _ToolbarEdge.right:
      return 'right';
    case _ToolbarEdge.bottom:
      return 'bottom';
    case _ToolbarEdge.left:
      return 'left';
  }
}

bool _isHorizontalEdge(_ToolbarEdge e) =>
    e == _ToolbarEdge.top || e == _ToolbarEdge.bottom;

const _legacyRemoteMenubarDragX = 'remote-menubar-drag-x';

double _clampToolbarFraction(double fraction, double left, double right) {
  if (fraction < left) fraction = left;
  if (fraction > right) fraction = right;
  return fraction;
}

Size _toolbarSizeForEdge(_ToolbarEdge edge, Size? measured) {
  final isHorizontal = _isHorizontalEdge(edge);
  final fallback = isHorizontal ? const Size(360, 40) : const Size(40, 360);
  final size = measured ?? fallback;
  final long = size.longestSide;
  final short = size.shortestSide;
  return Size(isHorizontal ? long : short, isHorizontal ? short : long);
}

Offset _toolbarOffsetForEdge({
  required _ToolbarEdge edge,
  required double fraction,
  required Size parentSize,
  required Size toolbarSize,
}) {
  final xTravel = parentSize.width - toolbarSize.width;
  final yTravel = parentSize.height - toolbarSize.height;
  switch (edge) {
    case _ToolbarEdge.top:
      return Offset(xTravel * fraction, 0);
    case _ToolbarEdge.bottom:
      return Offset(xTravel * fraction, yTravel);
    case _ToolbarEdge.left:
      return Offset(0, yTravel * fraction);
    case _ToolbarEdge.right:
      return Offset(xTravel, yTravel * fraction);
  }
}

double _fractionForAlignedDrag({
  required double cursor,
  required double grabOffset,
  required double parentExtent,
  required double toolbarExtent,
  required double left,
  required double right,
}) {
  final travelExtent = parentExtent - toolbarExtent;
  if (travelExtent <= 0) {
    return _clampToolbarFraction(0.5, left, right);
  }
  return _clampToolbarFraction(
      (cursor - grabOffset) / travelExtent, left, right);
}

({double left, double right}) _fractionBoundsForEdge(
  _ToolbarEdge edge,
  double left,
  double right,
) {
  return _isHorizontalEdge(edge)
      ? (left: left, right: right)
      : (left: 0, right: 1);
}

String _toolbarRawFraction({
  required bool multiEdgeEnabled,
  required _ToolbarEdge edge,
  required String? savedFraction,
  required String? legacyFraction,
}) {
  if (!multiEdgeEnabled) {
    return (legacyFraction != null && legacyFraction.isNotEmpty)
        ? legacyFraction
        : '0.5';
  }
  if (savedFraction != null && savedFraction.isNotEmpty) {
    return savedFraction;
  }
  if (edge == _ToolbarEdge.top &&
      legacyFraction != null &&
      legacyFraction.isNotEmpty) {
    return legacyFraction;
  }
  return '0.5';
}

// Returns the alignment for the wrapper Align that positions the entire
// toolbar against the given edge at the given fraction along that edge.
// Alignment uses [-1, 1] coordinates (0 = center).
Alignment _alignmentForEdge(_ToolbarEdge edge, double fraction) {
  final f = fraction * 2 - 1;
  switch (edge) {
    case _ToolbarEdge.top:
      return Alignment(f, -1);
    case _ToolbarEdge.bottom:
      return Alignment(f, 1);
    case _ToolbarEdge.left:
      return Alignment(-1, f);
    case _ToolbarEdge.right:
      return Alignment(1, f);
  }
}

// The drag handle hangs off the side of the toolbar facing away from the
// docked edge, so the icons themselves sit flush against that edge.
BorderRadius _collapseHandleBorderRadius(_ToolbarEdge edge) {
  const r = Radius.circular(5);
  switch (edge) {
    case _ToolbarEdge.top:
      return const BorderRadius.vertical(bottom: r);
    case _ToolbarEdge.bottom:
      return const BorderRadius.vertical(top: r);
    case _ToolbarEdge.left:
      return const BorderRadius.horizontal(right: r);
    case _ToolbarEdge.right:
      return const BorderRadius.horizontal(left: r);
  }
}

int _monitorMenuQuarterTurns(_ToolbarEdge edge) {
  switch (edge) {
    case _ToolbarEdge.left:
      return 1;
    case _ToolbarEdge.right:
      return 3;
    case _ToolbarEdge.top:
    case _ToolbarEdge.bottom:
      return 0;
  }
}

IconData _toolbarCollapseIcon(_ToolbarEdge edge, bool isCollapsed) {
  switch (edge) {
    case _ToolbarEdge.top:
      return isCollapsed ? Icons.expand_more : Icons.expand_less;
    case _ToolbarEdge.bottom:
      return isCollapsed ? Icons.expand_less : Icons.expand_more;
    case _ToolbarEdge.left:
      return isCollapsed ? Icons.chevron_right : Icons.chevron_left;
    case _ToolbarEdge.right:
      return isCollapsed ? Icons.chevron_left : Icons.chevron_right;
  }
}

class _ToolbarDockingOptions {
  _ToolbarDockingOptions({
    required this.edge,
    required this.fraction,
    required this.multiEdgeEnabled,
  });

  _ToolbarEdge edge;
  double fraction;
  bool multiEdgeEnabled;
}

final _toolbarDockingOptionsBySession = <String, _ToolbarDockingOptions>{};

String _toolbarDockingCacheKey(SessionID sessionId) => sessionId.toString();

_ToolbarDockingOptions? _cachedToolbarDockingOptions(SessionID sessionId) =>
    _toolbarDockingOptionsBySession[_toolbarDockingCacheKey(sessionId)];

void _cacheToolbarDockingOptions({
  required SessionID sessionId,
  required _ToolbarEdge edge,
  required double fraction,
  required bool multiEdgeEnabled,
}) {
  final key = _toolbarDockingCacheKey(sessionId);
  final cached = _toolbarDockingOptionsBySession[key];
  if (cached == null) {
    _toolbarDockingOptionsBySession[key] = _ToolbarDockingOptions(
      edge: edge,
      fraction: fraction,
      multiEdgeEnabled: multiEdgeEnabled,
    );
    return;
  }
  cached.edge = edge;
  cached.fraction = fraction;
  cached.multiEdgeEnabled = multiEdgeEnabled;
}

class ToolbarState {
  late RxBool _pin;

  RxBool collapse = false.obs;
  RxBool hide = false.obs;

  // Track initialization state to prevent flickering
  final RxBool initialized = false.obs;
  bool _isInitializing = false;

  ToolbarState() {
    _pin = RxBool(false);
    final s = bind.getLocalFlutterOption(k: kOptionRemoteMenubarState);
    if (s.isEmpty) {
      return;
    }

    try {
      final m = jsonDecode(s);
      if (m != null) {
        _pin = RxBool(m['pin'] ?? false);
      }
    } catch (e) {
      debugPrint('Failed to decode toolbar state ${e.toString()}');
    }
  }

  bool get pin => _pin.value;

  /// Initialize all toolbar states from session options.
  /// This should be called once when the toolbar is first created.
  Future<void> init(SessionID sessionId) async {
    if (initialized.value || _isInitializing) return;
    _isInitializing = true;

    try {
      // Load both states in parallel for better performance
      final results = await Future.wait([
        bind.sessionGetToggleOption(
            sessionId: sessionId, arg: kOptionCollapseToolbar),
        bind.sessionGetToggleOption(
            sessionId: sessionId, arg: kOptionHideToolbar),
      ]);

      collapse.value = results[0] ?? false;
      hide.value = results[1] ?? false;
    } finally {
      _isInitializing = false;
      initialized.value = true;
    }
  }

  switchCollapse(SessionID sessionId) async {
    bind.sessionToggleOption(
        sessionId: sessionId, value: kOptionCollapseToolbar);
    collapse.value = !collapse.value;
  }

  // Switch hide state for entire toolbar visibility
  switchHide(SessionID sessionId) async {
    bind.sessionToggleOption(sessionId: sessionId, value: kOptionHideToolbar);
    hide.value = !hide.value;
  }

  switchPin() async {
    _pin.value = !_pin.value;
    // Save every time changed, as this func will not be called frequently
    await _savePin();
  }

  setPin(bool v) async {
    if (_pin.value != v) {
      _pin.value = v;
      // Save every time changed, as this func will not be called frequently
      await _savePin();
    }
  }

  _savePin() async {
    bind.setLocalFlutterOption(
        k: kOptionRemoteMenubarState, v: jsonEncode({'pin': _pin.value}));
  }
}

class _ToolbarTheme {
  static const Color blueColor = MyTheme.button;
  static const Color hoverBlueColor = MyTheme.accent;
  static Color inactiveColor = Colors.grey[800]!;
  static Color hoverInactiveColor = Colors.grey[850]!;

  static const Color redColor = Colors.redAccent;
  static const Color hoverRedColor = Colors.red;
  // kMinInteractiveDimension
  static const double height = 20.0;
  static const double dividerHeight = 12.0;

  static const double buttonSize = 32;
  static const double buttonHMargin = 2;
  static const double buttonVMargin = 6;
  static const double iconRadius = 8;
  static const double elevation = 3;

  static double dividerSpaceToAction = isWindows ? 8 : 14;

  static double menuBorderRadius = isWindows ? 5.0 : 7.0;
  static EdgeInsets menuPadding = isWindows
      ? EdgeInsets.fromLTRB(4, 12, 4, 12)
      : EdgeInsets.fromLTRB(6, 14, 6, 14);
  static const double menuButtonBorderRadius = 3.0;

  static Color borderColor(BuildContext context) =>
      MyTheme.color(context).border3 ?? MyTheme.border;

  static Color? dividerColor(BuildContext context) =>
      MyTheme.color(context).divider;

  static MenuStyle defaultMenuStyle(BuildContext context) => MenuStyle(
        side: MaterialStateProperty.all(BorderSide(
          width: 1,
          color: borderColor(context),
        )),
        shape: MaterialStatePropertyAll(RoundedRectangleBorder(
            borderRadius:
                BorderRadius.circular(_ToolbarTheme.menuBorderRadius))),
        padding: MaterialStateProperty.all(_ToolbarTheme.menuPadding),
      );
  static final defaultMenuButtonStyle = ButtonStyle(
    backgroundColor: MaterialStatePropertyAll(Colors.transparent),
    padding: MaterialStatePropertyAll(EdgeInsets.zero),
    overlayColor: MaterialStatePropertyAll(Colors.transparent),
  );

  static Widget borderWrapper(
      BuildContext context, Widget child, BorderRadius borderRadius) {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(
          color: borderColor(context),
          width: 1,
        ),
        borderRadius: borderRadius,
      ),
      child: child,
    );
  }
}

typedef DismissFunc = void Function();

class RemoteMenuEntry {
  static MenuEntryButton<String> insertLock(
    SessionID sessionId,
    EdgeInsets? padding, {
    DismissFunc? dismissFunc,
    DismissCallback? dismissCallback,
  }) {
    return MenuEntryButton<String>(
      childBuilder: (TextStyle? style) => Text(
        translate('Insert Lock'),
        style: style,
      ),
      proc: () {
        bind.sessionLockScreen(sessionId: sessionId);
        if (dismissFunc != null) {
          dismissFunc();
        }
      },
      padding: padding,
      dismissOnClicked: true,
      dismissCallback: dismissCallback,
    );
  }

  static insertCtrlAltDel(
    SessionID sessionId,
    EdgeInsets? padding, {
    DismissFunc? dismissFunc,
    DismissCallback? dismissCallback,
  }) {
    return MenuEntryButton<String>(
      childBuilder: (TextStyle? style) => Text(
        translate("Insert Ctrl + Alt + Del"),
        style: style,
      ),
      proc: () {
        bind.sessionCtrlAltDel(sessionId: sessionId);
        if (dismissFunc != null) {
          dismissFunc();
        }
      },
      padding: padding,
      dismissOnClicked: true,
      dismissCallback: dismissCallback,
    );
  }
}

class RemoteToolbar extends StatefulWidget {
  final String id;
  final FFI ffi;
  final ToolbarState state;
  final Function(int, Function(bool)) onEnterOrLeaveImageSetter;
  final Function(int) onEnterOrLeaveImageCleaner;
  final Function(VoidCallback) setRemoteState;

  RemoteToolbar({
    Key? key,
    required this.id,
    required this.ffi,
    required this.state,
    required this.onEnterOrLeaveImageSetter,
    required this.onEnterOrLeaveImageCleaner,
    required this.setRemoteState,
  }) : super(key: key);

  @override
  State<RemoteToolbar> createState() => _RemoteToolbarState();
}

class _RemoteToolbarState extends State<RemoteToolbar> {
  late Debouncer<int> _debouncerHide;
  bool _isCursorOverImage = false;
  final _fraction = 0.5.obs;
  final _edge = _ToolbarEdge.top.obs;
  final _dragging = false.obs;
  // Live drag preview: where the toolbar would dock if the user dropped now.
  final _previewEdge = Rxn<_ToolbarEdge>();
  final _previewFraction = Rxn<double>();
  // Measured size of the live toolbar, so the preview ghost matches reality
  // (collapsed handle vs expanded toolbar). Updated after every layout pass.
  final _toolbarSize = Rxn<Size>();
  final _toolbarKey = GlobalKey(debugLabel: 'remote_toolbar_root');
  // When false (default), the toolbar stays on the top edge and the drag
  // handle just slides it horizontally — preserving long-standing UX while
  // still fixing the bug where dragging only moved the handle. When true,
  // the user has opted into multi-edge docking with nearest-edge snap.
  // Kept in sync after settings-triggered rebuilds.
  final _multiEdgeEnabled = false.obs;
  final _dockingOptionsInitialized = false.obs;
  bool _pendingDockingOptionSync = false;
  int _dockingOptionSyncSerial = 0;
  int _dragEpoch = 0;

  int get windowId => stateGlobal.windowId;

  void _setFullscreen(bool v) {
    stateGlobal.setFullscreen(v);
    // stateGlobal.fullscreen is RxBool now, no need to call setState.
    // setState(() {});
  }

  RxBool get collapse => widget.state.collapse;
  RxBool get hide => widget.state.hide;
  bool get pin => widget.state.pin;

  PeerInfo get pi => widget.ffi.ffiModel.pi;
  FfiModel get ffiModel => widget.ffi.ffiModel;

  triggerAutoHide() => _debouncerHide.value = _debouncerHide.value + 1;

  void _minimize() async =>
      await WindowController.fromWindowId(windowId).minimize();

  Future<void> _syncDockingOptions({required bool force}) async {
    final syncSerial = ++_dockingOptionSyncSerial;
    if (_dragging.isTrue) {
      _deferDockingOptionsSync();
      return;
    }
    final dragEpoch = _dragEpoch;

    // Use the canonical helper so the option's documented default semantics
    // apply (allow-* prefix => default false). Keeping it raw-string would
    // diverge from how _OptionCheckBox displays the same key.
    final multiEdgeEnabled =
        mainGetLocalBoolOptionSync(kOptionAllowMultiEdgeToolbarDock);
    final cached = _cachedToolbarDockingOptions(widget.ffi.sessionId);
    if (cached == null && pi.isSet.isFalse) {
      return;
    }
    final hadDockingOptions = cached != null;
    final wasMultiEdgeEnabled =
        cached?.multiEdgeEnabled ?? _multiEdgeEnabled.value;
    if (!force &&
        hadDockingOptions &&
        wasMultiEdgeEnabled == multiEdgeEnabled) {
      _pendingDockingOptionSync = false;
      return;
    }

    final savedFraction = await bind.sessionGetOption(
        sessionId: widget.ffi.sessionId, arg: kOptionRemoteMenubarFraction);
    // Backward compat: legacy horizontal-only position.
    final legacyFraction = await bind.sessionGetOption(
        sessionId: widget.ffi.sessionId, arg: _legacyRemoteMenubarDragX);
    if (!mounted || syncSerial != _dockingOptionSyncSerial) return;

    var nextEdge = _edge.value;
    var savedFractionForNextEdge = savedFraction;
    var keepCurrentPosition = false;
    if (!multiEdgeEnabled) {
      nextEdge = _ToolbarEdge.top;
    } else if (force || wasMultiEdgeEnabled || cached == null) {
      final edgeStr = await bind.sessionGetOption(
          sessionId: widget.ffi.sessionId, arg: kOptionRemoteMenubarEdge);
      if (!mounted || syncSerial != _dockingOptionSyncSerial) return;
      nextEdge = _parseToolbarEdge(edgeStr);
    } else {
      // The setting changed from top-only to multi-edge while this toolbar is
      // already visible. Keep its current position instead of jumping to the
      // last saved multi-edge dock.
      nextEdge = cached.edge;
      savedFractionForNextEdge = cached.fraction.toString();
      keepCurrentPosition = true;
    }

    final rawFraction = _toolbarRawFraction(
      multiEdgeEnabled: multiEdgeEnabled,
      edge: nextEdge,
      savedFraction: savedFractionForNextEdge,
      legacyFraction: legacyFraction,
    );
    // Clamp to the saved drag-bound contract so a corrupted or out-of-range
    // saved value can't bypass it until the user drags again.
    final dragLeft = double.tryParse(
            bind.mainGetLocalOption(key: kOptionRemoteMenubarDragLeft)) ??
        0.0;
    final dragRight = double.tryParse(
            bind.mainGetLocalOption(key: kOptionRemoteMenubarDragRight)) ??
        1.0;
    final fractionBounds =
        _fractionBoundsForEdge(nextEdge, dragLeft, dragRight);
    final nextFraction = (double.tryParse(rawFraction) ?? 0.5)
        .clamp(fractionBounds.left, fractionBounds.right)
        .toDouble();
    if (!mounted || syncSerial != _dockingOptionSyncSerial) return;
    if (_dragging.isTrue || dragEpoch != _dragEpoch) {
      _deferDockingOptionsSync();
      return;
    }
    _edge.value = nextEdge;
    _fraction.value = nextFraction;
    _multiEdgeEnabled.value = multiEdgeEnabled;
    _dockingOptionsInitialized.value = true;
    _cacheToolbarDockingOptions(
      sessionId: widget.ffi.sessionId,
      edge: nextEdge,
      fraction: nextFraction,
      multiEdgeEnabled: multiEdgeEnabled,
    );
    _pendingDockingOptionSync = false;
    if (!multiEdgeEnabled || keepCurrentPosition) {
      bind.sessionPeerOption(
        sessionId: widget.ffi.sessionId,
        name: kOptionRemoteMenubarEdge,
        value: _toolbarEdgeToString(nextEdge),
      );
      bind.sessionPeerOption(
        sessionId: widget.ffi.sessionId,
        name: kOptionRemoteMenubarFraction,
        value: nextFraction.toString(),
      );
    }
  }

  void _deferDockingOptionsSync() {
    _pendingDockingOptionSync = true;
    if (_dragging.isFalse) {
      _syncDockingOptionsAfterDragIfNeeded();
    }
  }

  void _markToolbarDragEpoch() {
    ++_dragEpoch;
  }

  void _syncDockingOptionsAfterDragIfNeeded() {
    if (!_pendingDockingOptionSync) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _syncDockingOptions(force: false);
    });
  }

  @override
  initState() {
    super.initState();

    final cached = _cachedToolbarDockingOptions(widget.ffi.sessionId);
    final multiEdgeEnabled =
        mainGetLocalBoolOptionSync(kOptionAllowMultiEdgeToolbarDock);
    final shouldResetToTop =
        cached != null && cached.multiEdgeEnabled && !multiEdgeEnabled;
    if (cached != null && !shouldResetToTop) {
      _edge.value = cached.edge;
      _fraction.value = cached.fraction;
      _multiEdgeEnabled.value = multiEdgeEnabled;
      _dockingOptionsInitialized.value = true;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _syncDockingOptions(force: cached == null || shouldResetToTop);
      // Initialize toolbar states (collapse, hide) from session options
      widget.state.init(widget.ffi.sessionId);
    });

    _debouncerHide = Debouncer<int>(
      Duration(milliseconds: 5000),
      onChanged: _debouncerHideProc,
      initialValue: 0,
    );

    widget.onEnterOrLeaveImageSetter(identityHashCode(this), (enter) {
      if (enter) {
        triggerAutoHide();
        _isCursorOverImage = true;
      } else {
        _isCursorOverImage = false;
      }
    });
  }

  @override
  void didUpdateWidget(covariant RemoteToolbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _syncDockingOptions(force: false);
    });
  }

  _debouncerHideProc(int v) {
    if (!pin && collapse.isFalse && _isCursorOverImage && _dragging.isFalse) {
      collapse.value = true;
    }
  }

  @override
  dispose() {
    ++_dockingOptionSyncSerial;
    widget.onEnterOrLeaveImageCleaner(identityHashCode(this));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      // Wait for initialization to complete to prevent flickering
      if (!widget.state.initialized.value ||
          !_dockingOptionsInitialized.value) {
        return const SizedBox.shrink();
      }
      // If toolbar is hidden, return empty widget
      if (hide.value) {
        return const SizedBox.shrink();
      }
      final edge = _edge.value;
      final isHorizontal = _isHorizontalEdge(edge);

      // Measure the live toolbar after every layout so the preview ghost can
      // match its actual footprint (collapsed handle vs expanded toolbar).
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_dragging.isTrue) return;
        final ro = _toolbarKey.currentContext?.findRenderObject();
        if (ro is RenderBox && ro.hasSize) {
          final s = ro.size;
          if (_toolbarSize.value != s) _toolbarSize.value = s;
        }
      });

      final toolbar = Align(
        alignment: _alignmentForEdge(edge, _fraction.value),
        child: KeyedSubtree(
          key: _toolbarKey,
          child: collapse.isFalse
              ? _buildToolbar(context, edge, isHorizontal)
              : _buildDraggableCollapse(context, edge, isHorizontal),
        ),
      );

      // Always return the Stack — even when not dragging — so the toolbar's
      // position in the Element tree stays stable. Wrapping/unwrapping it
      // mid-drag was killing the Draggable's gesture state.
      return Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: Obx(() {
              final pe = _previewEdge.value;
              final pf = _previewFraction.value;
              if (!_dragging.isTrue || pe == null || pf == null) {
                return const SizedBox.shrink();
              }
              return _buildDragPreview(context, pe, pf, _toolbarSize.value);
            }),
          ),
          toolbar,
        ],
      );
    });
  }

  Widget _buildDragPreview(BuildContext context, _ToolbarEdge edge,
      double fraction, Size? measured) {
    final color = Theme.of(context).colorScheme.primary;
    // Use the measured live toolbar size so collapsed vs expanded looks
    // right. The current orientation may differ from the preview orientation
    // (e.g. dragging a top-docked toolbar toward the left edge), so swap the
    // long/short axes when previewing a different orientation.
    final previewSize = _toolbarSizeForEdge(edge, measured);
    return Align(
      alignment: _alignmentForEdge(edge, fraction),
      child: Container(
        width: previewSize.width,
        height: previewSize.height,
        decoration: BoxDecoration(
          color: color.withOpacity(0.10),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: color.withOpacity(0.55), width: 1.5),
        ),
      ),
    );
  }

  Widget _buildDraggableCollapse(
      BuildContext context, _ToolbarEdge edge, bool isHorizontal) {
    return Obx(() {
      if (collapse.isFalse && _dragging.isFalse) {
        triggerAutoHide();
      }
      final borderRadius = _collapseHandleBorderRadius(edge);
      return Offstage(
        offstage: _dragging.isTrue,
        child: Material(
          elevation: _ToolbarTheme.elevation,
          shadowColor: MyTheme.color(context).shadow,
          borderRadius: borderRadius,
          child: _DraggableShowHide(
            id: widget.id,
            ffi: widget.ffi,
            sessionId: widget.ffi.sessionId,
            dragging: _dragging,
            fraction: _fraction,
            edge: _edge,
            previewEdge: _previewEdge,
            previewFraction: _previewFraction,
            toolbarSize: _toolbarSize,
            markDragEpoch: _markToolbarDragEpoch,
            syncDockingOptionsAfterDragIfNeeded:
                _syncDockingOptionsAfterDragIfNeeded,
            isHorizontal: isHorizontal,
            multiEdgeEnabled: _multiEdgeEnabled.value,
            toolbarState: widget.state,
            setFullscreen: _setFullscreen,
            setMinimize: _minimize,
            borderRadius: borderRadius,
          ),
        ),
      );
    });
  }

  Widget _buildToolbar(
      BuildContext context, _ToolbarEdge edge, bool isHorizontal) {
    final List<Widget> toolbarItems = [];
    toolbarItems.add(_PinMenu(state: widget.state));
    toolbarItems.add(Obx(() {
      final privacyModeState = PrivacyModeState.find(widget.id);
      if ((privacyModeState.isEmpty ||
              allowDisplaySwitchInPrivacyMode(pi, privacyModeState.value)) &&
          pi.displaysCount.value > 1 &&
          mainGetLocalBoolOptionSync(kOptionAllowMonitorSwitchMainToolbar)) {
        return _MainMonitorSwitchButton(id: widget.id, ffi: widget.ffi);
      } else {
        return const Offstage();
      }
    }));
    if (!isWebDesktop) {
      toolbarItems.add(_MobileActionMenu(ffi: widget.ffi));
    }

    toolbarItems.add(Obx(() {
      final privacyModeState = PrivacyModeState.find(widget.id);
      if ((privacyModeState.isEmpty ||
              allowDisplaySwitchInPrivacyMode(pi, privacyModeState.value)) &&
          pi.displaysCount.value > 1) {
        return _MonitorMenu(
            id: widget.id,
            ffi: widget.ffi,
            edge: edge,
            setRemoteState: widget.setRemoteState);
      } else {
        return Offstage();
      }
    }));

    toolbarItems
        .add(_ControlMenu(id: widget.id, ffi: widget.ffi, state: widget.state));
    // The A3 control center lives in the window's top title bar
    // (ControlCenterTitleButton), not in this floating toolbar.
    // Do not show keyboard for camera connection type.
    if (widget.ffi.connType == ConnType.defaultConn &&
        bind.mainGetBuildinOption(key: kOptionHideToolbarKeyboardSettings) !=
            'Y') {
      toolbarItems.add(_KeyboardMenu(id: widget.id, ffi: widget.ffi));
    }
    toolbarItems.add(_ChatMenu(id: widget.id, ffi: widget.ffi));
    if (!isWeb) {
      toolbarItems.add(_VoiceCallMenu(id: widget.id, ffi: widget.ffi));
    }
    if (!isWeb) toolbarItems.add(_RecordMenu());
    toolbarItems.add(_CloseMenu(id: widget.id, ffi: widget.ffi));
    final toolbarBorderRadius = BorderRadius.all(Radius.circular(4.0));
    // innerAxis: how the toolbar icons themselves flow.
    // outerAxis: how the toolbar block and the handle stack against each other
    // (perpendicular to the dock edge, so the handle hangs off the interior face).
    final innerAxis = isHorizontal ? Axis.horizontal : Axis.vertical;
    final outerAxis = isHorizontal ? Axis.vertical : Axis.horizontal;
    final spacer = isHorizontal
        ? SizedBox(width: _ToolbarTheme.buttonHMargin * 2)
        : SizedBox(height: _ToolbarTheme.buttonHMargin * 2);
    final toolbarMaterial = Material(
      elevation: _ToolbarTheme.elevation,
      shadowColor: MyTheme.color(context).shadow,
      borderRadius: toolbarBorderRadius,
      color: Theme.of(context)
          .menuBarTheme
          .style
          ?.backgroundColor
          ?.resolve(MaterialState.values.toSet()),
      child: SingleChildScrollView(
        scrollDirection: innerAxis,
        child: Theme(
          data: themeData(),
          child: _ToolbarTheme.borderWrapper(
              context,
              Flex(
                direction: innerAxis,
                mainAxisSize: MainAxisSize.min,
                children: [
                  spacer,
                  ...toolbarItems,
                  spacer,
                ],
              ),
              toolbarBorderRadius),
        ),
      ),
    );
    final handle = _buildDraggableCollapse(context, edge, isHorizontal);
    // The handle hangs off the interior face of the toolbar (away from the
    // docked edge), centered along that face by the Flex's default cross-axis
    // alignment, so the icons themselves sit flush against the docked edge.
    final children = (edge == _ToolbarEdge.top || edge == _ToolbarEdge.left)
        ? [toolbarMaterial, handle]
        : [handle, toolbarMaterial];
    return Flex(
      direction: outerAxis,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }

  ThemeData themeData() {
    return Theme.of(context).copyWith(
      menuButtonTheme: MenuButtonThemeData(
        style: ButtonStyle(
          minimumSize: MaterialStatePropertyAll(Size(64, 32)),
          textStyle: MaterialStatePropertyAll(
            TextStyle(fontWeight: FontWeight.normal),
          ),
          shape: MaterialStatePropertyAll(RoundedRectangleBorder(
              borderRadius:
                  BorderRadius.circular(_ToolbarTheme.menuButtonBorderRadius))),
        ),
      ),
      dividerTheme: DividerThemeData(
        space: _ToolbarTheme.dividerSpaceToAction,
        color: _ToolbarTheme.dividerColor(context),
      ),
      menuBarTheme: MenuBarThemeData(
          style: MenuStyle(
        padding: MaterialStatePropertyAll(EdgeInsets.zero),
        elevation: MaterialStatePropertyAll(0),
        shape: MaterialStatePropertyAll(BeveledRectangleBorder()),
      ).copyWith(
              backgroundColor:
                  Theme.of(context).menuBarTheme.style?.backgroundColor)),
    );
  }
}

class _PinMenu extends StatelessWidget {
  final ToolbarState state;
  const _PinMenu({Key? key, required this.state}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Obx(
      () => _IconMenuButton(
        assetName: state.pin ? "assets/pinned.svg" : "assets/unpinned.svg",
        tooltip: state.pin ? 'Unpin Toolbar' : 'Pin Toolbar',
        onPressed: state.switchPin,
        color:
            state.pin ? _ToolbarTheme.blueColor : _ToolbarTheme.inactiveColor,
        hoverColor: state.pin
            ? _ToolbarTheme.hoverBlueColor
            : _ToolbarTheme.hoverInactiveColor,
      ),
    );
  }
}

class _MobileActionMenu extends StatelessWidget {
  final FFI ffi;
  const _MobileActionMenu({Key? key, required this.ffi}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    if (!ffi.ffiModel.isPeerAndroid) return Offstage();
    return Obx(() => _IconMenuButton(
          assetName: 'assets/actions_mobile.svg',
          tooltip: 'Mobile Actions',
          onPressed: () => ffi.dialogManager.setMobileActionsOverlayVisible(
              !ffi.dialogManager.mobileActionsOverlayVisible.value),
          color: ffi.dialogManager.mobileActionsOverlayVisible.isTrue
              ? _ToolbarTheme.blueColor
              : _ToolbarTheme.inactiveColor,
          hoverColor: ffi.dialogManager.mobileActionsOverlayVisible.isTrue
              ? _ToolbarTheme.hoverBlueColor
              : _ToolbarTheme.hoverInactiveColor,
        ));
  }
}

class _MonitorCycle {
  final String id;
  final FFI ffi;
  const _MonitorCycle(this.id, this.ffi);

  PeerInfo get _pi => ffi.ffiModel.pi;
  int get total => _pi.displays.length;
  int get _current => CurrentDisplayState.find(id).value;
  bool get _inRange => _current >= 0 && _current < total;

  String get label => _inRange ? '${_current + 1}' : '*';
  String get tooltip => '${translate('Switch display')} ($label/$total)';

  void next() {
    final t = total;
    if (t < 2) return;
    final from = _inRange ? _current : -1;
    final target = (from + 1) % t;
    final isChooseDisplayToOpenInNewWindow = _pi.isSupportMultiDisplay &&
        bind.sessionGetDisplaysAsIndividualWindows(sessionId: ffi.sessionId) ==
            'Y';
    if (isChooseDisplayToOpenInNewWindow) {
      openMonitorInNewTabOrWindow(target, ffi.id, _pi);
    } else {
      openMonitorInTheSameTab(target, ffi, _pi, updateCursorPos: false);
    }
  }
}

class _MainMonitorSwitchButton extends StatelessWidget {
  final String id;
  final FFI ffi;

  const _MainMonitorSwitchButton({
    Key? key,
    required this.id,
    required this.ffi,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final cycle = _MonitorCycle(id, ffi);
    return Obx(() {
      if (cycle.total < 2) return const Offstage();
      final label = cycle.label;

      return _IconMenuButton(
        tooltip: cycle.tooltip,
        color: _ToolbarTheme.blueColor,
        hoverColor: _ToolbarTheme.hoverBlueColor,
        onPressed: cycle.next,
        icon: SizedBox(
          width: _ToolbarTheme.buttonSize,
          height: _ToolbarTheme.buttonSize,
          child: Stack(
            alignment: const Alignment(0, -0.125),
            children: [
              SvgPicture.asset(
                'assets/display_switcher.svg',
                colorFilter:
                    const ColorFilter.mode(Colors.white, BlendMode.srcIn),
                width: _ToolbarTheme.buttonSize,
                height: _ToolbarTheme.buttonSize,
              ),
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.black,
                  fontSize: 11,
                  height: 1,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      );
    });
  }
}

class _MonitorMenu extends StatelessWidget {
  final String id;
  final FFI ffi;
  final _ToolbarEdge edge;
  final Function(VoidCallback) setRemoteState;
  const _MonitorMenu({
    Key? key,
    required this.id,
    required this.ffi,
    required this.edge,
    required this.setRemoteState,
  }) : super(key: key);

  bool get showMonitorsToolbar =>
      bind.mainGetUserDefaultOption(key: kKeyShowMonitorsToolbar) == 'Y';

  bool get supportIndividualWindows =>
      !isWeb && ffi.ffiModel.pi.isSupportMultiDisplay;

  @override
  Widget build(BuildContext context) {
    final child = showMonitorsToolbar
        ? buildMultiMonitorMenu(context)
        : Obx(() => buildMonitorMenu(context));
    final quarterTurns = _monitorMenuQuarterTurns(edge);
    if (quarterTurns == 0) return child;
    return RotatedBox(
      quarterTurns: quarterTurns,
      child: child,
    );
  }

  Widget buildMonitorMenu(BuildContext context) {
    final width = SimpleWrapper<double>(0);
    final monitorsIcon =
        globalMonitorsWidget(width, Colors.white, Colors.black38);
    return _IconSubmenuButton(
        tooltip: 'Select Monitor',
        icon: monitorsIcon,
        ffi: ffi,
        width: width.value,
        color: _ToolbarTheme.blueColor,
        hoverColor: _ToolbarTheme.hoverBlueColor,
        menuStyle: MenuStyle(
            padding:
                MaterialStatePropertyAll(EdgeInsets.symmetric(horizontal: 6))),
        menuChildrenGetter: (_) => [buildMonitorSubmenuWidget(context)]);
  }

  Widget buildMultiMonitorMenu(BuildContext context) {
    return Row(children: buildMonitorList(context, true));
  }

  Widget buildMonitorSubmenuWidget(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(children: buildMonitorList(context, false)),
        supportIndividualWindows ? Divider() : Offstage(),
        supportIndividualWindows ? chooseDisplayBehavior() : Offstage(),
      ],
    );
  }

  Widget chooseDisplayBehavior() {
    final value =
        bind.sessionGetDisplaysAsIndividualWindows(sessionId: ffi.sessionId) ==
            'Y';
    return CkbMenuButton(
        value: value,
        onChanged: (value) async {
          if (value == null) return;
          await bind.sessionSetDisplaysAsIndividualWindows(
              sessionId: ffi.sessionId, value: value ? 'Y' : 'N');
        },
        ffi: ffi,
        child: Text(translate('Show displays as individual windows')));
  }

  buildOneMonitorButton(i, curDisplay) => Text(
        '${i + 1}',
        style: TextStyle(
          color: i == curDisplay
              ? _ToolbarTheme.blueColor
              : _ToolbarTheme.inactiveColor,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      );

  List<Widget> buildMonitorList(BuildContext context, bool isMulti) {
    final List<Widget> monitorList = [];
    final pi = ffi.ffiModel.pi;

    buildMonitorButton(int i) => Obx(() {
          RxInt display = CurrentDisplayState.find(id);

          final isAllMonitors = i == kAllDisplayValue;
          final width = SimpleWrapper<double>(0);
          Widget? monitorsIcon;
          if (isAllMonitors) {
            monitorsIcon = globalMonitorsWidget(
                width, Colors.white, _ToolbarTheme.blueColor);
          }
          return _IconMenuButton(
            tooltip: isMulti
                ? ''
                : isAllMonitors
                    ? 'All monitors'
                    : '#{${i + 1}} monitor',
            hMargin: isMulti ? null : 6,
            vMargin: isMulti ? null : 12,
            topLevel: false,
            color: i == display.value
                ? _ToolbarTheme.blueColor
                : _ToolbarTheme.inactiveColor,
            hoverColor: i == display.value
                ? _ToolbarTheme.hoverBlueColor
                : _ToolbarTheme.hoverInactiveColor,
            width: isAllMonitors ? width.value : null,
            icon: isAllMonitors
                ? monitorsIcon
                : Container(
                    alignment: AlignmentDirectional.center,
                    constraints:
                        const BoxConstraints(minHeight: _ToolbarTheme.height),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SvgPicture.asset(
                          "assets/screen.svg",
                          colorFilter:
                              ColorFilter.mode(Colors.white, BlendMode.srcIn),
                        ),
                        Obx(() => buildOneMonitorButton(i, display.value)),
                      ],
                    ),
                  ),
            onPressed: () => onPressed(i, pi, isMulti),
          );
        });

    for (int i = 0; i < pi.displays.length; i++) {
      monitorList.add(buildMonitorButton(i));
    }
    if (supportIndividualWindows && pi.displays.length > 1) {
      monitorList.add(buildMonitorButton(kAllDisplayValue));
    }
    return monitorList;
  }

  globalMonitorsWidget(
      SimpleWrapper<double> width, Color activeTextColor, Color activeBgColor) {
    getMonitors() {
      final pi = ffi.ffiModel.pi;
      RxInt display = CurrentDisplayState.find(id);
      final rect = ffi.ffiModel.globalDisplaysRect();
      if (rect == null) {
        return Offstage();
      }

      final scale = _ToolbarTheme.buttonSize / rect.height * 0.75;
      final height = rect.height * scale;
      final startY = (_ToolbarTheme.buttonSize - height) * 0.5;
      final startX = startY;

      final children = <Widget>[];
      for (var i = 0; i < pi.displays.length; i++) {
        final d = pi.displays[i];
        double s = d.scale;
        int dWidth = d.width.toDouble() ~/ s;
        int dHeight = d.height.toDouble() ~/ s;
        final fontSize = (dWidth * scale < dHeight * scale
                ? dWidth * scale
                : dHeight * scale) *
            0.65;
        children.add(Positioned(
          left: (d.x - rect.left) * scale + startX,
          top: (d.y - rect.top) * scale + startY,
          width: dWidth * scale,
          height: dHeight * scale,
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(
                color: Colors.grey,
                width: 1.0,
              ),
              color: display.value == i ? activeBgColor : Colors.white,
            ),
            child: Center(
                child: Text(
              '${i + 1}',
              style: TextStyle(
                color: display.value == i
                    ? activeTextColor
                    : _ToolbarTheme.inactiveColor,
                fontSize: fontSize,
                fontWeight: FontWeight.bold,
              ),
            )),
          ),
        ));
      }
      width.value = rect.width * scale + startX * 2;
      return SizedBox(
        width: width.value,
        height: height + startY * 2,
        child: Stack(
          children: children,
        ),
      );
    }

    return Stack(
      alignment: Alignment.center,
      children: [
        SizedBox(height: _ToolbarTheme.buttonSize),
        getMonitors(),
      ],
    );
  }

  onPressed(int i, PeerInfo pi, bool isMulti) {
    if (!isMulti) {
      // If show monitors in toolbar(`buildMultiMonitorMenu()`), then the menu will dismiss automatically.
      _menuDismissCallback(ffi);
    }
    RxInt display = CurrentDisplayState.find(id);
    if (display.value != i) {
      final isChooseDisplayToOpenInNewWindow = pi.isSupportMultiDisplay &&
          bind.sessionGetDisplaysAsIndividualWindows(
                  sessionId: ffi.sessionId) ==
              'Y';
      if (isChooseDisplayToOpenInNewWindow) {
        openMonitorInNewTabOrWindow(i, ffi.id, pi);
      } else {
        openMonitorInTheSameTab(i, ffi, pi, updateCursorPos: !isMulti);
      }
    }
  }
}

/// Fixed width reserved for shortcut hints so all control-menu rows align.
const double _kControlMenuHintWidth = 120;

/// Two-line menu row: a self-explanatory title with a smaller description
/// underneath (and an optional shortcut hint), so control-center buttons can
/// be understood without prior knowledge of RustDesk's terminology.
Widget _menuTile(
  BuildContext context,
  String title, {
  String? description,
  bool danger = false,
  String? trailingHint,
}) {
  final theme = Theme.of(context);
  final titleStyle = theme.textTheme.bodyMedium?.copyWith(
    color: danger ? Colors.red : null,
    fontWeight: FontWeight.w500,
  );
  final desc = description == null ? null : translate(description);
  return ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 330),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: Text(translate(title), style: titleStyle)),
            if (trailingHint != null) ...[
              const SizedBox(width: 16),
              Text(
                trailingHint,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.hintColor),
              ),
            ],
          ],
        ),
        if (desc != null && desc.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            desc,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.hintColor, height: 1.25),
          ),
        ],
      ],
    ),
  );
}

/// UU-style 控制中心 (方案 A3 · 分类标签页).
///
/// Four segmented tabs (常用 / 画面 / 协作 / 会话) with six icon tiles each.
/// A tile either runs an action directly or opens one short panel; there is
/// no deeper nested menu. Every tile shows its current value, so the session
/// state is visible at a glance without opening anything.
/// Prototype A3 design tokens (remote-ui-prototype.html, scheme A3): the
/// control center hangs from the window's top title bar, right-aligned with
/// its entry button, and uses the prototype's card/tab styling 1:1.
const double _kControlCenterPanelWidth = 286;
const double _kControlCenterPanelGap = 6;
const Color _kControlCenterBrand = Color(0xFF2563EB);
const Color _kControlCenterInk = Color(0xFF1F2430);
const Color _kControlCenterSub = Color(0xFF6B7280);
const Color _kControlCenterLine = Color(0xFFE6EAF0);
const Color _kControlCenterLineHover = Color(0xFFC7D6F5);
const Color _kControlCenterDanger = Color(0xFFE5484D);
const Color _kControlCenterDangerLine = Color(0xFFF6D0D1);
const Color _kControlCenterIcon = Color(0xFF374151);
const Color _kControlCenterTabBg = Color(0xFFF1F5F9);
const Color _kControlCenterTabHover = Color(0xFFE7EDF6);
const Color _kControlCenterTabText = Color(0xFF475569);
const Color _kControlCenterTileHover = Color(0xFFF8FBFF);

double _controlCenterPanelWidth(BuildContext context) => math.min(
    _kControlCenterPanelWidth,
    math.max(232.0, MediaQuery.sizeOf(context).width - 40));

MenuStyle _controlCenterPanelStyle(BuildContext context) {
  final theme = Theme.of(context);
  final dark = theme.brightness == Brightness.dark;
  return MenuStyle(
    backgroundColor:
        MaterialStatePropertyAll(dark ? theme.cardColor : Colors.white),
    elevation: const MaterialStatePropertyAll(8),
    shadowColor:
        MaterialStatePropertyAll(dark ? Colors.black : const Color(0x660F172A)),
    side: const MaterialStatePropertyAll(BorderSide.none),
    shape: MaterialStatePropertyAll(RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12))),
    padding: const MaterialStatePropertyAll(EdgeInsets.all(8)),
  );
}

/// UU-style control center entry that lives in the window's top title bar
/// (prototype A3: 控制中心 button on the right, next to the window buttons).
/// Clicking it opens the A3 panel below the title bar, right-aligned with the
/// button, so the popup hangs from the top-right edge of the window.
/// Shared control-center entry: owns the [MenuAnchor] + A3 panel and opens the
/// panel at the position returned by [panelPosition] (relative to the button's
/// top-left corner). The window title bar button and the fullscreen floating
/// button differ only in their visuals and anchor position.
class ControlCenterEntry extends StatefulWidget {
  final String id;
  final FFI ffi;
  final Function(bool) setFullscreen;
  final VoidCallback? onDisconnect;

  /// Panel position relative to the button's top-left corner, in logical px.
  final Offset Function(BuildContext context, GlobalKey buttonKey)
      panelPosition;

  /// Builds the button visuals for the current hover/open state.
  final Widget Function(BuildContext context,
      {required bool hover, required bool open}) buttonBuilder;

  /// Optional drag support (used by the fullscreen floating button).
  final GestureDragStartCallback? onPanStart;
  final GestureDragUpdateCallback? onPanUpdate;
  final GestureDragEndCallback? onPanEnd;

  const ControlCenterEntry({
    Key? key,
    required this.id,
    required this.ffi,
    required this.setFullscreen,
    required this.panelPosition,
    required this.buttonBuilder,
    this.onDisconnect,
    this.onPanStart,
    this.onPanUpdate,
    this.onPanEnd,
  }) : super(key: key);

  @override
  State<ControlCenterEntry> createState() => _ControlCenterEntryState();
}

class _ControlCenterEntryState extends State<ControlCenterEntry> {
  final MenuController _controller = MenuController();
  final GlobalKey _buttonKey = GlobalKey();
  bool _hover = false;
  bool _open = false;

  void _setOpen(bool value) {
    if (!mounted || _open == value) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _open != value) setState(() => _open = value);
      });
    } else {
      setState(() => _open = value);
    }
  }

  void _toggleMenu() {
    if (_controller.isOpen) {
      _controller.close();
      return;
    }
    _menuDismissCallback(widget.ffi);
    _controller.open(position: widget.panelPosition(context, _buttonKey));
  }

  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      controller: _controller,
      style: _controlCenterPanelStyle(context),
      onOpen: () => _setOpen(true),
      onClose: () => _setOpen(false),
      menuChildren: [
        _buildPointerTrackWidget(
          _ControlCenterPanel(
            id: widget.id,
            ffi: widget.ffi,
            setFullscreen: widget.setFullscreen,
            onDisconnect: widget.onDisconnect,
          ),
          widget.ffi,
        ),
      ],
      builder: (context, controller, child) {
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggleMenu,
            onPanStart: widget.onPanStart == null
                ? null
                : (details) {
                    if (_controller.isOpen) _controller.close();
                    widget.onPanStart!(details);
                  },
            onPanUpdate: widget.onPanUpdate,
            onPanEnd: widget.onPanEnd,
            child: KeyedSubtree(
              key: _buttonKey,
              child:
                  widget.buttonBuilder(context, hover: _hover, open: _open),
            ),
          ),
        );
      },
    );
  }
}

/// UU-style control center entry that lives in the window's top title bar
/// (prototype A3: 控制中心 button on the right, next to the window buttons).
/// Clicking it opens the A3 panel below the title bar, right-aligned with the
/// button, so the popup hangs from the top-right edge of the window.
class ControlCenterTitleButton extends StatelessWidget {
  final String id;
  final FFI ffi;
  final Function(bool) setFullscreen;
  final VoidCallback? onDisconnect;

  const ControlCenterTitleButton({
    Key? key,
    required this.id,
    required this.ffi,
    required this.setFullscreen,
    this.onDisconnect,
  }) : super(key: key);

  /// Panel hangs below the title bar, right-aligned with the button.
  Offset _panelPosition(BuildContext context, GlobalKey buttonKey) {
    final panelWidth = _controlCenterPanelWidth(context);
    final box = buttonKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) {
      return const Offset(
          0, kDesktopRemoteTabBarHeight + _kControlCenterPanelGap);
    }
    final topLeft = box.localToGlobal(Offset.zero);
    final center = box.localToGlobal(box.size.center(Offset.zero));
    // The button is vertically centered in the tab bar.
    final barBottom = center.dy + kDesktopRemoteTabBarHeight / 2;
    return Offset(
      box.size.width - panelWidth,
      (barBottom + _kControlCenterPanelGap) - topLeft.dy,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Tooltip(
        message: translate('Control Center'),
        waitDuration: const Duration(seconds: 1),
        child: ControlCenterEntry(
          id: id,
          ffi: ffi,
          setFullscreen: setFullscreen,
          onDisconnect: onDisconnect,
          panelPosition: _panelPosition,
          buttonBuilder: _buildButton,
        ),
      ),
    );
  }

  Widget _buildButton(BuildContext context,
      {required bool hover, required bool open}) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final foreground = dark ? Colors.white : const Color(0xFF1F2329);
    final hoverColor =
        dark ? Colors.white.withOpacity(0.08) : const Color(0x140F172A);
    final openColor =
        dark ? Colors.white.withOpacity(0.14) : const Color(0x1F0F172A);
    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 7),
      decoration: BoxDecoration(
        color: open ? openColor : (hover ? hoverColor : Colors.transparent),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SvgPicture.asset(
            'assets/control_center.svg',
            width: 16,
            height: 16,
            colorFilter: ColorFilter.mode(foreground, BlendMode.srcIn),
          ),
          const SizedBox(width: 5),
          Text(
            translate('Control Center'),
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              height: 1.2,
              color: foreground,
            ),
          ),
        ],
      ),
    );
  }
}

/// Fullscreen floating control center (方案 C · 常驻迷你圆按钮): a draggable
/// 38px round button pinned at the top-right by default. The fullscreen window
/// hides the title bar, so this is the only in-UI way to reach the control
/// center (and the exit-fullscreen tile) while fullscreen.
class FullscreenControlCenterEntry extends StatefulWidget {
  final String id;
  final FFI ffi;
  final Function(bool) setFullscreen;
  final VoidCallback? onDisconnect;

  const FullscreenControlCenterEntry({
    Key? key,
    required this.id,
    required this.ffi,
    required this.setFullscreen,
    this.onDisconnect,
  }) : super(key: key);

  @override
  State<FullscreenControlCenterEntry> createState() =>
      _FullscreenControlCenterEntryState();
}

class _FullscreenControlCenterEntryState
    extends State<FullscreenControlCenterEntry> {
  static const double _buttonSize = 38;
  static const double _margin = 12;
  static const double _panelGap = 8;
  static const String _positionOptionKey = 'fullscreen-control-center-pos';

  /// Normalized position (0..1) of the button inside the movable area:
  /// (1, 0) is the default top-right corner. Stored as "fx,fy" in the local
  /// options so it survives across sessions and different screen sizes.
  Offset _normalized = const Offset(1, 0);

  /// Absolute top-left while dragging (normalized and persisted on release).
  Offset? _dragPos;

  @override
  void initState() {
    super.initState();
    _loadPosition();
  }

  Future<void> _loadPosition() async {
    try {
      final raw = bind.mainGetLocalOption(key: _positionOptionKey);
      if (raw.isEmpty) return;
      final parts = raw.split(',');
      if (parts.length != 2) return;
      final fx = double.tryParse(parts[0].trim());
      final fy = double.tryParse(parts[1].trim());
      if (fx == null || fy == null) return;
      if (!mounted) return;
      setState(() {
        _normalized = Offset(
            fx.clamp(0.0, 1.0).toDouble(), fy.clamp(0.0, 1.0).toDouble());
      });
    } catch (_) {}
  }

  void _persistPosition(Offset normalized) {
    try {
      bind.mainSetLocalOption(
        key: _positionOptionKey,
        value:
            '${normalized.dx.toStringAsFixed(4)},${normalized.dy.toStringAsFixed(4)}',
      );
    } catch (_) {}
  }

  Offset _positionFromNormalized(Size screen, Offset normalized) =>
      fullscreenControlCenterPosition(screen, normalized,
          buttonSize: _buttonSize, margin: _margin);

  void _onPanStart(DragStartDetails details) {
    final screen = MediaQuery.sizeOf(context);
    setState(() {
      _dragPos = _positionFromNormalized(screen, _normalized);
    });
  }

  void _onPanUpdate(DragUpdateDetails details) {
    final screen = MediaQuery.sizeOf(context);
    final current = _dragPos ?? _positionFromNormalized(screen, _normalized);
    final next = current + details.delta;
    final maxX = math.max(_margin, screen.width - _buttonSize - _margin);
    final maxY = math.max(_margin, screen.height - _buttonSize - _margin);
    setState(() {
      _dragPos = Offset(next.dx.clamp(_margin, maxX).toDouble(),
          next.dy.clamp(_margin, maxY).toDouble());
    });
  }

  void _onPanEnd(DragEndDetails details) {
    final pos = _dragPos;
    if (pos == null) return;
    final screen = MediaQuery.sizeOf(context);
    final normalized = fullscreenControlCenterNormalize(screen, pos,
        buttonSize: _buttonSize, margin: _margin);
    _persistPosition(normalized);
    setState(() {
      _normalized = normalized;
      _dragPos = null;
    });
  }

  /// Panel opens below the button, right-aligned with it; the menu layout
  /// clamps it inside the screen when the button is dragged near an edge.
  Offset _panelPosition(BuildContext context, GlobalKey buttonKey) {
    final panelWidth = _controlCenterPanelWidth(context);
    return Offset(_buttonSize - panelWidth, _buttonSize + _panelGap);
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final pos = _dragPos ?? _positionFromNormalized(screen, _normalized);
    return Positioned(
      left: pos.dx,
      top: pos.dy,
      child: Tooltip(
        message: translate('Control Center'),
        waitDuration: const Duration(seconds: 1),
        child: ControlCenterEntry(
          id: widget.id,
          ffi: widget.ffi,
          setFullscreen: widget.setFullscreen,
          onDisconnect: widget.onDisconnect,
          panelPosition: _panelPosition,
          onPanStart: _onPanStart,
          onPanUpdate: _onPanUpdate,
          onPanEnd: _onPanEnd,
          buttonBuilder: _buildButton,
        ),
      ),
    );
  }

  Widget _buildButton(BuildContext context,
      {required bool hover, required bool open}) {
    final background = open
        ? const Color(0xEB0F172A)
        : (hover ? const Color(0xD90F172A) : const Color(0xA60F172A));
    return Container(
      width: _buttonSize,
      height: _buttonSize,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: background,
        border: Border.all(color: Colors.white.withOpacity(0.22)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x470F172A),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: SvgPicture.asset(
        'assets/control_center.svg',
        width: 18,
        height: 18,
        colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn),
      ),
    );
  }
}

class _ControlCenterTabButton extends StatefulWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ControlCenterTabButton({
    Key? key,
    required this.label,
    required this.selected,
    required this.onTap,
  }) : super(key: key);

  @override
  State<_ControlCenterTabButton> createState() =>
      _ControlCenterTabButtonState();
}

class _ControlCenterTabButtonState extends State<_ControlCenterTabButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final Color background;
    if (widget.selected) {
      background = _kControlCenterBrand;
    } else if (_hover) {
      background =
          dark ? Colors.white.withOpacity(0.14) : _kControlCenterTabHover;
    } else {
      background = dark ? Colors.white.withOpacity(0.08) : _kControlCenterTabBg;
    }
    final Color foreground = widget.selected
        ? Colors.white
        : (dark ? theme.hintColor : _kControlCenterTabText);
    return Semantics(
      button: true,
      selected: widget.selected,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(vertical: 6),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                height: 1.2,
                fontWeight: FontWeight.w600,
                color: foreground,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ControlCenterPanel extends StatefulWidget {
  final String id;
  final FFI ffi;
  final Function(bool) setFullscreen;
  final VoidCallback? onDisconnect;

  const _ControlCenterPanel({
    Key? key,
    required this.id,
    required this.ffi,
    required this.setFullscreen,
    this.onDisconnect,
  }) : super(key: key);

  @override
  State<_ControlCenterPanel> createState() => _ControlCenterPanelState();
}

class _ControlCenterPanelState extends State<_ControlCenterPanel> {
  String _tabId = ControlCenterTabId.common;

  // Session values that can only be read asynchronously. Loaded once when
  // the panel opens; the menu closes after a change, so reopening reloads.
  String? _imageQuality;
  String? _codecPreference;
  String? _viewStyle;

  Future<List<TRadioMenu<String>>>? _qualityMenu;
  Future<List<TRadioMenu<String>>>? _codecMenu;

  FFI get ffi => widget.ffi;
  String get id => widget.id;
  PeerInfo get pi => ffi.ffiModel.pi;
  FfiModel get ffiModel => ffi.ffiModel;

  ScreenAdjustor get _screenAdjustor => ScreenAdjustor(
        id: id,
        ffi: ffi,
        cbExitFullscreen: () => widget.setFullscreen(false),
      );

  @override
  void initState() {
    super.initState();
    _loadSessionState();
  }

  Future<void> _loadSessionState() async {
    final sid = ffi.sessionId;
    try {
      final quality = await bind.sessionGetImageQuality(sessionId: sid);
      final codec = await bind.sessionGetOption(
          sessionId: sid, arg: kOptionCodecPreference);
      final viewStyle = await bind.sessionGetViewStyle(sessionId: sid);
      if (!mounted) return;
      setState(() {
        _imageQuality = quality;
        _codecPreference = codec;
        _viewStyle = viewStyle;
      });
    } catch (e) {
      debugPrint('Control center: failed to load session state: $e');
    }
  }

  ControlCenterSpec _spec() {
    final isDefaultConn = ffi.connType == ConnType.defaultConn;
    final canScreenshot = isDefaultConn &&
        bind.mainGetBuildinOption(key: kOptionHideToolbarScreenshot) != 'Y' &&
        bind.sessionGetCommonSync(
                sessionId: ffi.sessionId,
                key: 'is_screenshot_supported',
                param: '') ==
            'true';
    final canRecord =
        bind.mainGetLocalOption(key: kOptionHideRecordingButton) != 'Y' &&
            (ffi.recordingModel.start ||
                ffiModel.permissions['recording'] != false);
    final privacyModeState = PrivacyModeState.find(id);
    final canSwitchDisplay = privacyModeState.isEmpty ||
        allowDisplaySwitchInPrivacyMode(pi, privacyModeState.value);
    return ControlCenterSpec(
      hasMultipleDisplays: canSwitchDisplay && pi.displaysCount.value > 1,
      hasVirtualDisplay: showVirtualDisplayMenu(ffi),
      isDefaultConnection: isDefaultConn,
      isFullscreen: stateGlobal.fullscreen.isTrue,
      canScreenshot: canScreenshot,
      canRecord: canRecord,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Keep the panel usable in narrow remote windows instead of overflowing.
    final panelWidth = _controlCenterPanelWidth(context);
    return SizedBox(
      width: panelWidth,
      child: Obx(() {
        final spec = _spec();
        final tab = kControlCenterTabs.firstWhere(
          (t) => t.id == _tabId,
          orElse: () => kControlCenterTabs.first,
        );
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildTabBar(),
            _buildTileGrid(context, tab, spec),
          ],
        );
      }),
    );
  }

  Widget _buildTabBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
      child: Row(
        children: [
          for (var i = 0; i < kControlCenterTabs.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: _ControlCenterTabButton(
                label: translate(kControlCenterTabs[i].label),
                selected: kControlCenterTabs[i].id == _tabId,
                onTap: () {
                  final tabId = kControlCenterTabs[i].id;
                  if (_tabId != tabId) {
                    setState(() => _tabId = tabId);
                  }
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTileGrid(
      BuildContext context, ControlCenterTab tab, ControlCenterSpec spec) {
    final rows = <Widget>[];
    final tiles = tab.tiles;
    for (var i = 0; i < tiles.length; i += 2) {
      final left = tiles[i];
      final right = i + 1 < tiles.length ? tiles[i + 1] : null;
      rows.add(Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _buildTile(context, left, spec)),
          const SizedBox(width: 6),
          Expanded(
            child: right == null
                ? const SizedBox.shrink()
                : _buildTile(context, right, spec),
          ),
        ],
      ));
      if (i + 2 < tiles.length) rows.add(const SizedBox(height: 6));
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 2, 4, 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: rows,
      ),
    );
  }

  Widget _buildTile(
      BuildContext context, ControlCenterTile tile, ControlCenterSpec spec) {
    final enabled = spec.isTileEnabled(tile.id);
    final content = _tileContent(context, tile, enabled: enabled);
    final style = _tileButtonStyle(context, danger: tile.danger, enabled: enabled);
    if (!enabled) {
      return MenuItemButton(
        style: style,
        onPressed: null,
        child: content,
      );
    }
    final children = _tileMenuChildren(context, tile);
    if (children == null || children.isEmpty) {
      return MenuItemButton(
        style: style,
        onPressed: () {
          _menuDismissCallback(ffi);
          _onTileAction(context, tile);
        },
        child: content,
      );
    }
    return MenuAnchor(
      style: _ToolbarTheme.defaultMenuStyle(context),
      alignmentOffset: const Offset(0, 4),
      menuChildren:
          children.map((e) => _buildPointerTrackWidget(e, ffi)).toList(),
      builder: (anchorContext, controller, _) {
        return MenuItemButton(
          style: style,
          closeOnActivate: false,
          onPressed: () {
            _menuDismissCallback(ffi);
            if (controller.isOpen) {
              controller.close();
            } else {
              controller.open();
            }
          },
          child: content,
        );
      },
    );
  }

  /// Card-style tile, matching prototype A3: white card with a 1px line
  /// border, 9px radius, hover background/border tint and a 12px-ish two-line
  /// label. Danger tiles switch the text/icon/border to red.
  ButtonStyle _tileButtonStyle(BuildContext context,
      {required bool danger, required bool enabled}) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final background = dark ? theme.cardColor : Colors.white;
    final line = dark
        ? Colors.white.withOpacity(0.08)
        : (danger ? _kControlCenterDangerLine : _kControlCenterLine);
    final hoverLine = danger ? _kControlCenterDanger : _kControlCenterLineHover;
    final hoverBackground =
        dark ? Colors.white.withOpacity(0.06) : _kControlCenterTileHover;
    bool active(Set<MaterialState> states) =>
        states.contains(MaterialState.hovered) ||
        states.contains(MaterialState.pressed) ||
        states.contains(MaterialState.focused);
    return ButtonStyle(
      padding: const MaterialStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 9, vertical: 8)),
      minimumSize: const MaterialStatePropertyAll(Size.zero),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.standard,
      alignment: Alignment.centerLeft,
      backgroundColor: MaterialStateProperty.resolveWith((states) {
        if (enabled && active(states)) return hoverBackground;
        return background;
      }),
      side: MaterialStateProperty.resolveWith((states) {
        if (enabled && active(states)) return BorderSide(color: hoverLine);
        return BorderSide(color: line);
      }),
      shape: MaterialStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(9))),
      overlayColor: const MaterialStatePropertyAll(Colors.transparent),
    );
  }

  Widget _tileContent(BuildContext context, ControlCenterTile tile,
      {required bool enabled}) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final isFullscreen = stateGlobal.fullscreen.isTrue;
    final label =
        translate(controlCenterTileLabel(tile, isFullscreen: isFullscreen));
    final Color ink = tile.danger
        ? _kControlCenterDanger
        : (dark
            ? (theme.textTheme.bodyMedium?.color ?? Colors.white)
            : _kControlCenterInk);
    final Color sub = dark ? theme.hintColor : _kControlCenterSub;
    final Color iconColor = tile.danger
        ? _kControlCenterDanger
        : (dark ? Colors.white70 : _kControlCenterIcon);
    final titleColor = enabled ? ink : ink.withOpacity(0.38);
    final valueColor = enabled ? sub : sub.withOpacity(0.55);
    final effectiveIconColor =
        enabled ? iconColor : iconColor.withOpacity(0.38);
    final valueStyle = TextStyle(
      fontSize: 10.5,
      height: 1.3,
      fontWeight: FontWeight.w400,
      color: valueColor,
    );
    final Widget valueWidget;
    if (!enabled) {
      valueWidget = Text(
        translate('Not available'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: valueStyle,
      );
    } else if (tile.id == ControlCenterTileId.adaptive) {
      valueWidget = _AdaptiveTileValue(id: id, style: valueStyle);
    } else {
      valueWidget = Text(
        _tileValue(tile),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: valueStyle,
      );
    }
    return Row(
      children: [
        SizedBox(
          width: 18,
          height: 18,
          child: Icon(
            controlCenterTileIcon(tile, isFullscreen: isFullscreen),
            size: 17,
            color: effectiveIconColor,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.25,
                  fontWeight: FontWeight.w600,
                  color: titleColor,
                ),
              ),
              const SizedBox(height: 2),
              valueWidget,
            ],
          ),
        ),
      ],
    );
  }

  /// Current value of a tile. Runs inside the panel's [Obx], so any Rx read
  /// here keeps the value live.
  String _tileValue(ControlCenterTile tile) {
    switch (tile.id) {
      case ControlCenterTileId.virtualDisplay:
        return virtualDisplayTileValue(
          supported: showVirtualDisplayMenu(ffi),
          rustDeskIdd: pi.isRustDeskIdd,
          amyuniIdd: pi.isAmyuniIdd,
          rustDeskCount: pi.RustDeskVirtualDisplays.length,
          amyuniCount: pi.amyuniVirtualDisplayCount,
          translateText: translate,
        );
      case ControlCenterTileId.switchDisplay:
        final position = displayPositionLabel(
            CurrentDisplayState.find(id).value, pi.displays.length);
        return position.isEmpty
            ? translate('Not available')
            : '${translate('Monitor')} $position';
      case ControlCenterTileId.adaptive:
        final fit = ResolutionAutoFit.find(id)?.state.value ??
            const ResolutionFitState(
              mode: ResolutionFitMode.followLocal,
              trigger: ResolutionFitTrigger.realtime,
            );
        return adaptiveTileValue(fit, translateText: translate);
      case ControlCenterTileId.quality:
        return qualityTileValue(_imageQuality, translateText: translate);
      case ControlCenterTileId.sound:
        return soundTileValue(muted: _isMuted(), translateText: translate);
      case ControlCenterTileId.fullscreen:
        return 'Ctrl+Alt+F';
      case ControlCenterTileId.codec:
        return codecPreferenceLabel(
          _codecPreference,
          activeCodec: ffi.qualityMonitorModel.data.codecFormat,
          translateText: translate,
        );
      case ControlCenterTileId.displayOptions:
        return displayOptionsTileValue(
          viewStyle: _viewStyle,
          trueColor: _isTrueColorEnabled(),
          translateText: translate,
        );
      case ControlCenterTileId.sessionInfo:
        return sessionInfoTileValue(
          direct: ffiModel.direct,
          delay: ffi.qualityMonitorModel.data.delay,
          translateText: translate,
        );
      case ControlCenterTileId.security:
        return privacyTileValue(
          privacyOn: PrivacyModeState.find(id).isNotEmpty,
          inputBlocked: BlockInputState.find(id).value,
          translateText: translate,
        );
      case ControlCenterTileId.fileClipboard:
        return fileClipboardTileValue(
          fileCopy: _fileCopyPasteAvailable() ? _fileCopyPasteEnabled() : null,
          clipboardDisabled:
              _clipboardOptionAvailable() ? _clipboardDisabled() : null,
          translateText: translate,
        );
      case ControlCenterTileId.textChat:
        return translate('Open chat window');
      case ControlCenterTileId.inputDevices:
        final swapMouse = ffiModel.keyboard &&
            bind.sessionGetToggleOptionSync(
                sessionId: ffi.sessionId, arg: 'swap-left-right-mouse');
        return inputTileValue(
          showRemoteCursor: ShowRemoteCursorState.find(id).value,
          viewOnly: ffiModel.viewOnly,
          swapMouse: swapMouse,
          translateText: translate,
        );
      case ControlCenterTileId.toolsRecord:
        return ffi.recordingModel.start
            ? translate('Recording')
            : translate('Screenshot · Record · Terminal');
      case ControlCenterTileId.moreTools:
        return translate('Port forwarding · Camera · Refresh');
      case ControlCenterTileId.refresh:
        final hint = ShortcutDisplay.formatFor(kShortcutActionRefresh);
        return (hint == null || hint.isEmpty) ? 'F5' : hint;
      case ControlCenterTileId.screenshot:
        return ffiModel.timerScreenshot != null
            ? translate('Taking screenshot')
            : translate('Save to local');
      case ControlCenterTileId.record:
        return recordingTileValue(ffi.recordingModel.start,
            translateText: translate);
      case ControlCenterTileId.close:
        return translate('End this remote session');
      default:
        return '';
    }
  }

  bool _isMuted() {
    if (ffi.connType != ConnType.defaultConn ||
        ffiModel.permissions['audio'] == false) {
      return false;
    }
    return bind.sessionGetToggleOptionSync(
        sessionId: ffi.sessionId, arg: 'disable-audio');
  }

  bool _fileCopyPasteAvailable() {
    if (ffi.connType != ConnType.defaultConn ||
        !ffiModel.keyboard ||
        ffiModel.permissions['file'] == false) {
      return false;
    }
    // Mirrors toolbarDisplayToggle: older peers only support it on Windows.
    final isSupportIfPeer_1_2_3 = versionCmp(pi.version, '1.2.4') < 0 &&
        isWindows &&
        pi.platform == kPeerPlatformWindows;
    final isSupportIfPeer_1_2_4 = versionCmp(pi.version, '1.2.4') >= 0 &&
        bind.mainHasFileClipboard() &&
        pi.platformAdditions.containsKey(kPlatformAdditionsHasFileClipboard);
    return isSupportIfPeer_1_2_3 || isSupportIfPeer_1_2_4;
  }

  bool _fileCopyPasteEnabled() => bind.sessionGetToggleOptionSync(
      sessionId: ffi.sessionId, arg: kOptionEnableFileCopyPaste);

  bool _clipboardOptionAvailable() =>
      ffi.connType == ConnType.defaultConn &&
      ffiModel.keyboard &&
      ffiModel.permissions['clipboard'] != false;

  bool _clipboardDisabled() {
    final disabled = bind.sessionGetToggleOptionSync(
        sessionId: ffi.sessionId, arg: 'disable-clipboard');
    return ffiModel.viewOnly ? true : disabled;
  }

  bool _isTrueColorEnabled() =>
      bind.sessionGetToggleOptionSync(sessionId: ffi.sessionId, arg: 'i444');

  List<Widget>? _tileMenuChildren(
      BuildContext context, ControlCenterTile tile) {
    switch (tile.id) {
      case ControlCenterTileId.virtualDisplay:
        return getVirtualDisplayMenuChildren(ffi, id, null);
      case ControlCenterTileId.switchDisplay:
        return [_monitorMenu(context)];
      case ControlCenterTileId.adaptive:
        return [_adaptiveMenu(context)];
      case ControlCenterTileId.quality:
        return [_qualityMenuWidget()];
      case ControlCenterTileId.codec:
        return [_codecMenuWidget()];
      case ControlCenterTileId.displayOptions:
        return [
          _DisplayMenu(
            id: id,
            ffi: ffi,
            setFullscreen: widget.setFullscreen,
            sections: const {
              _DisplaySection.view,
              _DisplaySection.cursor,
              _DisplaySection.displayToggles,
              _DisplaySection.multiDisplay,
            },
          ),
        ];
      case ControlCenterTileId.sound:
        return [_soundMenu()];
      case ControlCenterTileId.security:
        return [_securityMenu(context)];
      case ControlCenterTileId.fileClipboard:
        return [_fileClipboardMenu(context)];
      case ControlCenterTileId.textChat:
        return _chatMenu(context);
      case ControlCenterTileId.inputDevices:
        return [_inputDevicesMenu(context)];
      case ControlCenterTileId.toolsRecord:
        return [_toolsMenu(context, primary: true)];
      case ControlCenterTileId.moreTools:
        return [_toolsMenu(context, primary: false)];
      case ControlCenterTileId.sessionInfo:
        return [_SessionInfoPanel(id: id, ffi: ffi)];
      default:
        return null;
    }
  }

  void _onTileAction(BuildContext context, ControlCenterTile tile) {
    switch (tile.id) {
      case ControlCenterTileId.fullscreen:
        widget.setFullscreen(!stateGlobal.fullscreen.isTrue);
        break;
      case ControlCenterTileId.textChat:
        _openTextChat();
        break;
      case ControlCenterTileId.refresh:
        _runControlAction(context, kShortcutActionRefresh);
        break;
      case ControlCenterTileId.screenshot:
        _runControlAction(context, kShortcutActionScreenshot);
        break;
      case ControlCenterTileId.record:
        ffi.recordingModel.toggle();
        break;
      case ControlCenterTileId.close:
        widget.onDisconnect?.call();
        break;
      default:
        break;
    }
  }

  /// Runs one of the shared toolbar actions (screenshot cooldown, refresh,
  /// etc.) so the tile behaves exactly like the matching toolbar item.
  void _runControlAction(BuildContext context, String actionId) {
    final controls = toolbarControls(context, id, ffi);
    for (final item in controls) {
      if (!item.divider && item.actionId == actionId) {
        if (item.onPressed != null) {
          item.onPressed!.call();
        } else {
          showToast(translate('Not available'));
        }
        return;
      }
    }
    showToast(translate('Not available'));
  }

  void _openTextChat() {
    ffi.chatModel.changeCurrentKey(MessageKey(ffi.id, ChatModel.clientModeID));
    ffi.chatModel.toggleChatOverlay();
  }

  /// Monitor picker migrated from the floating toolbar's monitor menu:
  /// choose a specific display, all monitors, or open displays as individual
  /// windows.
  Widget _monitorMenu(BuildContext context) {
    final rows = <Widget>[];
    final display = CurrentDisplayState.find(id);
    final theme = Theme.of(context);
    final check =
        Icon(Icons.check, size: 16, color: theme.colorScheme.primary);
    for (var i = 0; i < pi.displays.length; i++) {
      rows.add(MenuButton(
        ffi: ffi,
        onPressed: () => _selectMonitor(i),
        trailingIcon: display.value == i ? check : null,
        child: Text('${translate('Monitor')} ${i + 1}'),
      ));
    }
    final supportIndividualWindows = !isWeb && pi.isSupportMultiDisplay;
    if (supportIndividualWindows && pi.displays.length > 1) {
      rows.add(MenuButton(
        ffi: ffi,
        onPressed: () => _selectMonitor(kAllDisplayValue),
        trailingIcon: display.value == kAllDisplayValue ? check : null,
        child: Text(translate('All monitors')),
      ));
      rows.add(CkbMenuButton(
        value: bind.sessionGetDisplaysAsIndividualWindows(
                sessionId: ffi.sessionId) ==
            'Y',
        onChanged: (value) async {
          if (value == null) return;
          await bind.sessionSetDisplaysAsIndividualWindows(
              sessionId: ffi.sessionId, value: value ? 'Y' : 'N');
        },
        child: Text(translate('Show displays as individual windows')),
        ffi: ffi,
      ));
    }
    if (rows.isEmpty) rows.add(_unavailableRow());
    return _column(rows);
  }

  void _selectMonitor(int i) {
    final privacyModeState = PrivacyModeState.find(id);
    if (privacyModeState.isNotEmpty &&
        !allowDisplaySwitchInPrivacyMode(pi, privacyModeState.value)) {
      return;
    }
    final display = CurrentDisplayState.find(id);
    if (display.value == i) return;
    final asIndividualWindows = pi.isSupportMultiDisplay &&
        bind.sessionGetDisplaysAsIndividualWindows(sessionId: ffi.sessionId) ==
            'Y';
    if (asIndividualWindows) {
      openMonitorInNewTabOrWindow(i, ffi.id, pi);
    } else {
      openMonitorInTheSameTab(i, ffi, pi, updateCursorPos: true);
    }
  }

  /// Chat tile panel migrated from the toolbar chat menu: text chat plus
  /// voice call (request / waiting / connected audio input + stop). Returns
  /// null when voice call is hidden so the tile stays a direct chat action.
  List<Widget>? _chatMenu(BuildContext context) {
    if (isWeb ||
        bind.mainGetBuildinOption(key: kOptionHideToolbarVoiceCall) == 'Y') {
      return null;
    }
    return [_chatVoicePanel(context)];
  }

  Widget _chatVoicePanel(BuildContext context) {
    final rows = <Widget>[];
    rows.add(MenuButton(
      ffi: ffi,
      onPressed: _openTextChat,
      child: Text(translate('Text chat')),
    ));
    switch (ffi.chatModel.voiceCallStatus.value) {
      case VoiceCallStatus.waitingForResponse:
        rows.add(MenuButton(
          ffi: ffi,
          onPressed: () => bind.sessionCloseVoiceCall(sessionId: ffi.sessionId),
          child: Text(translate('Waiting')),
        ));
        break;
      case VoiceCallStatus.connected:
        rows.add(AudioInput(
          builder: (devices, currentDevice, setDevice) {
            return Column(
              children: devices
                  .map((d) => RdoMenuButton<String>(
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 220),
                          child: Text(d, overflow: TextOverflow.ellipsis),
                        ),
                        value: d,
                        groupValue: currentDevice,
                        onChanged: (v) {
                          if (v != null) setDevice(v);
                        },
                        ffi: ffi,
                      ))
                  .toList(),
            );
          },
          isCm: false,
          isVoiceCall: true,
        ));
        rows.add(MenuButton(
          ffi: ffi,
          onPressed: () => bind.sessionCloseVoiceCall(sessionId: ffi.sessionId),
          child: Text(translate('Stop voice call')),
        ));
        break;
      default:
        rows.add(MenuButton(
          ffi: ffi,
          onPressed: () =>
              bind.sessionRequestVoiceCall(sessionId: ffi.sessionId),
          child: Text(translate('Voice call')),
        ));
    }
    return _column(rows, withDividers: true);
  }

  Widget _menuHint(BuildContext context, String text) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Text(
        translate(text),
        style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
      ),
    );
  }

  Widget _unavailableRow() {
    return MenuButton(
      ffi: ffi,
      onPressed: null,
      child: Text(translate('Not available')),
    );
  }

  Widget _column(List<Widget> children, {bool withDividers = false}) {
    final items = <Widget>[];
    for (final child in children) {
      if (withDividers && items.isNotEmpty) items.add(const Divider());
      items.add(child);
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: items,
    );
  }

  Widget _adaptiveMenu(BuildContext context) {
    final visible = ffiModel.keyboard &&
        pi.currentDisplay != kAllDisplayValue &&
        (ffiModel.isVirtualDisplayResolution || pi.resolutions.isNotEmpty);
    if (!visible) {
      return _column([
        MenuButton(
          ffi: ffi,
          onPressed: () {},
          child: _menuTile(
            context,
            'Keep remote resolution',
            description:
                'This session cannot change the controlled PC\'s resolution',
          ),
        ),
      ]);
    }
    return _ResolutionsMenu(
      id: id,
      ffi: ffi,
      screenAdjustor: _screenAdjustor,
      embedded: true,
    );
  }

  Widget _qualityMenuWidget() {
    _qualityMenu ??= toolbarImageQuality(context, id, ffi);
    return FutureBuilder<List<TRadioMenu<String>>>(
      future: _qualityMenu,
      builder: (context, snapshot) {
        final items = snapshot.data;
        if (items == null) return _menuHint(context, 'Loading...');
        return _column(items
            .map((e) => RdoMenuButton<String>(
                  value: e.value,
                  groupValue: e.groupValue,
                  onChanged: e.onChanged,
                  child: e.child,
                  ffi: ffi,
                ))
            .toList());
      },
    );
  }

  Widget _codecMenuWidget() {
    _codecMenu ??= toolbarCodec(context, id, ffi);
    return FutureBuilder<List<TRadioMenu<String>>>(
      future: _codecMenu,
      builder: (context, snapshot) {
        final items = snapshot.data;
        if (items == null) return _menuHint(context, 'Loading...');
        if (items.isEmpty) return _menuHint(context, 'Not available');
        return _column(items
            .map((e) => RdoMenuButton<String>(
                  value: e.value,
                  groupValue: e.groupValue,
                  onChanged: e.onChanged,
                  child: e.child,
                  ffi: ffi,
                ))
            .toList());
      },
    );
  }

  Widget _soundMenu() {
    final allowed = ffi.connType == ConnType.defaultConn &&
        ffiModel.permissions['audio'] != false;
    if (!allowed) return _unavailableRow();
    return _column([
      CkbMenuButton(
        value: _isMuted(),
        ffi: ffi,
        onChanged: (value) {
          if (value == null) return;
          bind.sessionToggleOption(
              sessionId: ffi.sessionId, value: 'disable-audio');
        },
        child: Text(translate('Mute')),
      ),
    ]);
  }

  /// Returns the toolbar control item with [actionId], if the session offers
  /// it, wrapped in a menu row with the same action and trailing icon.
  Widget? _controlByAction(List<TTextMenu> controls, String actionId) {
    for (final item in controls) {
      if (!item.divider && item.actionId == actionId) {
        return MenuButton(
          ffi: ffi,
          onPressed: item.onPressed,
          trailingIcon: item.trailingIcon,
          child: item.getChild(),
        );
      }
    }
    return null;
  }

  /// Some toolbar controls (like Note) are not shortcut-bound, so they carry
  /// no action id; match their label instead.
  Widget? _controlByLabel(List<TTextMenu> controls, String label) {
    final wanted = translate(label);
    for (final item in controls) {
      if (item.divider) continue;
      final child = item.child;
      if (child is Text && child.data == wanted) {
        return MenuButton(
          ffi: ffi,
          onPressed: item.onPressed,
          trailingIcon: item.trailingIcon,
          child: item.getChild(),
        );
      }
    }
    return null;
  }

  Widget _securityMenu(BuildContext context) {
    final rows = <Widget>[];
    final privacyModeState = PrivacyModeState.find(id);
    if (ffi.connType == ConnType.defaultConn &&
        (pi.features.privacyMode || privacyModeState.isNotEmpty) &&
        (ffiModel.keyboard || privacyModeState.isNotEmpty)) {
      final privacyList =
          toolbarPrivacyMode(privacyModeState, context, id, ffi);
      if (privacyList.length == 1) {
        rows.add(CkbMenuButton(
          value: privacyList[0].value,
          onChanged: privacyList[0].onChanged,
          child: privacyList[0].child,
          ffi: ffi,
        ));
      } else if (privacyList.length > 1) {
        rows.add(_SubmenuButton(
          ffi: ffi,
          child: Text(translate('Privacy mode')),
          menuChildren: privacyList
              .map((e) => CkbMenuButton(
                  value: e.value,
                  onChanged: e.onChanged,
                  child: e.child,
                  ffi: ffi))
              .toList(),
        ));
      }
    }
    final controls = toolbarControls(context, id, ffi);
    final blockInput =
        _controlByAction(controls, kShortcutActionToggleBlockInput);
    if (blockInput != null) rows.add(blockInput);
    rows.add(_DisplayMenu(
      id: id,
      ffi: ffi,
      setFullscreen: widget.setFullscreen,
      sections: const {_DisplaySection.session},
    ));
    if (ffi.connType == ConnType.defaultConn &&
        ffiModel.permissions['keyboard'] != false &&
        bind.mainGetBuildinOption(key: kOptionHideToolbarOsPassword) != 'Y') {
      rows.add(MenuButton(
        ffi: ffi,
        onPressed: () =>
            handleOsPasswordAction(ffi.sessionId, ffi.dialogManager),
        trailingIcon: IconButton(
          onPressed: () =>
              handleOsPasswordEditIcon(ffi.sessionId, ffi.dialogManager),
          icon: const Icon(Icons.edit, size: 16),
          tooltip: translate('Set OS password'),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
        ),
        child: Text(translate('OS Password')),
      ));
    }
    if (ffi.connType == ConnType.defaultConn &&
        ffiModel.permissions['keyboard'] != false &&
        ffi.elevationModel.showRequestMenu) {
      rows.add(MenuButton(
        ffi: ffi,
        onPressed: () =>
            showRequestElevationDialog(ffi.sessionId, ffi.dialogManager),
        child: Text(translate('Request Elevation')),
      ));
    }
    if (rows.isEmpty) rows.add(_unavailableRow());
    return _column(rows);
  }

  Widget _fileClipboardMenu(BuildContext context) {
    final rows = <Widget>[];
    final isDefaultConn = ffi.connType == ConnType.defaultConn;
    if (isDefaultConn && isDesktop) {
      rows.add(MenuButton(
        ffi: ffi,
        onPressed: () => _connectWithToken(context, isFileTransfer: true),
        child: Text(translate('Transfer file')),
      ));
    }
    final controls = toolbarControls(context, id, ffi);
    final paste =
        _controlByAction(controls, kShortcutActionSendClipboardKeystrokes);
    if (paste != null) rows.add(paste);
    final toggles = _DisplayMenu(
      id: id,
      ffi: ffi,
      setFullscreen: widget.setFullscreen,
      sections: const {_DisplaySection.clipboard},
    );
    if (rows.isEmpty) return toggles;
    return _column([...rows, toggles], withDividers: true);
  }

  /// Input & devices panel: cursor toggles, every keyboard setting that used
  /// to live in the toolbar keyboard menu (mode, local layout, input source,
  /// lock indicators, view-only, show my cursor, system shortcuts, sync lock
  /// keys, mouse toggles, trackpad speed) and Android peer actions.
  Widget _inputDevicesMenu(BuildContext context) {
    final rows = <Widget>[];
    final isDefaultConn = ffi.connType == ConnType.defaultConn;
    if (isDefaultConn) {
      rows.add(_DisplayMenu(
        id: id,
        ffi: ffi,
        setFullscreen: widget.setFullscreen,
        sections: const {_DisplaySection.cursor},
      ));
    }
    final keyboardMenu = _KeyboardMenu(id: id, ffi: ffi);
    if (ffiModel.keyboard) {
      rows.add(_column([
        keyboardMenu.keyboardMode(),
        keyboardMenu.localKeyboardType(),
        keyboardMenu.inputSource(),
        keyboardMenu.lockStateIndicators(),
        keyboardMenu.viewMode(),
        if ([kPeerPlatformWindows, kPeerPlatformMacOS, kPeerPlatformLinux]
            .contains(pi.platform))
          keyboardMenu.showMyCursor(),
        keyboardMenu.sendSystemShortcutsToggle(),
        keyboardMenu.syncLocalLockToggle(),
      ]));
      final waylandReset = _controlByLabel(
          toolbarControls(context, id, ffi),
          'wayland-keyboard-input-reset-choice-tip');
      if (waylandReset != null) rows.add(waylandReset);
    }
    final toggles = toolbarKeyboardToggles(ffi);
    if (toggles.isNotEmpty) {
      rows.add(_column(toggles
          .map((e) => CkbMenuButton(
                value: e.value,
                onChanged: e.onChanged,
                child: e.child,
                ffi: ffi,
              ))
          .toList()));
    }
    if (isDesktop && ffiModel.keyboard) {
      final enabled = !ffiModel.viewOnly;
      rows.add(MenuButton(
        ffi: ffi,
        onPressed:
            enabled ? () => trackpadSpeedDialog(ffi.sessionId, ffi) : null,
        child: Text(translate('Trackpad speed')),
      ));
    }
    if (pi.platform == kPeerPlatformAndroid) {
      final mobile = keyboardMenu.mobileActions();
      if (mobile.isNotEmpty) rows.add(_column(mobile));
    }
    if (rows.isEmpty) rows.add(_unavailableRow());
    return _column(rows, withDividers: true);
  }

  Widget _toolsMenu(BuildContext context, {required bool primary}) {
    final rows = <Widget>[];
    final isDefaultConn = ffi.connType == ConnType.defaultConn;
    final controls = toolbarControls(context, id, ffi);
    if (primary) {
      final recordingAvailable =
          bind.mainGetLocalOption(key: kOptionHideRecordingButton) != 'Y' &&
              (ffi.recordingModel.start ||
                  ffiModel.permissions['recording'] != false);
      if (recordingAvailable) {
        rows.add(MenuButton(
          ffi: ffi,
          onPressed: () => ffi.recordingModel.toggle(),
          child: Text(translate(ffi.recordingModel.start
              ? 'Stop session recording'
              : 'Start session recording')),
        ));
      }
      final screenshot = _controlByAction(controls, kShortcutActionScreenshot);
      if (screenshot != null) rows.add(screenshot);
      if (isDefaultConn && isDesktop) {
        final terminal = _connectRow(
          context,
          label: 'Terminal (beta)',
          isTerminal: true,
          enabled: bind.mainGetBuildinOption(key: kOptionHideToolbarTerminal) !=
                  'Y' &&
              !isTerminalMenuHidden(),
        );
        if (terminal != null) rows.add(terminal);
      }
      final switchSides =
          _controlByAction(controls, kShortcutActionSwitchSides);
      if (switchSides != null) rows.add(switchSides);
      if (isDefaultConn && !bind.isDisableAccount()) {
        final note = _controlByLabel(controls, 'Note');
        if (note != null) rows.add(note);
      }
    } else {
      if (isDefaultConn && isDesktop) {
        final tcp = _connectRow(
          context,
          label: 'TCP tunneling',
          isTcpTunneling: true,
          enabled:
              bind.mainGetBuildinOption(key: kOptionHideToolbarTcpTunneling) !=
                      'Y' &&
                  !isTcpTunnelingMenuHidden(),
        );
        if (tcp != null) rows.add(tcp);
        final camera = _connectRow(
          context,
          label: 'View camera',
          isViewCamera: true,
          enabled:
              bind.mainGetBuildinOption(key: kOptionHideToolbarViewCamera) !=
                      'Y' &&
                  !isViewCameraMenuHidden(),
        );
        if (camera != null) rows.add(camera);
      }
      final refresh = _controlByAction(controls, kShortcutActionRefresh);
      if (refresh != null) rows.add(refresh);
      final ctrlAltDel =
          _controlByAction(controls, kShortcutActionSendCtrlAltDel);
      if (ctrlAltDel != null) rows.add(ctrlAltDel);
      final restart = _controlByAction(controls, kShortcutActionRestartRemote);
      if (restart != null) rows.add(restart);
      final insertLock = _controlByAction(controls, kShortcutActionInsertLock);
      if (insertLock != null) rows.add(insertLock);
    }
    if (rows.isEmpty) rows.add(_unavailableRow());
    return _column(rows);
  }

  Widget? _connectRow(
    BuildContext context, {
    required String label,
    bool isFileTransfer = false,
    bool isViewCamera = false,
    bool isTerminal = false,
    bool isTcpTunneling = false,
    required bool enabled,
  }) {
    if (!enabled) return null;
    return MenuButton(
      ffi: ffi,
      onPressed: () => _connectWithToken(
        context,
        isFileTransfer: isFileTransfer,
        isViewCamera: isViewCamera,
        isTerminal: isTerminal,
        isTcpTunneling: isTcpTunneling,
      ),
      child: Text(translate(label)),
    );
  }

  /// Opens a second connection to the same peer (file transfer, terminal,
  /// camera, port forwarding) reusing the current session's connection token,
  /// the same way the toolbar control menu does.
  void _connectWithToken(
    BuildContext context, {
    bool isFileTransfer = false,
    bool isViewCamera = false,
    bool isTcpTunneling = false,
    bool isTerminal = false,
  }) {
    final sessionId = ffi.sessionId;
    final connToken = bind.sessionGetConnToken(sessionId: sessionId);
    connect(
      context,
      id,
      loginMethod: bind.sessionGetCommonSync(
              sessionId: sessionId, key: 'login_method', param: '') ??
          '',
      isFileTransfer: isFileTransfer,
      isViewCamera: isViewCamera,
      isTerminal: isTerminal,
      isTcpTunneling: isTcpTunneling,
      connToken: connToken,
    );
  }
}

/// Live current value of the adaptive tile. Uses a [ValueListenableBuilder] so
/// the tile updates as soon as [ResolutionAutoFit] applies a new fit, without
/// rebuilding the whole control center.
class _AdaptiveTileValue extends StatelessWidget {
  final String id;
  final TextStyle? style;

  const _AdaptiveTileValue({Key? key, required this.id, this.style})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    final listenable = ResolutionAutoFit.find(id)?.state;
    if (listenable == null) {
      return Text(
        adaptiveTileValue(
          const ResolutionFitState(
            mode: ResolutionFitMode.followLocal,
            trigger: ResolutionFitTrigger.realtime,
          ),
          translateText: translate,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }
    return ValueListenableBuilder<ResolutionFitState>(
      valueListenable: listenable,
      builder: (context, fit, _) => Text(
        adaptiveTileValue(fit, translateText: translate),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      ),
    );
  }
}

/// Session information panel opened from the "Session info" tiles: what the
/// connection is, how it performs and which display is being controlled.
class _SessionInfoPanel extends StatelessWidget {
  final String id;
  final FFI ffi;

  const _SessionInfoPanel({Key? key, required this.id, required this.ffi})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ffiModel = ffi.ffiModel;
    final pi = ffiModel.pi;
    final conn = ConnectionTypeState.find(id);
    final fingerprint = FingerprintState.find(id);
    final adaptor = ResolutionAutoFit.find(id);
    final labelStyle =
        theme.textTheme.bodySmall?.copyWith(color: theme.hintColor);
    final valueStyle = theme.textTheme.bodySmall?.copyWith(
      fontWeight: FontWeight.w500,
    );
    Widget row(String label, String value) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 92,
              child: Text(translate(label), style: labelStyle),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                value.isEmpty ? '-' : value,
                style: valueStyle,
              ),
            ),
          ],
        ),
      );
    }

    return SizedBox(
      width: 300,
      child: Obx(() {
        final secure = conn.secure.value == ConnectionType.strSecure;
        final direct = conn.direct.value == ConnectionType.strDirect;
        final connectionText = conn.isValid()
            ? getConnectionText(secure, direct, conn.stream_type.value)
            : translate('Not available');
        final fit = adaptor?.state.value ??
            const ResolutionFitState(
              mode: ResolutionFitMode.followLocal,
              trigger: ResolutionFitTrigger.realtime,
            );
        final scale = pi.scaleOfDisplay(pi.currentDisplay);
        final rect = ffiModel.rect;
        final resolution = rect == null || scale <= 0
            ? '-'
            : '${(rect.width / scale).round()}×${(rect.height / scale).round()}';
        final data = ffi.qualityMonitorModel.data;
        final platformVersion =
            [pi.platform, pi.version].where((e) => e.isNotEmpty).join(' ');
        final fp = fingerprint.value;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            row('Connection', connectionText),
            row('ID', ffi.id),
            row('Peer', platformVersion),
            row('Resolution', resolution),
            row('Adaptive', adaptiveTileValue(fit, translateText: translate)),
            if (data.codecFormat != null && data.codecFormat!.isNotEmpty)
              row('Codec', data.codecFormat!),
            if (data.delay != null && data.delay!.isNotEmpty)
              row('Delay', data.delay!),
            if (data.speed != null && data.speed!.isNotEmpty)
              row('Speed', data.speed!),
            if (data.fps != null && data.fps!.isNotEmpty) row('FPS', data.fps!),
            row(
              'Privacy mode',
              translate(PrivacyModeState.find(id).isNotEmpty ? 'On' : 'Off'),
            ),
            row('Fingerprint', fp.isEmpty ? 'N/A' : fp),
          ],
        );
      }),
    );
  }
}

class _ControlMenu extends StatelessWidget {
  final String id;
  final FFI ffi;
  final ToolbarState state;
  _ControlMenu(
      {Key? key, required this.id, required this.ffi, required this.state})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return _IconSubmenuButton(
        tooltip: 'Control Actions',
        svg: "assets/actions.svg",
        color: _ToolbarTheme.blueColor,
        hoverColor: _ToolbarTheme.hoverBlueColor,
        ffi: ffi,
        menuChildrenGetter: (_) => toolbarControls(context, id, ffi).map((e) {
              if (e.divider) {
                return Divider();
              } else {
                final hint = e.actionId == null
                    ? null
                    : ShortcutDisplay.formatFor(e.actionId!);
                final child = hint == null
                    ? e.child
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Label shrinks to fit, the hint gets a fixed column
                          // so every row's shortcut lines up.
                          Flexible(child: e.child),
                          const SizedBox(width: 16),
                          SizedBox(
                            width: _kControlMenuHintWidth,
                            child: Text(
                              hint,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.right,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: Theme.of(context).hintColor,
                                  ),
                            ),
                          ),
                        ],
                      );
                return MenuButton(
                    child: child,
                    onPressed: e.onPressed,
                    ffi: ffi,
                    trailingIcon: e.trailingIcon);
              }
            }).toList());
  }
}

class ScreenAdjustor {
  final String id;
  final FFI ffi;
  final VoidCallback cbExitFullscreen;
  window_size.Screen? _screen;
  Size? _waylandMaximizedWorkAreaSize;
  Rect? _waylandWorkAreaScreenFrame;
  double? _waylandWorkAreaScaleFactor;
  Rect? _x11WorkArea;
  Rect? _x11WorkAreaScreenFrame;
  double? _x11WorkAreaScaleFactor;

  ScreenAdjustor({
    required this.id,
    required this.ffi,
    required this.cbExitFullscreen,
  });

  bool get isFullscreen => stateGlobal.fullscreen.isTrue;
  int get windowId => stateGlobal.windowId;

  Future<bool?> isWindowMaximized() async {
    try {
      return await WindowController.fromWindowId(windowId).isMaximized();
    } catch (_) {
      // The delayed resolution callback may run after the window is disposed.
      return null;
    }
  }

  adjustWindow(BuildContext context) {
    return futureBuilder(
        future: isWindowCanBeAdjusted(context),
        hasData: (data) {
          final visible = data as bool;
          if (!visible) return Offstage();
          return Column(
            children: [
              MenuButton(
                  child: Text(translate('Adjust Window')),
                  onPressed: () => doAdjustWindow(context),
                  ffi: ffi),
              Divider(),
            ],
          );
        });
  }

  // Linux screen and work-area coordinates can use different units or become
  // unreliable across Wayland/X11 state changes, so normalize reported frames
  // and cache usable work-area measurements before sizing the window.

  Future<void> _updateLinuxWorkAreaCache({
    required window_size.Screen screen,
    required Rect wndRect,
    required bool isWayland,
    required bool isX11,
    required bool forMenu,
  }) async {
    if (isWayland &&
        (_waylandWorkAreaScreenFrame != screen.frame ||
            _waylandWorkAreaScaleFactor != screen.scaleFactor)) {
      _waylandMaximizedWorkAreaSize = null;
      _waylandWorkAreaScreenFrame = screen.frame;
      _waylandWorkAreaScaleFactor = screen.scaleFactor;
    }
    if (isWayland &&
        forMenu &&
        !isFullscreen &&
        await isWindowMaximized() == true) {
      _waylandMaximizedWorkAreaSize = wndRect.size;
    }
    if (isX11 &&
        (_x11WorkAreaScreenFrame != screen.frame ||
            _x11WorkAreaScaleFactor != screen.scaleFactor)) {
      _x11WorkArea = null;
      _x11WorkAreaScreenFrame = screen.frame;
      _x11WorkAreaScaleFactor = screen.scaleFactor;
    }
    if (isX11 && forMenu && !isFullscreen) {
      _x11WorkArea = screen.visibleFrame;
    }
  }

  Future<Rect?> _getEffectiveScreenFrame({
    required window_size.Screen screen,
    required bool isWayland,
    required bool isX11,
    required bool forMenu,
  }) async {
    Rect frameRect = screen.visibleFrame;
    if (isMacOS && forMenu && isFullscreen) {
      List<double>? workArea;
      try {
        workArea = await kMacOSPermChannel
            .invokeListMethod<double>('getMacOSWorkAreaSize');
      } catch (_) {
        return null;
      }
      if (workArea == null || workArea.length != 2) {
        return null;
      }
      frameRect = Rect.fromLTWH(
        frameRect.left,
        frameRect.top,
        workArea[0] < frameRect.width ? workArea[0] : frameRect.width,
        workArea[1] < frameRect.height ? workArea[1] : frameRect.height,
      );
    }
    final x11WorkArea = _x11WorkArea;
    if (isX11 &&
        forMenu &&
        isFullscreen &&
        x11WorkArea != null &&
        (x11WorkArea.width < frameRect.width ||
            x11WorkArea.height < frameRect.height)) {
      frameRect = x11WorkArea;
    }
    final screenScale = screen.scaleFactor;
    if (isWayland && screenScale > 1.01) {
      String monitorLayoutMode;
      try {
        monitorLayoutMode =
            await bind.mainGetCommon(key: 'gnome-monitor-layout-mode');
      } catch (_) {
        monitorLayoutMode = '';
      }
      if (monitorLayoutMode == 'physical') {
        frameRect = Rect.fromLTRB(
          frameRect.left / screenScale,
          frameRect.top / screenScale,
          frameRect.right / screenScale,
          frameRect.bottom / screenScale,
        );
      }
    }
    return frameRect;
  }

  Future<Rect?> _getAdjustedWindowFrame(Size mediaSize,
      {bool forMenu = false}) async {
    final screen = _screen;
    if (screen != null) {
      // Windows window frames use physical pixels while Flutter view sizes are
      // logical. macOS and Linux window frames use the same units as Flutter.
      double scale = isWindows ? screen.scaleFactor : 1.0;
      final Rect wndRect;
      try {
        wndRect = await WindowController.fromWindowId(windowId).getFrame();
      } catch (e) {
        debugPrint("Failed to get frame of window $windowId, it may be hidden");
        return null;
      }
      // On Windows, wndRect is GetWindowRect while mediaSize is GetClientRect.
      // https://stackoverflow.com/a/7561083
      double magicWidth =
          wndRect.right - wndRect.left - mediaSize.width * scale;
      double magicHeight =
          wndRect.bottom - wndRect.top - mediaSize.height * scale;
      final canvasModel = ffi.canvasModel;
      // canvasModel.scale is the rendered scale and already applies kIgnoreDpi.
      // Use it instead of the remote source resolution.
      final isWayland = isLinux && bind.mainCurrentIsWayland();
      final isX11 = isLinux && !isWayland;
      await _updateLinuxWorkAreaCache(
        screen: screen,
        wndRect: wndRect,
        isWayland: isWayland,
        isX11: isX11,
        forMenu: forMenu,
      );
      if (isWindows && forMenu && isFullscreen) {
        // desktop_multi_window's hidden title bar keeps 8 physical pixels on
        // each horizontal edge and at the bottom, plus up to 1px at the top.
        // Fullscreen removes these in WM_NCCALCSIZE, so predict the restored
        // frame's worst-case padding when deciding whether to show the menu.
        magicWidth = 16.0;
        magicHeight = 9.0;
      }
      double horizontalEdges;
      double verticalEdges;
      if (forMenu && (isLinux || ((isMacOS || isWindows) && isFullscreen))) {
        // Linux Adjust Window unmaximizes; macOS and Windows exit fullscreen
        // before resizing. Predict the restored normal-window edges when
        // deciding whether to show the menu item.
        final resizePadding = isLinux && !kUseCompatibleUiMode
            ? kDragToResizeAreaPaddingSize
            : 0.0;
        final windowEdge = kWindowBorderWidth + resizePadding;
        horizontalEdges = windowEdge * 2;
        verticalEdges = kDesktopRemoteTabBarHeight + windowEdge * 2;
      } else {
        horizontalEdges = CanvasModel.leftToEdge + CanvasModel.rightToEdge;
        verticalEdges = CanvasModel.topToEdge + CanvasModel.bottomToEdge;
      }
      final width = (canvasModel.getDisplayWidth() * canvasModel.scale +
                  horizontalEdges) *
              scale +
          magicWidth;
      final height =
          (canvasModel.getDisplayHeight() * canvasModel.scale + verticalEdges) *
                  scale +
              magicHeight;
      double left = wndRect.left + (wndRect.width - width) / 2;
      double top = wndRect.top + (wndRect.height - height) / 2;

      final frameRect = await _getEffectiveScreenFrame(
        screen: screen,
        isWayland: isWayland,
        isX11: isX11,
        forMenu: forMenu,
      );
      if (frameRect == null) {
        return null;
      }
      var availableSize = frameRect.size;
      if (isWayland && forMenu && _waylandMaximizedWorkAreaSize != null) {
        final cachedSize = _waylandMaximizedWorkAreaSize!;
        availableSize = Size(
          cachedSize.width < availableSize.width
              ? cachedSize.width
              : availableSize.width,
          cachedSize.height < availableSize.height
              ? cachedSize.height
              : availableSize.height,
        );
      }
      // A window frame cannot be smaller than its client area. Tolerate small
      // floating-point differences; larger negative values mean the native
      // frame and Flutter view metrics are not synchronized.
      if (magicWidth < -0.1 || magicHeight < -0.1) {
        return null;
      }
      // Reject implausibly small targets to avoid hiding the window.
      if (width < 300 || height < 300) {
        return null;
      }
      // The remote size may change after the menu is built. Reject targets
      // that exceed the available area.
      final exceedsScreen =
          width > availableSize.width || height > availableSize.height;
      if (exceedsScreen) {
        return null;
      }
      if (left < frameRect.left) {
        left = frameRect.left;
      }
      if (top < frameRect.top) {
        top = frameRect.top;
      }
      if ((left + width) > frameRect.right) {
        left = frameRect.right - width;
      }
      if ((top + height) > frameRect.bottom) {
        top = frameRect.bottom - height;
      }
      return Rect.fromLTWH(left, top, width, height);
    }
    return null;
  }

  doAdjustWindow([BuildContext? context]) async {
    // A resolution change is adjusted after a delay, when the menu context may
    // already be disposed. Each desktop_multi_window window has its own engine,
    // so that engine's first view is the current window.
    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (context == null && views.isEmpty) {
      return;
    }
    final view = context != null ? View.of(context) : views.first;
    await updateScreen();
    if (_screen != null) {
      final wc = WindowController.fromWindowId(windowId);
      final wasFullscreen = isFullscreen;
      cbExitFullscreen();
      if (wasFullscreen) {
        // Wait for the native fullscreen exit to update the window frame.
        await Future.delayed(Duration(milliseconds: 700));
        await updateScreen();
      }
      if (isLinux) {
        final isMaximized = await isWindowMaximized();
        if (isMaximized == null) {
          return;
        }
        if (isMaximized == true) {
          // setFrame may be ignored while the native window is maximized.
          try {
            await wc.unmaximize();
          } catch (_) {
            return;
          }
          // onWindowUnmaximize updates the look if the compositor restores
          // the window; Hyprland keeps a tiled window maximized.
          // Wait for the window manager and Flutter view metrics to reflect
          // the restored window before calculating and setting its frame.
          await Future.delayed(Duration(milliseconds: 300));
          await updateScreen();
        }
      }
      final mediaSize = MediaQueryData.fromView(view).size;
      final frame = await _getAdjustedWindowFrame(mediaSize);
      if (frame == null) {
        return;
      }
      try {
        await wc.setFrame(frame);
      } catch (_) {
        return;
      }
      if (!isLinux) stateGlobal.setMaximized(false);
    }
  }

  updateScreen() async {
    _screen = await _getCurrentScreen();
  }

  Future<window_size.Screen?> _getCurrentScreen() async {
    try {
      return (await window_size.getWindowInfo()).screen;
    } catch (e) {
      debugPrint('Failed to get current window screen: $e');
      return null;
    }
  }

  Future<bool> isWindowCanBeAdjusted([BuildContext? context]) async {
    if (isWeb) {
      return false;
    }
    // Capture the view before awaiting because the menu context may be disposed.
    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (context == null && views.isEmpty) {
      return false;
    }
    final view = context != null ? View.of(context) : views.first;
    final mediaSize = MediaQueryData.fromView(view).size;
    final viewStyle =
        await bind.sessionGetViewStyle(sessionId: ffi.sessionId) ?? '';
    if (viewStyle != kRemoteViewStyleOriginal) {
      return false;
    }
    final remoteCount = RemoteCountState.find().value;
    if (remoteCount != 1) {
      return false;
    }
    await updateScreen();
    if (_screen == null) {
      return false;
    }
    return await _getAdjustedWindowFrame(mediaSize, forMenu: true) != null;
  }
}

/// Sections of the session-settings panel. The A3 control center opens only
/// the section(s) a tile is responsible for, so every tile leads to a short,
/// focused panel instead of one giant list.
class _DisplaySection {
  static const view = 'view';
  static const codec = 'codec';
  static const cursor = 'cursor';
  static const displayToggles = 'display_toggles';
  static const audio = 'audio';
  static const clipboard = 'clipboard';
  static const session = 'session';
  static const privacy = 'privacy';
  static const multiDisplay = 'multi_display';

  static const all = <String>{
    view,
    codec,
    cursor,
    displayToggles,
    multiDisplay,
    audio,
    clipboard,
    session,
    privacy,
  };
}

class _DisplayMenu extends StatefulWidget {
  final String id;
  final FFI ffi;
  final Function(bool) setFullscreen;
  final Set<String> sections;

  const _DisplayMenu({
    required this.id,
    required this.ffi,
    required this.setFullscreen,
    this.sections = _DisplaySection.all,
  });

  @override
  State<_DisplayMenu> createState() => _DisplayMenuState();
}

/// Rows of the session-settings panels inside the Control Center: view/scroll
/// mode, codec, cursor, audio, clipboard, lock, multi-monitor and privacy.
/// Which rows are shown is controlled by [sections].
class _DisplayMenuState extends State<_DisplayMenu> {
  final RxInt _customPercent = 100.obs;
  Future<List<TToggleMenu>>? _togglesFuture;
  Future<List<Rect>>? _localScreenRectsFuture;
  late final ScreenAdjustor _screenAdjustor = ScreenAdjustor(
    id: widget.id,
    ffi: widget.ffi,
    cbExitFullscreen: () => widget.setFullscreen(false),
  );

  PeerInfo get pi => widget.ffi.ffiModel.pi;
  FfiModel get ffiModel => widget.ffi.ffiModel;
  FFI get ffi => widget.ffi;
  String get id => widget.id;

  @override
  void initState() {
    super.initState();
    // Initialize custom percent from stored option once
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final v = await getSessionCustomScalePercent(widget.ffi.sessionId);
        if (_customPercent.value != v) {
          _customPercent.value = v;
        }
      } catch (_) {}
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final has = widget.sections.contains;
    final sections = <Widget>[];
    if (has(_DisplaySection.view)) {
      sections.add(Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _screenAdjustor.adjustWindow(context),
          viewStyle(customPercent: _customPercent),
          scrollStyle(colorScheme),
        ],
      ));
    }
    if (has(_DisplaySection.codec)) {
      sections.add(codec());
    }
    if (has(_DisplaySection.cursor) && ffi.connType == ConnType.defaultConn) {
      sections.add(cursorToggles());
    }
    if (has(_DisplaySection.displayToggles)) {
      sections.add(_toggleSection((e) =>
          e.actionId == kShortcutActionToggleQualityMonitor ||
          e.actionId == kShortcutActionToggleTrueColor));
    }
    if (has(_DisplaySection.multiDisplay) &&
        ffi.connType == ConnType.defaultConn) {
      sections.add(_multiDisplaySection());
    }
    if (has(_DisplaySection.audio)) {
      sections.add(
          _toggleSection((e) => e.actionId == kShortcutActionToggleMute));
    }
    if (has(_DisplaySection.clipboard)) {
      sections.add(_toggleSection((e) =>
          e.actionId == kShortcutActionToggleEnableFileCopyPaste ||
          e.actionId == kShortcutActionToggleDisableClipboard));
    }
    if (has(_DisplaySection.session)) {
      sections.add(_toggleSection(
          (e) => e.actionId == kShortcutActionToggleLockAfterSessionEnd));
    }
    final menuChildren = <Widget>[];
    for (final section in sections) {
      if (menuChildren.isNotEmpty) menuChildren.add(Divider());
      menuChildren.add(section);
    }
    // privacy mode
    final privacyModeState = PrivacyModeState.find(id);
    if (has(_DisplaySection.privacy) &&
        ffi.connType == ConnType.defaultConn &&
        (pi.features.privacyMode || privacyModeState.isNotEmpty) &&
        (ffiModel.keyboard || privacyModeState.isNotEmpty)) {
      final privacyModeList =
          toolbarPrivacyMode(privacyModeState, context, id, ffi);
      if (privacyModeList.length == 1) {
        menuChildren.add(CkbMenuButton(
            value: privacyModeList[0].value,
            onChanged: privacyModeList[0].onChanged,
            child: privacyModeList[0].child,
            ffi: ffi));
      } else if (privacyModeList.length > 1) {
        menuChildren.addAll([
          Divider(),
          _SubmenuButton(
              ffi: widget.ffi,
              child: Text(translate('Privacy mode')),
              menuChildren: privacyModeList
                  .map((e) => CkbMenuButton(
                      value: e.value,
                      onChanged: e.onChanged,
                      child: e.child,
                      ffi: ffi))
                  .toList()),
        ]);
      }
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: menuChildren,
    );
  }

  /// Toggles of [toolbarDisplayToggle] matching [test]. The full helper is
  /// still called once so shortcut registration stays complete, then only the
  /// relevant rows are shown for this section.
  Widget _toggleSection(bool Function(TToggleMenu) test) {
    return futureBuilder(
        future: _togglesFuture ??= toolbarDisplayToggle(context, id, ffi),
        hasData: (data) {
          final v = (data as List<TToggleMenu>).where(test).toList();
          if (v.isEmpty) return Offstage();
          return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: v
                  .map((e) => CkbMenuButton(
                      value: e.value,
                      onChanged: e.onChanged,
                      child: e.child,
                      ffi: ffi))
                  .toList());
        });
  }

  viewStyle({required RxInt customPercent}) {
    return futureBuilder(
        future: toolbarViewStyle(context, widget.id, widget.ffi),
        hasData: (data) {
          final v = data as List<TRadioMenu<String>>;
          final bool isCustomSelected = v.isNotEmpty
              ? v.first.groupValue == kRemoteViewStyleCustom
              : false;
          return Column(children: [
            ...v.map((e) {
              final isCustom = e.value == kRemoteViewStyleCustom;
              final child =
                  isCustom ? Text(translate('Scale custom')) : e.child;
              // Whether the current selection is already custom
              final bool isGroupCustomSelected =
                  e.groupValue == kRemoteViewStyleCustom;
              // Keep menu open when switching INTO custom so the slider is visible immediately
              final bool keepOpenForThisItem =
                  isCustom && !isGroupCustomSelected;
              return RdoMenuButton<String>(
                  value: e.value,
                  groupValue: e.groupValue,
                  onChanged: (value) {
                    // Perform the original change
                    e.onChanged?.call(value);
                    // Only force a rebuild when we keep the menu open to reveal the slider
                    if (keepOpenForThisItem) {
                      setState(() {});
                    }
                  },
                  child: child,
                  ffi: ffi,
                  // When entering custom, keep submenu open to show the slider controls
                  closeOnActivate: !keepOpenForThisItem);
            }).toList(),
            // Only show a divider when custom is NOT selected
            if (!isCustomSelected) Divider(),
            _customControlsIfCustomSelected(
                onChanged: (v) => customPercent.value = v),
          ]);
        });
  }

  Widget _customControlsIfCustomSelected({ValueChanged<int>? onChanged}) {
    return futureBuilder(future: () async {
      final current = await bind.sessionGetViewStyle(sessionId: ffi.sessionId);
      return current == kRemoteViewStyleCustom;
    }(), hasData: (data) {
      final isCustom = data as bool;
      return AnimatedSwitcher(
        duration: Duration(milliseconds: 220),
        switchInCurve: Curves.easeOut,
        switchOutCurve: Curves.easeIn,
        child: isCustom
            ? _CustomScaleMenuControls(ffi: ffi, onChanged: onChanged)
            : SizedBox.shrink(),
      );
    });
  }

  scrollStyle(ColorScheme colorScheme) {
    return futureBuilder(future: () async {
      final viewStyle =
          await bind.sessionGetViewStyle(sessionId: ffi.sessionId) ?? '';
      final visible = viewStyle == kRemoteViewStyleOriginal ||
          viewStyle == kRemoteViewStyleCustom;
      final scrollStyle =
          await bind.sessionGetScrollStyle(sessionId: ffi.sessionId) ?? '';
      final edgeScrollEdgeThickness = await bind
          .sessionGetEdgeScrollEdgeThickness(sessionId: ffi.sessionId);
      return {
        'visible': visible,
        'scrollStyle': scrollStyle,
        'edgeScrollEdgeThickness': edgeScrollEdgeThickness,
      };
    }(), hasData: (data) {
      final visible = data['visible'] as bool;
      if (!visible) return Offstage();
      final groupValue = data['scrollStyle'] as String;
      final edgeScrollEdgeThickness = data['edgeScrollEdgeThickness'] as int;

      onChangeScrollStyle(String? value) async {
        if (value == null) return;
        await bind.sessionSetScrollStyle(
            sessionId: ffi.sessionId, value: value);
        widget.ffi.canvasModel.updateScrollStyle();
        setState(() {});
      }

      onChangeEdgeScrollEdgeThickness(double? value) async {
        if (value == null) return;
        final newThickness = value.round();
        await bind.sessionSetEdgeScrollEdgeThickness(
            sessionId: ffi.sessionId, value: newThickness);
        widget.ffi.canvasModel.updateEdgeScrollEdgeThickness(newThickness);
        setState(() {});
      }

      return Obx(() => Column(children: [
            RdoMenuButton<String>(
              child: Text(translate('ScrollAuto')),
              value: kRemoteScrollStyleAuto,
              groupValue: groupValue,
              onChanged: widget.ffi.canvasModel.imageOverflow.value
                  ? (value) => onChangeScrollStyle(value)
                  : null,
              closeOnActivate: groupValue != kRemoteScrollStyleEdge,
              ffi: widget.ffi,
            ),
            RdoMenuButton<String>(
              child: Text(translate('Scrollbar')),
              value: kRemoteScrollStyleBar,
              groupValue: groupValue,
              onChanged: widget.ffi.canvasModel.imageOverflow.value
                  ? (value) => onChangeScrollStyle(value)
                  : null,
              closeOnActivate: groupValue != kRemoteScrollStyleEdge,
              ffi: widget.ffi,
            ),
            if (!isWeb) ...[
              RdoMenuButton<String>(
                child: Text(translate('ScrollEdge')),
                value: kRemoteScrollStyleEdge,
                groupValue: groupValue,
                closeOnActivate: false,
                onChanged: widget.ffi.canvasModel.imageOverflow.value
                    ? (value) => onChangeScrollStyle(value)
                    : null,
                ffi: widget.ffi,
              ),
              Offstage(
                  offstage: groupValue != kRemoteScrollStyleEdge,
                  child: EdgeThicknessControl(
                    value: edgeScrollEdgeThickness.toDouble(),
                    onChanged: onChangeEdgeScrollEdgeThickness,
                    colorScheme: colorScheme,
                  )),
            ],
            Divider(),
          ]));
    });
  }

  codec() {
    return futureBuilder(
        future: toolbarCodec(context, id, ffi),
        hasData: (data) {
          final v = data as List<TRadioMenu<String>>;
          if (v.isEmpty) return Offstage();

          return _SubmenuButton(
              ffi: widget.ffi,
              child: Text(translate('Codec')),
              menuChildren: v
                  .map((e) => RdoMenuButton(
                      value: e.value,
                      groupValue: e.groupValue,
                      onChanged: e.onChanged,
                      child: e.child,
                      ffi: ffi))
                  .toList());
        });
  }

  cursorToggles() {
    return futureBuilder(
        future: toolbarCursor(context, id, ffi),
        hasData: (data) {
          // The multi-display follow options live in the "Multi-display"
          // section (显示选项) instead of being repeated here.
          final v = (data as List<TToggleMenu>)
              .where((e) =>
                  e.actionId != kShortcutActionToggleFollowRemoteCursor &&
                  e.actionId != kShortcutActionToggleFollowRemoteWindow)
              .toList();
          if (v.isEmpty) return Offstage();
          return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: v
                  .map((e) => CkbMenuButton(
                      value: e.value,
                      onChanged: e.onChanged,
                      child: e.child,
                      ffi: ffi))
                  .toList());
        });
  }

  /// Multi-display options gathered in one place, matching the old "More
  /// display settings" behaviour but keeping unavailable rows visible,
  /// disabled, with the reason spelled out instead of silently hiding them.
  Widget _multiDisplaySection() {
    final theme = Theme.of(context);
    final sessionId = ffi.sessionId;
    final caption = Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 2),
      child: Text(
        translate('Multi-display'),
        style: theme.textTheme.bodySmall?.copyWith(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: theme.hintColor,
        ),
      ),
    );

    String? followReason() {
      if (pi.platform == kPeerPlatformAndroid || pi.isWayland) {
        return translate('Not supported by the controlled PC');
      }
      if (versionCmp(pi.version, '1.2.4') < 0) {
        return translate('Requires controlled PC version 1.2.4 or later');
      }
      if (pi.displays.length <= 1) {
        return translate('The controlled PC has only one display');
      }
      if (pi.currentDisplay == kAllDisplayValue) {
        return translate('Switch to a single display first');
      }
      if (bind.sessionIsMultiUiSession(sessionId: sessionId)) {
        return translate('Not available in multi-window sessions');
      }
      return null;
    }

    Widget optionRow({
      required String title,
      required bool value,
      required ValueChanged<bool?>? onChanged,
      String? reason,
    }) {
      final titleText = Text(
        translate(title),
        style: onChanged == null ? TextStyle(color: theme.disabledColor) : null,
      );
      final child = reason == null
          ? titleText
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                titleText,
                const SizedBox(height: 2),
                Text(
                  reason,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11,
                    color: theme.hintColor,
                  ),
                ),
              ],
            );
      return CkbMenuButton(
        value: value,
        onChanged: onChanged,
        child: child,
        ffi: ffi,
      );
    }

    final followBlocked = followReason();
    final followCursorValue = bind.sessionGetToggleOptionSync(
        sessionId: sessionId, arg: 'follow-remote-cursor');
    final followWindowValue = bind.sessionGetToggleOptionSync(
        sessionId: sessionId, arg: 'follow-remote-window');
    final rows = <Widget>[
      optionRow(
        title: 'Follow remote cursor',
        value: followCursorValue,
        reason: followBlocked,
        onChanged: followBlocked != null
            ? null
            : (value) async {
                if (value == null) return;
                await bind.sessionToggleOption(
                    sessionId: sessionId, value: 'follow-remote-cursor');
                final newValue = bind.sessionGetToggleOptionSync(
                    sessionId: sessionId, arg: 'follow-remote-cursor');
                ShowRemoteCursorLockState.find(id).value = newValue;
                final showCursorState = ShowRemoteCursorState.find(id);
                final showCursorEnabled = bind.sessionGetToggleOptionSync(
                    sessionId: sessionId, arg: 'show-remote-cursor');
                if (!showCursorEnabled) {
                  await bind.sessionToggleOption(
                      sessionId: sessionId, value: 'show-remote-cursor');
                  showCursorState.value = bind.sessionGetToggleOptionSync(
                      sessionId: sessionId, arg: 'show-remote-cursor');
                }
              },
      ),
      optionRow(
        title: 'Follow remote window focus',
        value: followWindowValue,
        reason: followBlocked,
        onChanged: followBlocked != null
            ? null
            : (value) async {
                if (value == null) return;
                await bind.sessionToggleOption(
                    sessionId: sessionId, value: 'follow-remote-window');
              },
      ),
      futureBuilder(
          future: _localScreenRectsFuture ??= getScreenRectList(),
          hasData: (data) {
            final localScreens = (data as List<Rect>).length;
            final String? reason = !pi.isSupportMultiDisplay
                ? translate('Not supported by the controlled PC')
                : (localScreens <= 1
                    ? translate('The controlling PC has only one display')
                    : null);
            final value = bind.sessionGetUseAllMyDisplaysForTheRemoteSession(
                    sessionId: sessionId) ==
                'Y';
            return optionRow(
              title: 'Use all my displays for the remote session',
              value: value,
              reason: reason,
              onChanged: reason != null
                  ? null
                  : (v) {
                      if (v == null) return;
                      bind.sessionSetUseAllMyDisplaysForTheRemoteSession(
                          sessionId: sessionId, value: v ? 'Y' : 'N');
                    },
            );
          }),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [caption, ...rows],
    );
  }
}

class _CustomScaleMenuControls extends StatefulWidget {
  final FFI ffi;
  final ValueChanged<int>? onChanged;
  const _CustomScaleMenuControls({Key? key, required this.ffi, this.onChanged})
      : super(key: key);

  @override
  State<_CustomScaleMenuControls> createState() =>
      _CustomScaleMenuControlsState();
}

class _CustomScaleMenuControlsState
    extends CustomScaleControls<_CustomScaleMenuControls> {
  @override
  FFI get ffi => widget.ffi;

  @override
  ValueChanged<int>? get onScaleChanged => widget.onChanged;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    const smallBtnConstraints = BoxConstraints(minWidth: 28, minHeight: 28);

    final sliderControl = Semantics(
      label: translate('Custom scale slider'),
      value: '$scaleValue%',
      child: SliderTheme(
        data: SliderTheme.of(context).copyWith(
          activeTrackColor: colorScheme.primary,
          thumbColor: colorScheme.primary,
          overlayColor: colorScheme.primary.withOpacity(0.1),
          showValueIndicator: ShowValueIndicator.never,
          thumbShape: _RectValueThumbShape(
            min: CustomScaleControls.minPercent.toDouble(),
            max: CustomScaleControls.maxPercent.toDouble(),
            width: 52,
            height: 24,
            radius: 4,
            displayValueForNormalized: (t) => mapPosToPercent(t),
          ),
        ),
        child: Slider(
          value: scalePos,
          min: 0.0,
          max: 1.0,
          // Use a wide range of divisions (calculated as (CustomScaleControls.maxPercent - CustomScaleControls.minPercent)) to provide ~1% precision increments.
          // This allows users to set precise scale values. Lower values would require more fine-tuning via the +/- buttons, which is undesirable for big ranges.
          divisions:
              (CustomScaleControls.maxPercent - CustomScaleControls.minPercent)
                  .round(),
          onChanged: onSliderChanged,
        ),
      ),
    );

    return Column(children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12.0),
        child: Row(children: [
          Tooltip(
            message: translate('Decrease'),
            child: IconButton(
              iconSize: 16,
              padding: EdgeInsets.all(1),
              constraints: smallBtnConstraints,
              icon: const Icon(Icons.remove),
              onPressed: () => nudgeScale(-1),
            ),
          ),
          Expanded(child: sliderControl),
          Tooltip(
            message: translate('Increase'),
            child: IconButton(
              iconSize: 16,
              padding: EdgeInsets.all(1),
              constraints: smallBtnConstraints,
              icon: const Icon(Icons.add),
              onPressed: () => nudgeScale(1),
            ),
          ),
        ]),
      ),
      Divider(),
    ]);
  }
}

// Lightweight rectangular thumb that paints the current percentage.
// Stateless and uses only SliderTheme colors; avoids allocations beyond a TextPainter per frame.
class _RectValueThumbShape extends SliderComponentShape {
  final double min;
  final double max;
  final double width;
  final double height;
  final double radius;
  final String unit;
  // Optional mapper to compute display value from normalized position [0,1]
  // If null, falls back to linear interpolation between min and max.
  final int Function(double normalized)? displayValueForNormalized;

  const _RectValueThumbShape({
    required this.min,
    required this.max,
    required this.width,
    required this.height,
    required this.radius,
    this.displayValueForNormalized,
    this.unit = '%',
  });

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) {
    return Size(width, height);
  }

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final Canvas canvas = context.canvas;

    // Resolve color based on enabled/disabled animation, with safe fallbacks.
    final ColorTween colorTween = ColorTween(
      begin: sliderTheme.disabledThumbColor,
      end: sliderTheme.thumbColor,
    );
    final Color? evaluatedColor = colorTween.evaluate(enableAnimation);
    final Color? thumbColor = sliderTheme.thumbColor;
    final Color fillColor = evaluatedColor ?? thumbColor ?? Colors.blueAccent;

    final RRect rrect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: width, height: height),
      Radius.circular(radius),
    );
    final Paint paint = Paint()..color = fillColor;
    canvas.drawRRect(rrect, paint);

    // Compute displayed value from normalized slider value.
    final int displayValue = displayValueForNormalized != null
        ? displayValueForNormalized!(value)
        : (min + value * (max - min)).round();
    final TextSpan span = TextSpan(
      text: '$displayValue$unit',
      style: const TextStyle(
        color: Colors.white,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    );
    final TextPainter tp = TextPainter(
      text: span,
      textAlign: TextAlign.center,
      textDirection: textDirection,
    );
    tp.layout(maxWidth: width - 4);
    tp.paint(
        canvas, Offset(center.dx - tp.width / 2, center.dy - tp.height / 2));
  }
}

class _ResolutionsMenu extends StatefulWidget {
  final String id;
  final FFI ffi;
  final ScreenAdjustor screenAdjustor;

  /// When true the adaptive rows are returned directly (for the Control Center
  /// submenu) instead of wrapping them in another "Window & adaptive" button.
  final bool embedded;

  _ResolutionsMenu({
    Key? key,
    required this.id,
    required this.ffi,
    required this.screenAdjustor,
    this.embedded = false,
  }) : super(key: key);

  @override
  State<_ResolutionsMenu> createState() => _ResolutionsMenuState();
}

const double _kCustomResolutionEditingWidth = 42;
const _kCustomResolutionValue = 'custom';
const _kFollowLocalValue = ResolutionFitMode.followLocal;
const _kFollowScreenValue = ResolutionFitMode.followScreen;
const _kKeepRemoteValue = ResolutionFitMode.keepRemote;

class _ResolutionsMenuState extends State<_ResolutionsMenu> {
  String _groupValue = '';

  late final TextEditingController _customWidth =
      TextEditingController(text: rect?.width.toInt().toString() ?? '');
  late final TextEditingController _customHeight =
      TextEditingController(text: rect?.height.toInt().toString() ?? '');

  FFI get ffi => widget.ffi;
  PeerInfo get pi => widget.ffi.ffiModel.pi;
  FfiModel get ffiModel => widget.ffi.ffiModel;
  Rect? get rect => scaledRect();
  List<Resolution> get resolutions => pi.resolutions;
  bool get isWayland => bind.mainCurrentIsWayland();

  Rect? scaledRect() {
    final scale = pi.scaleOfDisplay(pi.currentDisplay);
    final rect = ffiModel.rect;
    if (rect == null) {
      return null;
    }
    return Rect.fromLTWH(
      rect.left,
      rect.top,
      rect.width / scale,
      rect.height / scale,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isVirtualDisplay = ffiModel.isVirtualDisplayResolution;
    final visible = ffiModel.keyboard &&
        pi.currentDisplay != kAllDisplayValue &&
        (isVirtualDisplay || resolutions.isNotEmpty);
    if (!visible) return Offstage();
    _setGroupValue();
    final followScreen = _groupValue == _kFollowScreenValue;
    final canRestore = widget.ffi.pendingRemoteResolutionRestore() != null;
    final items = <Widget>[
        _fitStatusTile(context),
        Divider(),
        // Adaptive modes, each with a plain-language description of what it
        // does to the controlled PC.
        ...kAdaptiveModeOptions.map((o) => RdoMenuButton<String>(
              value: o.value,
              groupValue: _groupValue,
              onChanged: _onModeChanged,
              closeOnActivate: false,
              ffi: widget.ffi,
              child: _menuTile(context, o.title, description: o.description),
            )),
        if (canRestore) ...[
          Divider(),
          MenuButton(
            ffi: widget.ffi,
            onPressed: () => widget.ffi.restoreRemoteResolution(),
            child: _menuTile(
              context,
              'Restore original resolution',
              description:
                  'Put the controlled PC back to its original display resolution now',
            ),
          ),
        ],
        if (followScreen) ...[
          Divider(),
          MenuButton(
            ffi: widget.ffi,
            onPressed: () => ResolutionAutoFit.find(widget.id)
                ?.applyAutoFit(force: true),
            child: _menuTile(
              context,
              'Fit now',
              description: 'Apply the screen match right now',
            ),
          ),
          _fitTriggerMenu(context),
        ],
        if (isVirtualDisplay || resolutions.length > 1) Divider(),
        if (isVirtualDisplay) _customResolutionMenuButton(context, true),
        ..._supportedResolutionMenuButtons(),
    ];
    if (widget.embedded) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: items,
      );
    }
    return _SubmenuButton(
      ffi: widget.ffi,
      menuChildren: items,
      child: Text(translate("Window & adaptive")),
    );
  }

  /// Shows the active adaptive mode, what it does to the controlled PC and
  /// the resolution that will be restored on disconnect, so the result is
  /// never a black box.
  Widget _fitStatusTile(BuildContext context) {
    final adaptor = ResolutionAutoFit.find(widget.id);
    final display = pi.tryGetDisplayIfNotAllDisplay();
    final hasOriginal = display != null &&
        display.isOriginalResolutionSet &&
        !display.isVirtualDisplayResolution;
    final origW = hasOriginal ? display.originalWidth : null;
    final origH = hasOriginal ? display.originalHeight : null;
    return ValueListenableBuilder<ResolutionFitState>(
      valueListenable: adaptor?.state ??
          ValueNotifier(const ResolutionFitState(
              mode: ResolutionFitMode.followLocal,
              trigger: ResolutionFitTrigger.realtime)),
      builder: (context, fit, _) {
        final theme = Theme.of(context);
        final applied = fit.appliedLabel;
        final title = translate(adaptiveModeTitle(fit.mode));
        final effect = translate(adaptiveEffectText(fit));
        final changesRemote = fit.mode == ResolutionFitMode.followScreen ||
            fit.mode == ResolutionFitMode.fixed;
        final titleText = applied == null
            ? title
            : fit.mode == ResolutionFitMode.followLocal
                ? '$title · ${translate('Local view')} $applied'
                : '$title · $applied';
        return Container(
          width: 330,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.auto_fix_high,
                  size: 15, color: theme.colorScheme.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titleText,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      effect,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: theme.hintColor, height: 1.25),
                    ),
                    if (changesRemote && origW != null && origH != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        '${translate('Original resolution')}: $origW×$origH',
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: theme.hintColor),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// When an automatic fit mode is active, control how aggressively the peer
  /// resolution tracks local window changes.
  Widget _fitTriggerMenu(BuildContext context) {
    final trigger = resolutionFitTrigger();
    return _SubmenuButton(
      ffi: widget.ffi,
      menuChildren: [
        RdoMenuButton<String>(
          value: ResolutionFitTrigger.realtime,
          groupValue: trigger,
          onChanged: (v) async {
            if (v == null) return;
            await setResolutionFitTrigger(v);
            ResolutionAutoFit.find(widget.id)?.refreshState();
          },
          closeOnActivate: false,
          ffi: widget.ffi,
          child: Text(translate('Fit trigger realtime')),
        ),
        RdoMenuButton<String>(
          value: ResolutionFitTrigger.fullscreen,
          groupValue: trigger,
          onChanged: (v) async {
            if (v == null) return;
            await setResolutionFitTrigger(v);
            ResolutionAutoFit.find(widget.id)?.refreshState();
          },
          closeOnActivate: false,
          ffi: widget.ffi,
          child: Text(translate('Fit trigger fullscreen')),
        ),
        RdoMenuButton<String>(
          value: ResolutionFitTrigger.manual,
          groupValue: trigger,
          onChanged: (v) async {
            if (v == null) return;
            await setResolutionFitTrigger(v);
            ResolutionAutoFit.find(widget.id)?.refreshState();
          },
          closeOnActivate: false,
          ffi: widget.ffi,
          child: Text(translate('Fit trigger manual')),
        ),
      ],
      child: _menuTile(
        context,
        'Fit trigger',
        description: 'When the screen match is applied automatically',
      ),
    );
  }

  _setGroupValue() {
    if (pi.currentDisplay == kAllDisplayValue) {
      return;
    }
    final mode = resolutionFitMode();
    if (mode == ResolutionFitMode.followLocal) {
      _groupValue = _kFollowLocalValue;
      return;
    }
    if (mode == ResolutionFitMode.followScreen) {
      _groupValue = _kFollowScreenValue;
      return;
    }
    if (mode == ResolutionFitMode.keepRemote) {
      _groupValue = _kKeepRemoteValue;
      return;
    }
    final lastGroupValue =
        stateGlobal.getLastResolutionGroupValue(widget.id, pi.currentDisplay);
    if (lastGroupValue == _kCustomResolutionValue) {
      _groupValue = _kCustomResolutionValue;
    } else {
      _groupValue =
          '${(rect?.width ?? 0).toInt()}x${(rect?.height ?? 0).toInt()}';
    }
  }

  Future<void> _onModeChanged(String? value) async {
    if (value == null) return;
    if (value == _kFollowLocalValue) {
      // "Follow local window" only fits the local canvas. It must not resize
      // the controlled display: doing so left the negotiated remote resolution
      // out of step with the canvas and the image drifted on every mouse move.
      await setResolutionFitMode(ResolutionFitMode.followLocal);
      ResolutionAutoFit.find(widget.id)?.refreshState();
      await ResolutionAutoFit.find(widget.id)?.applyAutoFit(force: true);
      if (mounted) {
        setState(() => _groupValue = value);
      }
      return;
    }
    if (value == _kFollowScreenValue) {
      await setResolutionFitMode(ResolutionFitMode.followScreen);
      ResolutionAutoFit.find(widget.id)?.refreshState();
      final adaptor = ResolutionAutoFit.find(widget.id);
      if (adaptor != null) {
        await adaptor.applyAutoFit(force: true);
      } else {
        // Fallback when the session adaptor has not been created yet.
        final temp = ResolutionAutoFit(id: widget.id, ffi: widget.ffi);
        final target = temp.localScreenPixels();
        if (target != null) {
          final r = temp.pickTarget(target);
          if (r != null) {
            await bind.sessionChangeResolution(
              sessionId: ffi.sessionId,
              display: pi.currentDisplay,
              width: r.width,
              height: r.height,
            );
          }
        }
      }
      if (mounted) {
        setState(() => _groupValue = value);
      }
      return;
    }
    if (value == _kKeepRemoteValue) {
      await setResolutionFitMode(ResolutionFitMode.keepRemote);
      ResolutionAutoFit.find(widget.id)?.refreshState();
      final display = pi.tryGetDisplayIfNotAllDisplay();
      if (display != null &&
          resolutions.any((e) =>
              e.width == display.originalWidth &&
              e.height == display.originalHeight)) {
        await _changeResolution(display.originalWidth, display.originalHeight);
      }
      if (mounted) {
        setState(() => _groupValue = _kKeepRemoteValue);
      }
    }
  }

  // This widget has been unmounted, so the State no longer has a context
  _onChanged(String? value) async {
    if (pi.currentDisplay == kAllDisplayValue) {
      return;
    }
    stateGlobal.setLastResolutionGroupValue(
        widget.id, pi.currentDisplay, value);
    if (value == null) return;
    await setResolutionFitMode(ResolutionFitMode.fixed);

    int? w;
    int? h;
    if (value == _kCustomResolutionValue) {
      w = int.tryParse(_customWidth.text);
      h = int.tryParse(_customHeight.text);
    } else {
      final list = value.split('x');
      if (list.length == 2) {
        w = int.tryParse(list[0]);
        h = int.tryParse(list[1]);
      }
    }

    if (w != null && h != null) {
      if (w != rect?.width.toInt() || h != rect?.height.toInt()) {
        await _changeResolution(w, h);
      }
    }
  }

  _changeResolution(int w, int h) async {
    if (pi.currentDisplay == kAllDisplayValue) {
      return;
    }
    await bind.sessionChangeResolution(
      sessionId: ffi.sessionId,
      display: pi.currentDisplay,
      width: w,
      height: h,
    );
    Future.delayed(Duration(seconds: 3), () async {
      final rect = ffiModel.rect;
      if (rect == null) {
        return;
      }
      if (w == rect.width.toInt() && h == rect.height.toInt()) {
        if (!await widget.screenAdjustor.isWindowCanBeAdjusted()) {
          return;
        }
        if (widget.screenAdjustor.isFullscreen) {
          return;
        }
        if ((await widget.screenAdjustor.isWindowMaximized()) == false) {
          // This delayed callback can outlive the menu State, so its context
          // is unsafe.
          widget.screenAdjustor.doAdjustWindow();
        }
      }
    });
  }

  Widget _customResolutionMenuButton(BuildContext context, isVirtualDisplay) {
    return Offstage(
      offstage: !isVirtualDisplay,
      child: RdoMenuButton(
        value: _kCustomResolutionValue,
        groupValue: _groupValue,
        onChanged: (String? value) => _onChanged(value),
        ffi: widget.ffi,
        child: Row(
          children: [
            Text('${translate('resolution_custom_tip')} '),
            SizedBox(
              width: _kCustomResolutionEditingWidth,
              child: _resolutionInput(_customWidth),
            ),
            Text(' x '),
            SizedBox(
              width: _kCustomResolutionEditingWidth,
              child: _resolutionInput(_customHeight),
            ),
          ],
        ),
      ),
    );
  }

  Widget _resolutionInput(TextEditingController controller) {
    return TextField(
      decoration: InputDecoration(
        border: InputBorder.none,
        isDense: true,
        contentPadding: EdgeInsets.fromLTRB(3, 3, 3, 3),
      ),
      keyboardType: TextInputType.number,
      inputFormatters: <TextInputFormatter>[
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(4),
        FilteringTextInputFormatter.allow(RegExp(r'[0-9]')),
      ],
      controller: controller,
    ).workaroundFreezeLinuxMint();
  }

  List<Widget> _supportedResolutionMenuButtons() => resolutions
      .map((e) => RdoMenuButton(
          value: '${e.width}x${e.height}',
          groupValue: _groupValue,
          onChanged: (String? value) => _onChanged(value),
          ffi: widget.ffi,
          child: Text('${e.width}x${e.height}')))
      .toList();
}

class _KeyboardMenu extends StatelessWidget {
  final String id;
  final FFI ffi;
  _KeyboardMenu({
    Key? key,
    required this.id,
    required this.ffi,
  }) : super(key: key);

  PeerInfo get pi => ffi.ffiModel.pi;

  @override
  Widget build(BuildContext context) {
    var ffiModel = Provider.of<FfiModel>(context);
    if (!ffiModel.keyboard) return Offstage();
    toolbarToggles() {
      final toggles = toolbarKeyboardToggles(ffi)
          .map((e) => CkbMenuButton(
              value: e.value,
              onChanged: e.onChanged,
              child: e.child,
              ffi: ffi) as Widget)
          .toList();
      if (toggles.isNotEmpty) {
        toggles.add(Divider());
      }
      return toggles;
    }

    return _IconSubmenuButton(
        tooltip: 'Keyboard Settings',
        svg: "assets/keyboard_mouse.svg",
        ffi: ffi,
        color: _ToolbarTheme.blueColor,
        hoverColor: _ToolbarTheme.hoverBlueColor,
        menuChildrenGetter: (_) => [
              keyboardMode(),
              localKeyboardType(),
              inputSource(),
              lockStateIndicators(),
              Divider(),
              viewMode(),
              if ([kPeerPlatformWindows, kPeerPlatformMacOS, kPeerPlatformLinux]
                  .contains(pi.platform))
                showMyCursor(),
              sendSystemShortcutsToggle(),
              syncLocalLockToggle(),
              Divider(),
              ...toolbarToggles(),
              ...mouseSpeed(),
              ...mobileActions(),
            ]);
  }

  /// Read-only Caps/Num/Scroll indicators mirroring the controlled side's lock
  /// state. Hidden until the peer reports its state.
  lockStateIndicators() {
    final inputModel = ffi.inputModel;
    return Builder(builder: (context) {
      return Obx(() {
        if (!inputModel.hasRemoteLockState) return const Offstage();
        final offColor = Theme.of(context).textTheme.bodySmall?.color ??
            Colors.grey;
        Widget chip(String label, bool on) {
          final color =
              on ? _ToolbarTheme.blueColor : offColor.withOpacity(0.55);
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: on
                  ? _ToolbarTheme.blueColor.withOpacity(0.12)
                  : Colors.transparent,
              border: Border.all(color: color),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: color,
                fontWeight: on ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(26, 4, 12, 8),
          child: Row(children: [
            chip('CAPS', inputModel.remoteCapsLock),
            const SizedBox(width: 6),
            chip('NUM', inputModel.remoteNumLock),
            const SizedBox(width: 6),
            chip('SCROLL', inputModel.remoteScrollLock),
          ]),
        );
      });
    });
  }

  /// Local function shortcuts keep priority; this sends every keystroke,
  /// including the bound system shortcuts, to the remote.
  sendSystemShortcutsToggle() {
    if (!ShortcutModel.isEnabled()) return Offstage();
    return CkbMenuButton(
      value: ShortcutModel.isPassThrough(),
      onChanged: (value) async {
        if (value == null) return;
        await ShortcutModel.setPassThrough(value);
      },
      ffi: ffi,
      child: Text(translate('Send system shortcuts to remote')),
    );
  }

  syncLocalLockToggle() {
    return CkbMenuButton(
      value: KeymapModel.syncLocalLockKeys(),
      onChanged: (value) async {
        if (value == null) return;
        await KeymapModel.setSyncLocalLockKeys(value);
      },
      ffi: ffi,
      child: Text(translate('Also toggle local lock keys')),
    );
  }

  mouseSpeed() {
    final speedWidgets = [];
    final sessionId = ffi.sessionId;
    if (isDesktop) {
      if (ffi.ffiModel.keyboard) {
        final enabled = !ffi.ffiModel.viewOnly;
        final trackpad = MenuButton(
          child: Text(translate('Trackpad speed')).paddingOnly(left: 26.0),
          onPressed: enabled ? () => trackpadSpeedDialog(sessionId, ffi) : null,
          ffi: ffi,
        );
        speedWidgets.add(trackpad);
      }
    }
    return speedWidgets;
  }

  keyboardMode() {
    return futureBuilder(future: () async {
      return await bind.sessionGetKeyboardMode(sessionId: ffi.sessionId) ??
          kKeyLegacyMode;
    }(), hasData: (data) {
      final groupValue = data as String;
      List<InputModeMenu> modes = [
        InputModeMenu(key: kKeyLegacyMode, menu: 'Legacy mode'),
        InputModeMenu(key: kKeyMapMode, menu: 'Map mode'),
        InputModeMenu(key: kKeyTranslateMode, menu: 'Translate mode'),
      ];
      List<RdoMenuButton> list = [];
      final enabled = !ffi.ffiModel.viewOnly;
      onChanged(String? value) async {
        if (value == null) return;
        await bind.sessionSetKeyboardMode(
            sessionId: ffi.sessionId, value: value);
        await ffi.inputModel.updateKeyboardMode();
      }

      // If use flutter to grab keys, we can only use one mode.
      // Map mode and Legacy mode, at least one of them is supported.
      String? modeOnly;
      // Keep both map and legacy mode on web at the moment.
      // TODO: Remove legacy mode after web supports translate mode on web.
      if (isInputSourceFlutter && isDesktop) {
        if (bind.sessionIsKeyboardModeSupported(
            sessionId: ffi.sessionId, mode: kKeyMapMode)) {
          modeOnly = kKeyMapMode;
        } else if (bind.sessionIsKeyboardModeSupported(
            sessionId: ffi.sessionId, mode: kKeyLegacyMode)) {
          modeOnly = kKeyLegacyMode;
        }
      }

      for (InputModeMenu mode in modes) {
        if (modeOnly != null && mode.key != modeOnly) {
          continue;
        } else if (!bind.sessionIsKeyboardModeSupported(
            sessionId: ffi.sessionId, mode: mode.key)) {
          continue;
        }

        if (pi.isWayland && mode.key != kKeyMapMode) {
          continue;
        }

        var text = translate(mode.menu);
        if (mode.key == kKeyTranslateMode) {
          text = '$text beta';
        }
        list.add(RdoMenuButton<String>(
          child: Text(text),
          value: mode.key,
          groupValue: groupValue,
          onChanged: enabled ? onChanged : null,
          ffi: ffi,
        ));
      }
      return Column(children: list);
    });
  }

  localKeyboardType() {
    final localPlatform = getLocalPlatformForKBLayoutType(pi.platform);
    final visible = localPlatform != '';
    if (!visible) return Offstage();
    final enabled = !ffi.ffiModel.viewOnly;
    return Column(
      children: [
        Divider(),
        MenuButton(
          child: Text(
              '${translate('Local keyboard type')}: ${KBLayoutType.value}'),
          trailingIcon: const Icon(Icons.settings),
          ffi: ffi,
          onPressed: enabled
              ? () => showKBLayoutTypeChooser(localPlatform, ffi.dialogManager)
              : null,
        )
      ],
    );
  }

  inputSource() {
    final supportedInputSource = bind.mainSupportedInputSource();
    if (supportedInputSource.isEmpty) return Offstage();
    late final List<dynamic> supportedInputSourceList;
    try {
      supportedInputSourceList = jsonDecode(supportedInputSource);
    } catch (e) {
      debugPrint('Failed to decode $supportedInputSource, $e');
      return;
    }
    if (supportedInputSourceList.length < 2) return Offstage();
    final inputSource = stateGlobal.getInputSource();
    final enabled = !ffi.ffiModel.viewOnly;
    final children = <Widget>[Divider()];
    children.addAll(supportedInputSourceList.map((e) {
      final d = e as List<dynamic>;
      return RdoMenuButton<String>(
        child: Text(translate(d[1] as String)),
        value: d[0] as String,
        groupValue: inputSource,
        onChanged: enabled
            ? (v) async {
                if (v != null) {
                  await stateGlobal.setInputSource(ffi.sessionId, v);
                  // Release native input; see the macOS trade-offs in RemotePage.
                  if (isMacOS) ffi.inputModel.enterOrLeave(false);
                  await ffi.ffiModel.checkDesktopKeyboardMode();
                  await ffi.inputModel.updateKeyboardMode();
                }
              }
            : null,
        ffi: ffi,
      );
    }));
    return Column(children: children);
  }

  viewMode() {
    final ffiModel = ffi.ffiModel;
    final enabled = versionCmp(pi.version, '1.2.0') >= 0 && ffiModel.keyboard;
    return CkbMenuButton(
        value: ffiModel.viewOnly,
        onChanged: enabled
            ? (value) async {
                if (value == null) return;
                await bind.sessionToggleOption(
                    sessionId: ffi.sessionId, value: kOptionToggleViewOnly);
                final viewOnly = await bind.sessionGetToggleOption(
                    sessionId: ffi.sessionId, arg: kOptionToggleViewOnly);
                ffiModel.setViewOnly(id, viewOnly ?? value);
                final showMyCursor = await bind.sessionGetToggleOption(
                    sessionId: ffi.sessionId, arg: kOptionToggleShowMyCursor);
                ffiModel.setShowMyCursor(showMyCursor ?? value);
              }
            : null,
        ffi: ffi,
        child: Text(translate('View Mode')));
  }

  showMyCursor() {
    final ffiModel = ffi.ffiModel;
    return CkbMenuButton(
            value: ffiModel.showMyCursor,
            onChanged: (value) async {
              if (value == null) return;
              await bind.sessionToggleOption(
                  sessionId: ffi.sessionId, value: kOptionToggleShowMyCursor);
              final showMyCursor = await bind.sessionGetToggleOption(
                      sessionId: ffi.sessionId,
                      arg: kOptionToggleShowMyCursor) ??
                  value;
              ffiModel.setShowMyCursor(showMyCursor);

              // Also set view only if showMyCursor is enabled and viewOnly is not enabled.
              if (showMyCursor && !ffiModel.viewOnly) {
                await bind.sessionToggleOption(
                    sessionId: ffi.sessionId, value: kOptionToggleViewOnly);
                final viewOnly = await bind.sessionGetToggleOption(
                    sessionId: ffi.sessionId, arg: kOptionToggleViewOnly);
                ffiModel.setViewOnly(id, viewOnly ?? value);
              }
            },
            ffi: ffi,
            child: Text(translate('Show my cursor')))
        .paddingOnly(left: 26.0);
  }

  mobileActions() {
    if (pi.platform != kPeerPlatformAndroid) return [];
    final enabled = versionCmp(pi.version, '1.2.7') >= 0;
    if (!enabled) return [];
    return [
      Divider(),
      MenuButton(
          child: Text(translate('Back')),
          onPressed: () => ffi.inputModel.onMobileBack(),
          ffi: ffi),
      MenuButton(
          child: Text(translate('Home')),
          onPressed: () => ffi.inputModel.onMobileHome(),
          ffi: ffi),
      MenuButton(
          child: Text(translate('Apps')),
          onPressed: () => ffi.inputModel.onMobileApps(),
          ffi: ffi),
      MenuButton(
          child: Text(translate('Volume up')),
          onPressed: () => ffi.inputModel.onMobileVolumeUp(),
          ffi: ffi),
      MenuButton(
          child: Text(translate('Volume down')),
          onPressed: () => ffi.inputModel.onMobileVolumeDown(),
          ffi: ffi),
      MenuButton(
          child: Text(translate('Power')),
          onPressed: () => ffi.inputModel.onMobilePower(),
          ffi: ffi),
    ];
  }
}

class _ChatMenu extends StatefulWidget {
  final String id;
  final FFI ffi;
  _ChatMenu({
    Key? key,
    required this.id,
    required this.ffi,
  }) : super(key: key);

  @override
  State<_ChatMenu> createState() => _ChatMenuState();
}

class _ChatMenuState extends State<_ChatMenu> {
  // Using in StatelessWidget got `Looking up a deactivated widget's ancestor is unsafe`.
  final chatButtonKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    if (isWeb ||
        bind.mainGetBuildinOption(key: kOptionHideToolbarVoiceCall) == 'Y') {
      return buildTextChatButton();
    } else {
      return _IconSubmenuButton(
          tooltip: 'Chat',
          key: chatButtonKey,
          svg: 'assets/chat.svg',
          ffi: widget.ffi,
          color: _ToolbarTheme.blueColor,
          hoverColor: _ToolbarTheme.hoverBlueColor,
          menuChildrenGetter: (_) => [textChat(), voiceCall()]);
    }
  }

  buildTextChatButton() {
    return _IconMenuButton(
      assetName: 'assets/message_24dp_5F6368.svg',
      tooltip: 'Text chat',
      key: chatButtonKey,
      onPressed: _textChatOnPressed,
      color: _ToolbarTheme.blueColor,
      hoverColor: _ToolbarTheme.hoverBlueColor,
    );
  }

  textChat() {
    return MenuButton(
        child: Text(translate('Text chat')),
        ffi: widget.ffi,
        onPressed: _textChatOnPressed);
  }

  _textChatOnPressed() {
    RenderBox? renderBox =
        chatButtonKey.currentContext?.findRenderObject() as RenderBox?;
    Offset? initPos;
    if (renderBox != null) {
      final pos = renderBox.localToGlobal(Offset.zero);
      initPos = Offset(pos.dx, pos.dy + _ToolbarTheme.dividerHeight);
    }
    widget.ffi.chatModel
        .changeCurrentKey(MessageKey(widget.ffi.id, ChatModel.clientModeID));
    widget.ffi.chatModel.toggleChatOverlay(chatInitPos: initPos);
  }

  voiceCall() {
    return MenuButton(
      child: Text(translate('Voice call')),
      ffi: widget.ffi,
      onPressed: () =>
          bind.sessionRequestVoiceCall(sessionId: widget.ffi.sessionId),
    );
  }
}

class _VoiceCallMenu extends StatelessWidget {
  final String id;
  final FFI ffi;
  _VoiceCallMenu({
    Key? key,
    required this.id,
    required this.ffi,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    menuChildrenGetter(_IconSubmenuButtonState state) {
      final audioInput = AudioInput(
        builder: (devices, currentDevice, setDevice) {
          return Column(
            children: devices
                .map((d) => RdoMenuButton<String>(
                      child: Container(
                        child: Text(
                          d,
                          overflow: TextOverflow.ellipsis,
                        ),
                        constraints: BoxConstraints(maxWidth: 250),
                      ),
                      value: d,
                      groupValue: currentDevice,
                      onChanged: (v) {
                        if (v != null) setDevice(v);
                      },
                      ffi: ffi,
                    ))
                .toList(),
          );
        },
        isCm: false,
        isVoiceCall: true,
      );
      return [
        audioInput,
        Divider(),
        MenuButton(
          child: Text(translate('Stop voice call')),
          onPressed: () => bind.sessionCloseVoiceCall(sessionId: ffi.sessionId),
          ffi: ffi,
        ),
      ];
    }

    return Obx(
      () {
        switch (ffi.chatModel.voiceCallStatus.value) {
          case VoiceCallStatus.waitingForResponse:
            return buildCallWaiting(context);
          case VoiceCallStatus.connected:
            return _IconSubmenuButton(
              tooltip: 'Voice call',
              svg: 'assets/voice_call.svg',
              color: _ToolbarTheme.blueColor,
              hoverColor: _ToolbarTheme.hoverBlueColor,
              menuChildrenGetter: menuChildrenGetter,
              ffi: ffi,
            );
          default:
            return Offstage();
        }
      },
    );
  }

  Widget buildCallWaiting(BuildContext context) {
    return _IconMenuButton(
      assetName: "assets/call_wait.svg",
      tooltip: "Waiting",
      onPressed: () => bind.sessionCloseVoiceCall(sessionId: ffi.sessionId),
      color: _ToolbarTheme.redColor,
      hoverColor: _ToolbarTheme.hoverRedColor,
    );
  }
}

class _RecordMenu extends StatelessWidget {
  const _RecordMenu({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    var ffi = Provider.of<FfiModel>(context);
    var recordingModel = Provider.of<RecordingModel>(context);
    final hideRecordingButton =
        bind.mainGetLocalOption(key: kOptionHideRecordingButton) == 'Y';
    final visible = !hideRecordingButton &&
        (recordingModel.start || ffi.permissions['recording'] != false);
    if (!visible) return Offstage();
    return _IconMenuButton(
      assetName: 'assets/rec.svg',
      tooltip: recordingModel.start
          ? 'Stop session recording'
          : 'Start session recording',
      onPressed: () => recordingModel.toggle(),
      color: recordingModel.start
          ? _ToolbarTheme.redColor
          : _ToolbarTheme.blueColor,
      hoverColor: recordingModel.start
          ? _ToolbarTheme.hoverRedColor
          : _ToolbarTheme.hoverBlueColor,
    );
  }
}

class _CloseMenu extends StatelessWidget {
  final String id;
  final FFI ffi;
  const _CloseMenu({Key? key, required this.id, required this.ffi})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return _IconMenuButton(
      assetName: 'assets/close.svg',
      tooltip: 'Close',
      onPressed: () async {
        if (await showConnEndAuditDialogCloseCanceled(ffi: ffi)) {
          return;
        }
        closeConnection(id: id);
      },
      color: _ToolbarTheme.redColor,
      hoverColor: _ToolbarTheme.hoverRedColor,
    );
  }
}

class _IconMenuButton extends StatefulWidget {
  final String? assetName;
  final Widget? icon;
  final String tooltip;
  final Color color;
  final Color hoverColor;
  final VoidCallback? onPressed;
  final double? hMargin;
  final double? vMargin;
  final bool topLevel;
  final double? width;
  const _IconMenuButton({
    Key? key,
    this.assetName,
    this.icon,
    required this.tooltip,
    required this.color,
    required this.hoverColor,
    required this.onPressed,
    this.hMargin,
    this.vMargin,
    this.topLevel = true,
    this.width,
  }) : super(key: key);

  @override
  State<_IconMenuButton> createState() => _IconMenuButtonState();
}

class _IconMenuButtonState extends State<_IconMenuButton> {
  bool hover = false;

  @override
  Widget build(BuildContext context) {
    assert(widget.assetName != null || widget.icon != null);
    final icon = widget.icon ??
        SvgPicture.asset(
          widget.assetName!,
          colorFilter: ColorFilter.mode(Colors.white, BlendMode.srcIn),
          width: _ToolbarTheme.buttonSize,
          height: _ToolbarTheme.buttonSize,
        );
    var button = SizedBox(
      width: widget.width ?? _ToolbarTheme.buttonSize,
      height: _ToolbarTheme.buttonSize,
      child: MenuItemButton(
          style: ButtonStyle(
              backgroundColor: MaterialStatePropertyAll(Colors.transparent),
              padding: MaterialStatePropertyAll(EdgeInsets.zero),
              overlayColor: MaterialStatePropertyAll(Colors.transparent)),
          onHover: (value) => setState(() {
                hover = value;
              }),
          onPressed: widget.onPressed,
          child: Tooltip(
            message: translate(widget.tooltip),
            child: Material(
                type: MaterialType.transparency,
                child: Ink(
                    decoration: BoxDecoration(
                      borderRadius:
                          BorderRadius.circular(_ToolbarTheme.iconRadius),
                      color: hover ? widget.hoverColor : widget.color,
                    ),
                    child: icon)),
          )),
    ).marginSymmetric(
        horizontal: widget.hMargin ?? _ToolbarTheme.buttonHMargin,
        vertical: widget.vMargin ?? _ToolbarTheme.buttonVMargin);
    button = Tooltip(
      message: translate(widget.tooltip),
      child: button,
    );
    if (widget.topLevel) {
      return MenuBar(children: [button]);
    } else {
      return button;
    }
  }
}

class _IconSubmenuButton extends StatefulWidget {
  final String tooltip;
  final String? svg;
  final Widget? icon;
  final Color color;
  final Color hoverColor;
  final List<Widget> Function(_IconSubmenuButtonState state) menuChildrenGetter;
  final MenuStyle? menuStyle;
  final FFI? ffi;
  final double? width;

  _IconSubmenuButton({
    Key? key,
    this.svg,
    this.icon,
    required this.tooltip,
    required this.color,
    required this.hoverColor,
    required this.menuChildrenGetter,
    this.ffi,
    this.menuStyle,
    this.width,
  }) : super(key: key);

  @override
  State<_IconSubmenuButton> createState() => _IconSubmenuButtonState();
}

class _IconSubmenuButtonState extends State<_IconSubmenuButton> {
  bool hover = false;

  @override // discard @protected
  void setState(VoidCallback fn) {
    super.setState(fn);
  }

  @override
  Widget build(BuildContext context) {
    assert(widget.svg != null || widget.icon != null);
    final icon = widget.icon ??
        SvgPicture.asset(
          widget.svg!,
          colorFilter: ColorFilter.mode(Colors.white, BlendMode.srcIn),
          width: _ToolbarTheme.buttonSize,
          height: _ToolbarTheme.buttonSize,
        );
    final button = SizedBox(
        width: widget.width ?? _ToolbarTheme.buttonSize,
        height: _ToolbarTheme.buttonSize,
        child: SubmenuButton(
            menuStyle:
                widget.menuStyle ?? _ToolbarTheme.defaultMenuStyle(context),
            style: _ToolbarTheme.defaultMenuButtonStyle,
            onHover: (value) => setState(() {
                  hover = value;
                }),
            child: Tooltip(
                message: translate(widget.tooltip),
                child: Material(
                    type: MaterialType.transparency,
                    child: Ink(
                        decoration: BoxDecoration(
                          borderRadius:
                              BorderRadius.circular(_ToolbarTheme.iconRadius),
                          color: hover ? widget.hoverColor : widget.color,
                        ),
                        child: icon))),
            menuChildren: widget
                .menuChildrenGetter(this)
                .map((e) => _buildPointerTrackWidget(e, widget.ffi))
                .toList()));
    return MenuBar(children: [
      button.marginSymmetric(
          horizontal: _ToolbarTheme.buttonHMargin,
          vertical: _ToolbarTheme.buttonVMargin)
    ]);
  }
}

class _SubmenuButton extends StatelessWidget {
  final List<Widget> menuChildren;
  final Widget? child;
  final FFI ffi;
  const _SubmenuButton({
    Key? key,
    required this.menuChildren,
    required this.child,
    required this.ffi,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return SubmenuButton(
      key: key,
      child: child,
      menuChildren:
          menuChildren.map((e) => _buildPointerTrackWidget(e, ffi)).toList(),
      menuStyle: _ToolbarTheme.defaultMenuStyle(context),
    );
  }
}

class MenuButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final Widget? trailingIcon;
  final Widget? child;
  final FFI? ffi;
  MenuButton(
      {Key? key,
      this.onPressed,
      this.trailingIcon,
      required this.child,
      this.ffi})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MenuItemButton(
        key: key,
        onPressed: onPressed != null
            ? () {
                if (ffi != null) {
                  _menuDismissCallback(ffi!);
                }
                onPressed?.call();
              }
            : null,
        trailingIcon: trailingIcon,
        child: child);
  }
}

class CkbMenuButton extends StatelessWidget {
  final bool? value;
  final ValueChanged<bool?>? onChanged;
  final Widget? child;
  final FFI? ffi;
  const CkbMenuButton(
      {Key? key,
      required this.value,
      required this.onChanged,
      required this.child,
      this.ffi})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return CheckboxMenuButton(
      key: key,
      value: value,
      child: child,
      onChanged: onChanged != null
          ? (bool? value) {
              if (ffi != null) {
                _menuDismissCallback(ffi!);
              }
              onChanged?.call(value);
            }
          : null,
    );
  }
}

class RdoMenuButton<T> extends StatelessWidget {
  final T value;
  final T? groupValue;
  final ValueChanged<T?>? onChanged;
  final Widget? child;
  final FFI? ffi;
  // When true, submenu will be dismissed on activate; when false, it stays open.
  final bool closeOnActivate;
  const RdoMenuButton({
    Key? key,
    required this.value,
    required this.groupValue,
    required this.child,
    this.ffi,
    this.onChanged,
    this.closeOnActivate = true,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return RadioMenuButton(
      value: value,
      groupValue: groupValue,
      child: child,
      closeOnActivate: closeOnActivate,
      onChanged: onChanged != null
          ? (T? value) {
              if (ffi != null && closeOnActivate) {
                _menuDismissCallback(ffi!);
              }
              onChanged?.call(value);
            }
          : null,
    );
  }
}

class _DraggableShowHide extends StatefulWidget {
  final String id;
  final FFI ffi;
  final SessionID sessionId;
  final RxDouble fraction;
  final Rx<_ToolbarEdge> edge;
  final Rxn<_ToolbarEdge> previewEdge;
  final Rxn<double> previewFraction;
  final Rxn<Size> toolbarSize;
  final VoidCallback markDragEpoch;
  final VoidCallback syncDockingOptionsAfterDragIfNeeded;
  final bool isHorizontal;
  // Whether multi-edge docking is enabled for this session (toggled in
  // Settings -> Other). When false, the drag handle slides the toolbar
  // horizontally on the top edge and never switches edges.
  final bool multiEdgeEnabled;
  final RxBool dragging;
  final ToolbarState toolbarState;
  final BorderRadius borderRadius;

  final Function(bool) setFullscreen;
  final Function() setMinimize;

  const _DraggableShowHide({
    Key? key,
    required this.id,
    required this.ffi,
    required this.sessionId,
    required this.fraction,
    required this.edge,
    required this.previewEdge,
    required this.previewFraction,
    required this.toolbarSize,
    required this.markDragEpoch,
    required this.syncDockingOptionsAfterDragIfNeeded,
    required this.isHorizontal,
    required this.multiEdgeEnabled,
    required this.dragging,
    required this.toolbarState,
    required this.setFullscreen,
    required this.setMinimize,
    required this.borderRadius,
  }) : super(key: key);

  @override
  State<_DraggableShowHide> createState() => _DraggableShowHideState();
}

class _DraggableShowHideState extends State<_DraggableShowHide> {
  double left = 0.0;
  double right = 1.0;
  Offset? _lastPointerDown;
  Offset? _dragGrabOffset;
  double? _dragLongAxisGrabOffset;
  Size? _dragToolbarSize;

  RxBool get collapse => widget.toolbarState.collapse;

  @override
  initState() {
    super.initState();

    final confLeft = double.tryParse(
        bind.mainGetLocalOption(key: kOptionRemoteMenubarDragLeft));
    if (confLeft == null) {
      bind.mainSetLocalOption(
          key: kOptionRemoteMenubarDragLeft, value: left.toString());
    } else {
      left = confLeft;
    }
    final confRight = double.tryParse(
        bind.mainGetLocalOption(key: kOptionRemoteMenubarDragRight));
    if (confRight == null) {
      bind.mainSetLocalOption(
          key: kOptionRemoteMenubarDragRight, value: right.toString());
    } else {
      right = confRight;
    }
  }

  // Bias applied to the currently-previewed edge so a drag hovering between
  // two edges doesn't flicker. Only relevant when multi-edge is enabled.
  static const double _switchHysteresisPx = 50.0;

  _ToolbarEdge _nearestToolbarEdge(Offset cursor, Size mediaSize) {
    if (!widget.multiEdgeEnabled) return widget.edge.value;

    double rawDist(_ToolbarEdge e) {
      switch (e) {
        case _ToolbarEdge.top:
          return cursor.dy;
        case _ToolbarEdge.bottom:
          return mediaSize.height - cursor.dy;
        case _ToolbarEdge.left:
          return cursor.dx;
        case _ToolbarEdge.right:
          return mediaSize.width - cursor.dx;
      }
    }

    final previewed = widget.previewEdge.value;
    var winner = widget.edge.value;
    var best = double.infinity;
    for (final e in _ToolbarEdge.values) {
      final biased =
          e == previewed ? rawDist(e) - _switchHysteresisPx : rawDist(e);
      if (biased < best) {
        best = biased;
        winner = e;
      }
    }
    return winner;
  }

  void _ensureDragGrabOffset(Offset cursor) {
    if (_dragGrabOffset != null) return;
    final mediaSize = MediaQueryData.fromView(View.of(context)).size;
    final toolbarSize =
        _toolbarSizeForEdge(widget.edge.value, widget.toolbarSize.value);
    _dragToolbarSize = toolbarSize;
    final toolbarOffset = _toolbarOffsetForEdge(
      edge: widget.edge.value,
      fraction: widget.fraction.value,
      parentSize: mediaSize,
      toolbarSize: toolbarSize,
    );
    _dragGrabOffset = cursor - toolbarOffset;
    _dragLongAxisGrabOffset = _isHorizontalEdge(widget.edge.value)
        ? _dragGrabOffset?.dx
        : _dragGrabOffset?.dy;
  }

  double _dragGrabOffsetForEdge(_ToolbarEdge edge, Size toolbarSize) {
    final offset = _dragLongAxisGrabOffset ?? 0;
    final extent =
        _isHorizontalEdge(edge) ? toolbarSize.width : toolbarSize.height;
    return _clampToolbarFraction(offset, 0, extent);
  }

  void _updatePreview(Offset cursor) {
    _ensureDragGrabOffset(cursor);
    final mediaSize = MediaQueryData.fromView(View.of(context)).size;
    final winner = _nearestToolbarEdge(cursor, mediaSize);
    widget.previewEdge.value = winner;

    final toolbarSize = _toolbarSizeForEdge(winner, _dragToolbarSize);
    final grabOffset = _dragGrabOffsetForEdge(winner, toolbarSize);
    final double frac;
    if (winner == _ToolbarEdge.top || winner == _ToolbarEdge.bottom) {
      frac = _fractionForAlignedDrag(
        cursor: cursor.dx,
        grabOffset: grabOffset,
        parentExtent: mediaSize.width,
        toolbarExtent: toolbarSize.width,
        left: left,
        right: right,
      );
    } else {
      final fractionBounds = _fractionBoundsForEdge(winner, left, right);
      frac = _fractionForAlignedDrag(
        cursor: cursor.dy,
        grabOffset: grabOffset,
        parentExtent: mediaSize.height,
        toolbarExtent: toolbarSize.height,
        left: fractionBounds.left,
        right: fractionBounds.right,
      );
    }
    widget.previewFraction.value = frac;
  }

  void _resetDragTracking() {
    _lastPointerDown = null;
    _dragGrabOffset = null;
    _dragLongAxisGrabOffset = null;
    _dragToolbarSize = null;
  }

  void _commitPreview() {
    final newEdge = widget.previewEdge.value;
    final frac = widget.previewFraction.value;
    widget.previewEdge.value = null;
    widget.previewFraction.value = null;
    widget.dragging.value = false;
    widget.markDragEpoch();
    _resetDragTracking();
    widget.syncDockingOptionsAfterDragIfNeeded();
    if (newEdge == null || frac == null) return;
    widget.edge.value = newEdge;
    widget.fraction.value = frac;
    _cacheToolbarDockingOptions(
      sessionId: widget.sessionId,
      edge: newEdge,
      fraction: frac,
      multiEdgeEnabled: widget.multiEdgeEnabled,
    );
    bind.sessionPeerOption(
      sessionId: widget.sessionId,
      name: kOptionRemoteMenubarEdge,
      value: _toolbarEdgeToString(newEdge),
    );
    bind.sessionPeerOption(
      sessionId: widget.sessionId,
      name: kOptionRemoteMenubarFraction,
      value: frac.toString(),
    );
    if (widget.multiEdgeEnabled) {
      return;
    }
    bind.sessionPeerOption(
      sessionId: widget.sessionId,
      name: _legacyRemoteMenubarDragX,
      value: frac.toString(),
    );
  }

  Widget _buildDraggable(BuildContext context) {
    return Listener(
      onPointerDown: (event) => _lastPointerDown = event.position,
      child: Draggable(
        // When multi-edge docking is off the toolbar stays on the top edge,
        // so lock the feedback to horizontal motion — otherwise the handle
        // floats away from the top while dragging and the toolbar looks
        // unmoored. When multi-edge is on we need 2D drag for snap-to-edge.
        axis: widget.multiEdgeEnabled ? null : Axis.horizontal,
        child: Icon(
          widget.isHorizontal ? Icons.drag_indicator : Icons.drag_handle,
          size: 20,
          color: MyTheme.color(context).drag_indicator,
        ),
        feedback: widget,
        onDragStarted: () {
          widget.markDragEpoch();
          final pointerDown = _lastPointerDown;
          if (pointerDown != null) {
            _ensureDragGrabOffset(pointerDown);
          }
          widget.dragging.value = true;
          // Seed the preview at the current docked edge/fraction so something
          // shows the instant the drag begins, before the first onDragUpdate.
          widget.previewEdge.value = widget.edge.value;
          widget.previewFraction.value = widget.fraction.value;
        },
        onDragUpdate: (details) {
          _updatePreview(details.globalPosition);
        },
        onDragEnd: (_) => _commitPreview(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ButtonStyle buttonStyle = ButtonStyle(
      minimumSize: MaterialStateProperty.all(const Size(0, 0)),
      padding: MaterialStateProperty.all(EdgeInsets.zero),
    );
    final isFullscreen = stateGlobal.fullscreen;
    const double iconSize = 20;

    buttonWrapper(VoidCallback? onPressed, Widget child,
        {Color hoverColor = _ToolbarTheme.blueColor}) {
      final bgColor = buttonStyle.backgroundColor?.resolve({});
      return TextButton(
        onPressed: onPressed,
        child: child,
        style: buttonStyle.copyWith(
          backgroundColor: MaterialStateProperty.resolveWith((states) {
            if (states.contains(MaterialState.hovered)) {
              return (bgColor ?? hoverColor).withOpacity(0.15);
            }
            return bgColor;
          }),
        ),
      );
    }

    final axis = widget.isHorizontal ? Axis.horizontal : Axis.vertical;
    final child = Flex(
      direction: axis,
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildDraggable(context),
        Obx(() => collapse.isTrue
            ? _MinimizedMonitorSwitchButton(id: widget.id, ffi: widget.ffi)
            : const Offstage()),
        Obx(() => buttonWrapper(
              () {
                widget.setFullscreen(!isFullscreen.value);
              },
              Tooltip(
                message: translate(
                    isFullscreen.isTrue ? 'Exit Fullscreen' : 'Fullscreen'),
                child: Icon(
                  isFullscreen.isTrue
                      ? Icons.fullscreen_exit
                      : Icons.fullscreen,
                  size: iconSize,
                ),
              ),
            )),
        if (!isMacOS && !isWebDesktop)
          Obx(() => Offstage(
                offstage: isFullscreen.isFalse,
                child: buttonWrapper(
                  widget.setMinimize,
                  Tooltip(
                    message: translate('Minimize'),
                    child: Icon(
                      Icons.remove,
                      size: iconSize,
                    ),
                  ),
                ),
              )),
        buttonWrapper(
          () => setState(() {
            widget.toolbarState.switchCollapse(widget.sessionId);
          }),
          Obx((() => Tooltip(
                message: translate(
                    collapse.isFalse ? 'Hide Toolbar' : 'Show Toolbar'),
                child: Icon(
                  _toolbarCollapseIcon(widget.edge.value, collapse.isTrue),
                  size: iconSize,
                ),
              ))),
        ),
        if (isWebDesktop)
          Obx(() {
            if (collapse.isFalse) {
              return Offstage();
            } else {
              return buttonWrapper(
                () => closeConnection(id: widget.id),
                Tooltip(
                  message: translate('Close'),
                  child: Icon(
                    Icons.close,
                    size: iconSize,
                    color: _ToolbarTheme.redColor,
                  ),
                ),
                hoverColor: _ToolbarTheme.redColor,
              ).paddingOnly(left: iconSize / 2);
            }
          })
      ],
    );
    return TextButtonTheme(
      data: TextButtonThemeData(style: buttonStyle),
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context)
              .menuBarTheme
              .style
              ?.backgroundColor
              ?.resolve(MaterialState.values.toSet()),
          border: Border.all(
            color: _ToolbarTheme.borderColor(context),
            width: 1,
          ),
          borderRadius: widget.borderRadius,
        ),
        child: SizedBox(
          height: widget.isHorizontal ? 20 : null,
          width: widget.isHorizontal ? null : 20,
          child: child,
        ),
      ),
    );
  }
}

class InputModeMenu {
  final String key;
  final String menu;

  InputModeMenu({required this.key, required this.menu});
}

_menuDismissCallback(FFI ffi) => ffi.inputModel.refreshMousePos();

Widget _buildPointerTrackWidget(Widget child, FFI? ffi) {
  return Listener(
    onPointerHover: (PointerHoverEvent e) => {
      if (ffi != null) {ffi.inputModel.lastMousePos = e.position}
    },
    child: MouseRegion(
      child: child,
    ),
  );
}

class EdgeThicknessControl extends StatelessWidget {
  final double value;
  final ValueChanged<double>? onChanged;
  final ColorScheme? colorScheme;

  const EdgeThicknessControl({
    Key? key,
    required this.value,
    this.onChanged,
    this.colorScheme,
  }) : super(key: key);

  static const double kMin = 20;
  static const double kMax = 150;

  @override
  Widget build(BuildContext context) {
    final colorScheme = this.colorScheme ?? Theme.of(context).colorScheme;

    final slider = SliderTheme(
      data: SliderTheme.of(context).copyWith(
        activeTrackColor: colorScheme.primary,
        thumbColor: colorScheme.primary,
        overlayColor: colorScheme.primary.withOpacity(0.1),
        showValueIndicator: ShowValueIndicator.never,
        thumbShape: _RectValueThumbShape(
          min: EdgeThicknessControl.kMin,
          max: EdgeThicknessControl.kMax,
          width: 52,
          height: 24,
          radius: 4,
          unit: 'px',
        ),
      ),
      child: Semantics(
        value: value.toInt().toString(),
        child: Slider(
          value: value,
          min: EdgeThicknessControl.kMin,
          max: EdgeThicknessControl.kMax,
          divisions:
              (EdgeThicknessControl.kMax - EdgeThicknessControl.kMin).round(),
          semanticFormatterCallback: (double newValue) =>
              "${newValue.round()}px",
          onChanged: onChanged,
        ),
      ),
    );

    return slider;
  }
}

class _MinimizedMonitorSwitchButton extends StatelessWidget {
  final String id;
  final FFI ffi;

  const _MinimizedMonitorSwitchButton({
    Key? key,
    required this.id,
    required this.ffi,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    const double iconSize = 20;
    final cycle = _MonitorCycle(id, ffi);

    return Obx(() {
      final label = cycle.label;
      if (!mainGetLocalBoolOptionSync(kOptionAllowMonitorSwitchMainToolbar) ||
          !mainGetLocalBoolOptionSync(kOptionAllowMonitorSwitchMinToolbar)) {
        return const Offstage();
      }
      if (cycle.total < 2) return const Offstage();
      final privacyModeState = PrivacyModeState.find(id);
      if (privacyModeState.isNotEmpty &&
          !allowDisplaySwitchInPrivacyMode(
              ffi.ffiModel.pi, privacyModeState.value)) {
        return const Offstage();
      }

      return Tooltip(
        message: cycle.tooltip,
        child: TextButton(
          onPressed: cycle.next,
          style: ButtonStyle(
            minimumSize: MaterialStateProperty.all(const Size(0, 0)),
            padding: MaterialStateProperty.all(EdgeInsets.zero),
            backgroundColor: MaterialStateProperty.resolveWith((states) {
              if (states.contains(MaterialState.hovered)) {
                return _ToolbarTheme.blueColor.withOpacity(0.15);
              }
              return null;
            }),
          ),
          child: Stack(
            alignment: const Alignment(0, -0.125),
            children: [
              SvgPicture.asset(
                'assets/display_switcher.svg',
                colorFilter:
                    ColorFilter.mode(_ToolbarTheme.blueColor, BlendMode.srcIn),
                width: iconSize,
                height: iconSize,
              ),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 9,
                  height: 1,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      );
    });
  }
}
